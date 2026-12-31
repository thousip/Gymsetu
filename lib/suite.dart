part of 'main.dart';

extension Suite on _Desk {
  bool can(String p) =>
      owner ||
      ((cloud ? data['rights'] : data['preview']) ??
              ['Check in', 'Add members', 'Edit members', 'Share cards'])
          .contains(p);
  Future<void> coaching(RowData m) async {
    final pick = await choose('Coaching • ${m['name']}', [
      'Workout & nutrition',
      'Log measurements',
      'Progress history',
      'Share plan',
    ]);
    if (pick == null) return;
    final history = m['progress'] ??= <dynamic>[];
    if (pick == 'Progress history') {
      await choose('Progress', [
        for (final v in history)
          "${v['date']} • ${v['kg']} kg • BMI ${v['bmi']}",
        'Close',
      ]);
      return;
    }
    if (pick == 'Share plan') {
      await SharePlus.instance.share(
        ShareParams(
          text:
              "${data['gym']} • ${m['name']}\nWorkout: ${m['workout'] ?? 'Unassigned'}\nNutrition: ${m['diet'] ?? 'Unassigned'}",
        ),
      );
      return;
    }
    if (pick == 'Log measurements') {
      final f = await form(pick, {
        'Weight (kg)': '',
        'Height (cm)': m['cm'] ?? '',
      });
      if (f == null) return;
      final w = double.tryParse(f.values.first) ?? 0,
          h = double.tryParse(f.values.last) ?? 0;
      if (!w.isFinite || !h.isFinite || w <= 0 || h <= 0 || w > 600 || h > 300)
        return toast('Check height and weight');
      m['cm'] = f.values.last;
      history.insert(0, {
        'date': day(),
        'kg': w,
        'bmi': (w * 10000 / h / h).toStringAsFixed(1),
      });
      toast('BMI ${history.first['bmi']}');
    } else {
      final f = await form(pick, {
        'Workout': m['workout'] ?? '',
        'Nutrition': m['diet'] ?? '',
      });
      if (f == null) return;
      m['workout'] = f.values.first;
      m['diet'] = f.values.last;
    }
    save("Coaching • ${m['name']}");
  }

  Future<void> referral(RowData m) async {
    if (!owner || !await unlock()) return;
    final options = members.where((v) => v['id'] != m['id']).toList();
    if (options.isEmpty) return toast('Add another member first');
    final who = await choose('Referred by ${m['name']}', [
      for (final v in options) "${v['name']} • ${v['id'].substring(0, 8)}",
    ]);
    if (who == null) return;
    final target = options.firstWhere(
      (v) => who.endsWith(v['id'].substring(0, 8)),
    );
    if (list(
      'referrals',
    ).any((r) => r['new'] == target['id'] && r['status'] != 'Rejected'))
      return toast('Referral already recorded');
    final kind = await choose('Reward', ['Days', 'Discount']);
    if (kind == null) return;
    final f = await form('Propose reward', {
      kind == 'Days' ? 'Days' : 'Amount': '',
    });
    if (f == null) return;
    list('referrals').add({
      'branch': branch,
      'for': m['id'],
      'new': target['id'],
      'kind': kind,
      'value': int.parse(f.values.first),
      'status': 'Pending',
    });
    save("Referral • ${m['name']}");
    toast('Review under More → Referrals');
  }

  Future<void> rewards() async {
    if (!owner || !await unlock()) return;
    final rows = here('referrals');
    if (rows.isEmpty)
      return toast('Open the referrer’s profile to add a referral');
    final labels = [
      for (final r in rows)
        "${byId(r['for'])?['name']} → ${byId(r['new'])?['name']} • ${r['value']} ${r['kind']} • ${r['status']}",
    ];
    final pick = await choose('Referrals', labels);
    if (pick == null) return;
    final r = rows[labels.indexOf(pick)];
    if (r['status'] != 'Pending') return;
    final action = await choose('Owner review', ['Approve', 'Reject']);
    if (action == null) return;
    if (action == 'Approve') {
      final m = byId(r['for']);
      if (m == null || !applyReward(r, m))
        return toast('Restore or activate the referrer first');
    } else {
      r['status'] = 'Rejected';
    }
    save('Referral • $action');
    toast('Reward ${r['status']}');
  }

  Future<void> planExtras() async {
    final plans = list('plans');
    final s = await choose('Plan benefits', [for (final p in plans) p['name']]);
    if (s == null) return;
    final p = plans.firstWhere((v) => v['name'] == s);
    final f = await form(
      'Benefits for new signups',
      {
        'Discount (₹)': '${p['discount'] ?? 0}',
        'Personal training sessions': '${p['pt'] ?? 0}',
        'Benefits': p['benefits'] ?? '',
      },
      optional: ['Benefits'],
    );
    if (f == null) return;
    final d = int.tryParse(f.values.first) ?? -1,
        pt = int.tryParse(f['Personal training sessions']!) ?? -1;
    if (d < 0 || d >= p['price'] || pt < 0)
      return toast('Check discount and sessions');
    p.addAll({'discount': d, 'pt': pt, 'benefits': f['Benefits']});
    save('Plan benefits • $s');
  }

