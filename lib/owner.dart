part of 'main.dart';

extension OwnerDesk on _Desk {
  String span(int n) => n == 1 ? '1 day' : '$n days';
  Future<void> team() async {
    if (!owner || !await unlock() || !mounted) return;
    final month = day().substring(0, 7);
    final staff = here('staff');
    final pick = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 36),
        children: [
          heading('Team & payroll', 26),
          gap(4),
          small(
            '$branch  •  ${DateFormat('MMMM yyyy').format(DateTime.now())}',
          ),
          gap(20),
          for (int i = 0; i < staff.length; i++)
            Builder(
              builder: (_) {
                final s = staff[i], l = ledger(s, month);
                final days = l['attendance'].values
                    .where((v) => v == 'Present')
                    .length;
                return tile(
                  Icons.badge_outlined,
                  s['Name'],
                  '${span(days)} present • ${money(outstanding(l))} due',
                  () => Navigator.pop(ctx, i),
                );
              },
            ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, -1),
            icon: const Icon(Icons.person_add_alt),
            label: const Text('Add or edit staff'),
          ),
          gap(),
          small(
            'Salary and commission are monthly amounts in rupees. Changes to pay rates apply from the next unopened month. Attendance does not deduct pay.',
          ),
        ],
      ),
    );
    if (pick == null) return;
    if (pick == -1)
      return manage('staff', 'Staff', ['Name', 'Salary', 'Commission']);
    final s = staff[pick], l = ledger(s, month);
    final log = l['attendance'];
    final action = await choose("${s['Name']} • ${money(outstanding(l))} due", [
      "Today • ${log[day()] ?? 'Mark attendance'}",
      'Record payout',
      'Add bonus',
      'Monthly breakdown',
      'Attendance history',
    ]);
    if (action == null) return;
    if (action.startsWith('Today')) {
      final status = await choose('Attendance today', [
        'Present',
        'Absent',
        'Leave',
      ]);
      if (status == null) return;
      log[day()] = status;
      save("${s['Name']} • $status");
      toast('Attendance saved');
      return;
    }
    if (action == 'Attendance history') {
      await choose(month, [
        for (final date in log.keys.toList().reversed) "$date • ${log[date]}",
        'Close',
      ]);
      return;
    }
    if (action == 'Monthly breakdown') {
      await choose('Pay for $month', [
        for (final key in ['Salary', 'Commission', 'bonus', 'paid'])
          "$key  ${money(l[key])}",
        'Balance  ${money(outstanding(l))}',
        'Close',
      ]);
      return;
    }
    final result = await form(action, {'Amount': ''});
    if (result == null) return;
    final value = int.parse(result['Amount']!);
    if (action == 'Record payout') {
      if (value > outstanding(l)) return toast('Amount exceeds remaining pay');
      if (!await confirm(
        'Record payout?',
        "${money(value)} for ${s['Name']} will also be recorded as an expense. No money is transferred.",
      ))
        return;
      if (!payStaff(l, value)) return;
      list('expenses').add({
        'Description': "Payroll • ${s['Name']}",
        'Amount': value,
        'branch': branch,
        'date': day(),
      });
    } else {
      l['bonus'] += value;
    }
    save("$action • ${s['Name']} • ${money(value)}");
    toast('Balance due • ${money(outstanding(l))}');
  }

  Future<void> renewals() async {
    if (!owner) return;
    final groups = [
      'Owner decision',
      'Due today',
      'Follow up',
      'Paused',
      'Opened today',
    ];
    final buckets = {
      for (final g in groups)
        g: members.where((m) => queueFor(m, list('payments')) == g).toList(),
    };
    final picked = await showModalBottomSheet<RowData>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 30),
        children: [
          heading('Renewal desk', 26),
          gap(6),
          small(
            'Review drafts in WhatsApp. After seven overdue days, reminders pause for your decision.',
          ),
          gap(18),
          for (final g in groups)
            if (buckets[g]!.isNotEmpty) ...[
              section('$g  ·  ${buckets[g]!.length}'),
              for (final m in buckets[g]!)
                tile(
                  g == 'Owner decision'
                      ? Icons.pause_circle_outline
                      : Icons.chat_outlined,
                  m['name'],
                  "${left(m) < 0 ? '${span(-left(m))} overdue' : 'Expires in ${span(left(m))}'} • ${m['language']}",
                  () => Navigator.pop(ctx, m),
                ),
            ],
          if (buckets.values.every((l) => l.isEmpty))
            small('Nothing due today.'),
        ],
      ),
    );
    if (picked == null) return;
    final m = picked;
    if (left(m) < -7) {
      final action = await choose(m['name'], [
        if (['Follow up', 'Continue daily'].contains(m['follow']))
          'Review draft',
        'Continue daily',
        'Follow up',
        'Stop',
      ]);
      if (action == null) return;
      if (action != 'Review draft') {
        m['follow'] = action;
        save("Renewals • ${m['name']} • $action");
        toast('Preference saved');
        return;
      }
    }
    await compose(m, 'Renewal reminders');
  }

  Future<void> compose(RowData m, String group) async {
    if (!owner) return;
    if (group == 'Renewal reminders' && m['service'] == false)
      return toast('Member opted out');
    final text = group == 'Win back'
        ? "Hi ${m['name']}, we miss you at ${data['gym']}! Would you like help planning your next session?"
        : group == 'All members'
        ? "Hi ${m['name']}! — ${data['gym']}"
        : draftText(m, data['gym'], birthday: group == 'Birthdays');
    final msg = await form('Review WhatsApp message', {
      'Message': group == 'Renewal reminders' && m['link'] != null
          ? "$text\n${m['link']}"
          : text,
    }, action: 'Open WhatsApp');
    if (msg == null) return;
    if (m['phone'] == '') return toast('Add a phone number in Members first');
    final uri = Uri.https('wa.me', "/91${m['phone']}", {
      'text': msg['Message'],
    });
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        if (group == 'Renewal reminders') m['draftDay'] = day();
        save("Opened WhatsApp draft • ${m['name']}");
        return;
      }
    } catch (_) {}
    toast('Could not open WhatsApp');
  }
}
