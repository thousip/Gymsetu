part of 'main.dart';

extension Studio on _Desk {
  Future<RowData?> service(RowData body) async {
    if (!cloud || !owner) return null;
    try {
      final res = await db.functions.invoke('gymsetu', body: body);
      return res.data as RowData;
    } catch (_) {
      toast('Service unavailable. Check the provider setup.');
      return null;
    }
  }

  Future<void> assistant() async {
    if (!owner) return;
    final method = await choose('Ask GymSetu', [
      'Type a question',
      'English',
      'हिन्दी',
      'తెలుగు',
      'Find inactive members',
      'Review renewal reminders',
      'Monthly income',
      'Create an offer',
    ]);
    if (method == null) return;
    String? prompt = method;
    if (method == 'Type a question') {
      prompt = (await form('Ask GymSetu', {
        'Question': '',
      }, action: 'Ask'))?['Question'];
    } else if (['English', 'हिन्दी', 'తెలుగు'].contains(method)) {
      final speech = SpeechToText();
      try {
        if (!await speech.initialize())
          return toast(
            'Speech unavailable. Check microphone permission or type a question.',
          );
        final result = Completer<String>();
        String words = '';
        toast('Listening • $method');
        await speech.listen(
          listenOptions: SpeechListenOptions(
            localeId: {
              'English': 'en_IN',
              'हिन्दी': 'hi_IN',
              'తెలుగు': 'te_IN',
            }[method],
            listenFor: const Duration(seconds: 8),
          ),
          onResult: (r) {
            words = r.recognizedWords;
            if (r.finalResult && !result.isCompleted) result.complete(words);
          },
        );
        prompt = await result.future.timeout(
          const Duration(seconds: 9),
          onTimeout: () => words,
        );
      } catch (_) {
        return toast('Speech unavailable. Try typing instead.');
      } finally {
        await speech.stop();
      }
    }
    if (prompt == null || prompt.isEmpty || !mounted || !owner) return;
    final q = prompt;
    switch (intent(q)) {
      case 'income':
        return report();
      case 'renew':
        return renewals();
      case 'offers':
        return campaigns();
      case 'members':
        go(1);
        return;
      case 'inactive':
        final n =
            (int.tryParse(RegExp(r'\d+').firstMatch(q)?.group(0) ?? '') ?? 10)
                .clamp(1, 365)
                .toInt();
        final group = inactive(members, list('visits'), n);
        if (group.isEmpty)
          return toast('No active members missing for $n days');
        final labels = [
          for (final m in group) "${m['name']} • ${m['id'].substring(0, 8)}",
        ];
        final s = await choose('No visits in $n days', labels);
        if (s != null) {
          final m = group[labels.indexOf(s)];
          if (m['marketing'] != true) return toast('No outreach consent');
          await compose(m, 'Win back');
        }
        return;
      case 'attendance':
        toast(
          "${here('visits').where((v) => v['date'] == day()).length} check-ins today",
        );
        return;
      default:
        if (cloud &&
            await confirm(
              'Ask the AI service?',
              'Your question and branch totals will be shared with the configured AI provider. Avoid personal details.',
            )) {
          final r = await service({
            'action': 'ai',
            'prompt': q,
            'context': {
              'members': members.length,
              'expired': members.where((m) => left(m) < 0).length,
              'visitsToday': here(
                'visits',
              ).where((v) => v['date'] == day()).length,
            },
          });
          if (r != null) {
            await choose('Answer', [r['text'], 'Close']);
            return;
          }
        }
        toast(
          'Try “members absent for 10 days”, “monthly income” or “renewals”.',
        );
    }
  }

  Future<void> campaigns() async {
    if (!owner) return;
    final rows = here('campaigns');
    final titles = [
      for (final r in rows) "${r['title']} • ${r['status']} • ${r['date']}",
    ];
    final pick = await choose('Campaign studio', [
      '+ Create campaign',
      'Delivery report',
      ...titles,
    ]);
    if (pick == null) return;
    if (pick == 'Delivery report') {
      if (!cloud) return toast('Test mode • no messages delivered');
      final res = await service({'action': 'report'});
      if (res != null)
        await choose('Latest messages', [
          for (final e in res['items'])
            "${e['kind']} • ${e['status']} • ${e['created_at'].substring(0, 10)}",
          'Close',
        ]);
      return;
    }
    if (pick != '+ Create campaign') {
      final item = rows[titles.indexOf(pick)];
      final option = await choose(item['title'], [
        'Preview poster',
        'Share image or video',
        if (item['status'] == 'Draft') 'Approve schedule',
        if (item['status'] == 'Approved') 'Cancel schedule',
      ]);
      if (option == null) return;
      if (option == 'Preview poster') return poster(item);
      if (option == 'Share image or video') {
        if (item['status'] != 'Approved')
          return toast('Approve this campaign before sharing');
        final file = await ImagePicker().pickMedia();
        if (file != null)
          await SharePlus.instance.share(
            ShareParams(files: [file], text: item['caption']),
          );
        return;
      }
      if (option == 'Approve schedule') {
        final count = audience(members, item['group'], list('visits')).length;
        if (!await confirm(
          'Approve schedule?',
          "${item['caption']}\n${item['group']} • $count eligible now • ${item['date']}\n${cloud ? 'Requires an approved Meta template and active scheduler.' : 'Test mode • no messages sent.'}",
        ))
          return;
        item['status'] = 'Approved';
      } else {
        item['status'] = 'Cancelled';
      }
      save('Campaign • ${item['status']}');
      return;
    }
    final group = await choose('Opted-in audience', [
      'Active',
      'Expired',
      'Inactive',
      'Birthdays',
      'All',
    ]);
    if (group == null) return;
    final theme = await choose('Creative', [
      'Membership offer',
      'Festival',
      'Birthday',
      'Welcome back',
      'Custom',
    ]);
    if (theme == null) return;
    final f = await form(
      'Create poster',
      {
        'Headline': theme,
        'Offer': '',
        'Date (YYYY-MM-DD)': day(),
        'Media URL (optional)': '',
      },
      optional: ['Media URL (optional)'],
    );
    if (f == null) return;
    final date = f['Date (YYYY-MM-DD)']!, media = f.values.last;
    if (DateTime.tryParse(date)?.toIso8601String().split('T').first != date ||
        date.compareTo(day()) < 0)
      return toast('Choose today or a future date');
    if (media.isNotEmpty && Uri.tryParse(media)?.scheme != 'https')
      return toast('Use an HTTPS image or MP4 link');
    String caption =
        "${f['Headline']} • ${data['gym']}\n${f['Offer']}\nVisit $branch or reply for details.";
    if (cloud &&
        await confirm(
          'Generate AI caption?',
          'Share this headline and offer with the configured AI provider?',
        )) {
      final r = await service({
        'action': 'ai',
        'prompt':
            'Write a short WhatsApp caption without changing the offer. $caption',
      });
      if (r != null) caption = r['text'];
    }
    final copy = await form('Edit caption', {
      'Message': caption,
    }, action: 'Save draft');
    if (copy == null) return;
    final item = <String, dynamic>{
      'id': token(),
      'title': f['Headline'],
      'offer': f['Offer'],
      'caption': copy['Message'],
      'branch': branch,
      'group': group,
      'date': date,
      'media': media,
      'status': 'Draft',
    };
    list('campaigns').insert(0, item);
    save('Campaign draft');
    await poster(item);
  }