  Future<void> leads() async {
    if (!can('Enquiries')) return;
    final rows = here('leads');
    final labels = [
      for (final r in rows) "${r['Name']} • ${r['Stage']} • ${r['Follow-up']}",
    ];
    final pick = await choose('Lead pipeline', ['+ New enquiry', ...labels]);
    if (pick == null) return;
    final old = pick == '+ New enquiry' ? null : rows[labels.indexOf(pick)];
    final stage = await choose('Stage', [
      'Walk-in',
      'Contacted',
      'Trial',
      'Joined',
      'Lost',
    ]);
    if (stage == null) return;
    final f = await form(stage, {
      'Name': old?['Name'] ?? '',
      'Phone': old?['Phone'] ?? '',
      'Follow-up (YYYY-MM-DD)': old?['Follow-up'] ?? day(1),
    });
    if (f == null) return;
    final dt = DateTime.tryParse(f.values.last);
    if (dt == null || dt.toIso8601String().substring(0, 10) != f.values.last)
      return toast('Use YYYY-MM-DD');
    final item = old ?? <String, dynamic>{'branch': branch};
    item.addAll({
      'Name': f['Name'],
      'Phone': f['Phone'],
      'Stage': stage,
      'Follow-up': f.values.last,
    });
    if (old == null) list('leads').add(item);
    save('Lead • $stage');
  }

  Future<void> report() async {
    if (!owner || !await unlock()) return;
    final month = day().substring(0, 7);
    int net = 0;
    final lines = <String>[];
    for (final b in list('branches')) {
      int total(String k, String key) => list(k)
          .where((e) => e['branch'] == b && e['date'].startsWith(month))
          .fold<int>(0, (a, e) => a + (e[key] as int));
      final income = total('payments', 'amount'),
          cost = total('expenses', 'Amount');
      net += income - cost;
      final l = list('leads').where((e) => e['branch'] == b);
      lines.add(
        "$b\nReceived ${money(income)} • Expenses ${money(cost)}\nNet ${money(income - cost)} • ${list('visits').where((v) => v['branch'] == b && v['date'].startsWith(month)).length} visits\nAll-time leads ${l.length} • Joined ${l.where((e) => e['Stage'] == 'Joined').length}",
      );
    }
    await choose('Net cash • ${money(net)}', [month, ...lines, 'Close']);
  }

  Future<void> access() async {
    if (!owner || !await unlock()) return;
    final team = here('trainers');
    final pick = await choose('Trainer access', [
      '+ Assign trainer',
      for (final t in team) t['email'],
    ]);
    if (pick == null) return;
    String? email = pick;
    if (pick.startsWith('+')) {
      final f = await form('Trainer account', {'Email': ''});
      email = f?['Email']?.toLowerCase();
    }
    if (email == null || !email.contains('@')) return;
    final old = list('trainers').where((v) => v['email'] == email).firstOrNull;
    final rights = List<String>.from(old?['rights'] ?? ['Check in']);
    if (!mounted) return;
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(18),
          children: [
            heading(email!),
            small('Access limited to $branch'),
            for (final p in powers)
              SwitchListTile(
                title: Text(p),
                value: rights.contains(p),
                onChanged: (v) => refresh(() {
                  if (v) {
                    rights.add(p);
                  } else {
                    rights.remove(p);
                  }
                }),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'save'),
              child: const Text('Save permissions'),
            ),
            if (old != null)
              TextButton(
                onPressed: () => Navigator.pop(ctx, 'remove'),
                child: const Text('Revoke access'),
              ),
          ],
        ),
      ),
    );
    if (result == null) return;
    if (old != null) list('trainers').remove(old);
    if (result == 'save')
      list(
        'trainers',
      ).add({'branch': branch, 'email': email, 'rights': rights});
    data['preview'] = result == 'save' ? rights : [];
    save('Trainer $result • $email');
    toast(
      cloud
          ? 'Trainer must sign in with the verified email.'
          : 'Preview uses these permissions.',
    );
  }

  Future<void> policy() async {
    final prefs = data['policies'];
    const names = {
      'freeze': 'Membership freezing',
      'birthday': 'Birthday wishes',
      'renewals': 'Renewal reminders',
    };
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, refresh) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(18),
          children: [
            heading('Gym preferences'),
            small(
              'Messages require member consent and a configured delivery service.',
            ),
            for (final e in names.entries)
              SwitchListTile(
                title: Text(e.value),
                value: prefs[e.key] == true,
                onChanged: (v) {
                  refresh(() => prefs[e.key] = v);
                  save(e.value);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> consent(RowData m) async {
    final pick = await choose('WhatsApp consent', [
      'Renewal messages only',
      'Offers and greetings only',
      'Both',
      'Opt out',
    ]);
    if (pick == null) return;
    if (!await confirm(
      'Record consent?',
      pick == 'Opt out'
          ? 'Stop messages for this member.'
          : 'Confirm that the member has agreed to this selection.',
    ))
      return;
    m['marketing'] = pick == 'Both' || pick.startsWith('Offers');
    m['service'] = pick == 'Both' || pick.startsWith('Renewal');
    m['consentDate'] = day();
    save("Consent • ${m['name']} • $pick");
  }
}