  Future<void> poster(RowData item) async {
    if (!mounted) return;
    final k = GlobalKey();
    await showDialog(
      context: context,
      builder: (ctx) => Dialog(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RepaintBoundary(
                key: k,
                child: Container(
                  width: 360,
                  padding: const EdgeInsets.all(25),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xff265843), ink, Color(0xff071311)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: DefaultTextStyle.merge(
                    style: const TextStyle(color: Colors.white),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Mark(),
                        gap(16),
                        Text(
                          data['gym'].toString().toUpperCase(),
                          style: const TextStyle(
                            letterSpacing: 2,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        gap(44),
                        Text(
                          item['title'],
                          style: const TextStyle(
                            fontSize: 34,
                            height: 1.05,
                            letterSpacing: -1.3,
                            fontWeight: FontWeight.w900,
                            color: lime,
                          ),
                        ),
                        gap(),
                        Text(
                          item['offer'],
                          style: const TextStyle(fontSize: 20),
                        ),
                        gap(36),
                        Text(branch),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(item['caption']),
              ),
              if (item['status'] == 'Approved')
                TextButton(
                  onPressed: () async {
                    final b =
                        k.currentContext!.findRenderObject()
                            as RenderRepaintBoundary;
                    final image = await b.toImage(pixelRatio: 3);
                    final png = await image.toByteData(
                      format: ui.ImageByteFormat.png,
                    );
                    await SharePlus.instance.share(
                      ShareParams(
                        files: [
                          XFile.fromData(
                            png!.buffer.asUint8List(),
                            mimeType: 'image/png',
                          ),
                        ],
                        text: item['caption'],
                        sharePositionOrigin:
                            b.localToGlobal(Offset.zero) & b.size,
                      ),
                    );
                  },
                  child: const Text('Share poster'),
                ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Close'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> checkout([RowData? m]) async {
    if (!owner || !await unlock()) return;
    final count = data.isEmpty
        ? (account['branches'] ?? 1) as int
        : list('branches').length;
    String? mode;
    if (m == null) {
      final options = !cloud
          ? ['Setup', 'Monthly', 'Yearly']
          : account['setup'] == true
          ? ['Monthly', 'Yearly']
          : ['Setup'];
      final labels = [
        for (final v in options) '$v • ${money(subscriptionPrice(v, count))}',
      ];
      final pick = await choose('GymSetu • $count branches', [
        ...labels,
        '7-day trial after setup • Messaging extra',
      ]);
      if (pick == null || !labels.contains(pick)) return;
      mode = options[labels.indexOf(pick)];
    } else if (list(
      'payments',
    ).any((p) => p['id'] == m['id'] && p['pending'])) {
      return toast('Payment awaiting approval');
    }
    final value = m == null ? subscriptionPrice(mode!, count) : balance(m);
    if (!cloud) {
      if (!await confirm(
        'Simulate payment?',
        "${money(value)} • Test only. No money will move.",
      ))
        return;
      if (m != null) {
        list('payments').insert(0, {
          'id': m['id'],
          'date': day(),
          'amount': value,
          'pending': true,
          'days': m['plan']['days'],
          'branch': branch,
          'source': 'Test online',
          'credit': m['credit'] ?? 0,
        });
      } else {
        data['testPlan'] = mode;
        data['testUntil'] = day(
          mode == 'Setup'
              ? 7
              : mode == 'Yearly'
              ? 365
              : 30,
        );
      }
      save('Simulated payment');
      toast(m == null ? 'Test plan updated' : 'Paid • Awaiting approval');
      return;
    }
    if (dirty || syncing) return toast('Wait for sync first');
    if (!await confirm(
      'Create Razorpay link?',
      "${money(value)} • A link will open for review.",
    ))
      return;
    final r = await service({
      'action': 'link',
      'member': m?['id'],
      'plan': mode,
    });
    if (r == null) return;
    if (m != null) {
      m['link'] = r['url'];
      save('Created payment link');
    }
    await launchUrl(Uri.parse(r['url']), mode: LaunchMode.externalApplication);
  }
}
