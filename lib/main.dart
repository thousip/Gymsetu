import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:image_picker/image_picker.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:local_auth/local_auth.dart';
import 'package:url_launcher/url_launcher.dart';
import 'model.dart';
import 'features.dart';
import 'config.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'motion.dart';
part 'suite.dart';
part 'studio.dart';
part 'owner.dart';

const lime = Color(0xffcefa68),
    ink = Color(0xff15231f),
    green = Color(0xff146b50);
bool connected = false;
bool cloud = false;
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  connected = cloud = endpoint.isNotEmpty && key.isNotEmpty;
  if (connected) await Supabase.initialize(url: endpoint, publishableKey: key);
  runApp(const GymSetu());
}

class GymSetu extends StatefulWidget {
  const GymSetu({super.key});
  @override
  State<GymSetu> createState() => _GymSetu();
}

class _GymSetu extends State<GymSetu> {
  ThemeMode mode = ThemeMode.system;
  ThemeData theme(bool dark) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: green,
          brightness: dark ? Brightness.dark : Brightness.light,
        ).copyWith(
          primary: dark ? lime : green,
          onPrimary: dark ? ink : Colors.white,
          surface: dark ? const Color(0xff192420) : Colors.white,
        );
    return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: dark
          ? const Color(0xff0e1614)
          : const Color(0xfff3f5f1),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(48, 50)),
      ),
      useMaterial3: true,
    );
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'GymSetu',
    theme: theme(false),
    darkTheme: theme(true),
    themeMode: mode,
    home: Desk((v) => setState(() => mode = v)),
  );
}

class Desk extends StatefulWidget {
  final ValueChanged<ThemeMode> theme;
  const Desk(this.theme, {super.key});
  @override
  State<Desk> createState() => _Desk();
}

class _Desk extends State<Desk> {
  RowData data = {}, account = {};
  String branch = '', query = '', filter = 'All', error = '';
  bool introduced = false;
  bool owner = true, ready = false, syncing = false, dirty = false;
  int tab = 0, version = 0, revision = 0;
  Timer? timer;
  late SharedPreferences prefs;
  SupabaseClient get db => Supabase.instance.client;
  String get cache => cloud ? 'gym-${db.auth.currentUser!.id}' : 'demo';
  List list(String k) => data[k] as List;
  List here(String k) => list(
    k,
  ).where((m) => m['branch'] == branch && m['deleted'] != true).toList();
  List get members => here('members');
  RowData? byId(String id) =>
      list('members').cast<RowData>().where((m) => m['id'] == id).firstOrNull;
  ColorScheme get colors => Theme.of(context).colorScheme;
  String money(num n) => '₹${NumberFormat.decimalPattern('en_IN').format(n)}';
  void toast(String s) {
    if (mounted)
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(content: Text(s)));
  }

  @override
  void initState() {
    super.initState();
    start();
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<void> start() async {
    prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    widget.theme(ThemeMode.values[prefs.getInt('mode') ?? 0]);
    if (!cloud || db.auth.currentUser != null) {
      final saved = prefs.getString(cache);
      if (saved != null) {
        final r = jsonDecode(saved);
        data = r['data'];
        owner = r['owner'] ?? true;
        version = r['version'];
        dirty = r['dirty'];
      } else if (!cloud) {
        data = sample();
      }
      if (data.isNotEmpty) {
        upgrade(data);
        branch = list('branches').first;
      }
      if (cloud) {
        await sync();
        timer ??= Timer.periodic(const Duration(seconds: 30), (_) => sync());
      }
    }
    if (mounted) setState(() => ready = true);
  }

  Future<void> persist() => prefs.setString(
    cache,
    jsonEncode({
      'data': data,
      'version': version,
      'dirty': dirty,
      'owner': cloud ? owner : true,
    }),
  );
  Future<void> sync() async {
    if (!cloud || syncing || db.auth.currentUser == null || error == 'Conflict')
      return;
    if (!mounted || (!dirty && ModalRoute.of(context)?.isCurrent == false))
      return;
    setState(() => syncing = true);
    final before = revision;
    try {
      final writing = dirty;
      final body = writing
          ? {
              'action': 'write',
              'expected': version,
              'trainer': !owner,
              'payload': jsonDecode(jsonEncode(data)),
            }
          : {'action': 'read'};
      final r = (await db.functions.invoke('gymsetu', body: body)).data;
      if (!mounted) return;
      if (r['billing'] == true) {
        account = r['account'] ?? {};
        error = 'Subscription required';
        dirty = false;
        owner = true;
        data = {};
        version = 0;
        await prefs.remove(cache);
        return;
      }
      if (r['blocked'] == true) {
        data = {};
        dirty = false;
        version = 0;
        error = 'Suspended';
        await prefs.remove(cache);
        return;
      }
      if (r['conflict'] == true) {
        if (!owner && r['revoked'] == true) {
          data = {};
          dirty = false;
          owner = true;
          version = 0;
          tab = 0;
          await prefs.remove(cache);
          error = 'Access changed';
          return;
        }
        error = 'Conflict';
        return;
      }
      if (writing) {
        version = r['version'];
        if (!owner && r['canonical'] != null && revision == before) {
          data = r['canonical'];
          upgrade(data);
        }
        dirty = revision != before;
      } else {
        if (before != revision) return;
        account = r['account'] ?? {};
        final row = r['workspace'];
        if (row == null && version != 0) {
          data = {};
          version = 0;
          owner = true;
          tab = 0;
          await prefs.remove(cache);
        }
        if (row != null &&
            (row['version'] != version || row['trainer'] == owner || !owner)) {
          final old = data.isEmpty ? null : list('log').firstOrNull;
          data = row['payload'];
          upgrade(data);
          version = row['version'];
          owner = !row['trainer'];
          if (!owner && tab == 3) tab = 0;
          if (!list('branches').contains(branch))
            branch = list('branches').first;
          final recent = list('log').firstOrNull;
          if (owner &&
              recent?['role'] == 'Trainer' &&
              old?['at'] != recent['at'])
            toast(recent['text']);
        }
      }
      error = '';
      if (data.isNotEmpty) await persist();
    } catch (_) {
      error = 'Offline';
    } finally {
      syncing = false;
      if (mounted) setState(() {});
    }
  }

  void save(String what) {
    if (data.isEmpty) return;
    upgrade(data);
    revision++;
    list('log').insert(0, {
      'text': what,
      'branch': branch,
      'at': DateFormat('dd MMM • HH:mm').format(DateTime.now()),
      'role': owner ? 'Owner' : 'Trainer',
    });
    dirty = cloud;
    setState(() {});
    persist();
    sync();
  }

  Future<Map<String, String>?> form(
    String title,
    Map<String, String> fields, {
    String action = 'Save',
    List<String> optional = const [],
  }) async {
    final result = {...fields};
    final fk = GlobalKey<FormState>();
    return showModalBottomSheet<Map<String, String>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          22,
          0,
          22,
          MediaQuery.viewInsetsOf(ctx).bottom + 30,
        ),
        child: Form(
          key: fk,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              heading(title),
              gap(20),
              for (final f in fields.keys)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: TextFormField(
                    maxLines: ['Message', 'Workout', 'Nutrition'].contains(f)
                        ? 5
                        : 1,
                    initialValue: fields[f],
                    obscureText: f == 'Password',
                    decoration: InputDecoration(labelText: f),
                    keyboardType:
                        [
                          'Days',
                          'Price',
                          'Amount',
                          'Salary',
                          'Commission',
                          'Phone',
                        ].contains(f)
                        ? TextInputType.number
                        : null,
                    onChanged: (s) => result[f] = s.trim(),
                    validator: (v) {
                      final s = v!.trim();
                      if (s.isEmpty)
                        return optional.contains(f) ? null : 'Required';
                      if ([
                            'Days',
                            'Price',
                            'Amount',
                            'Salary',
                            'Commission',
                          ].contains(f) &&
                          ((int.tryParse(s) ?? -1) <
                                  (f == 'Commission' ? 0 : 1) ||
                              int.parse(s) > (f == 'Days' ? 3650 : 99999999)))
                        return 'Enter a valid whole number';
                      if (f == 'Phone' && !RegExp(r'^\d{10}$').hasMatch(s))
                        return 'Use 10 digits';
                      return null;
                    },
                  ),
                ),
              FilledButton(
                onPressed: () {
                  if (fk.currentState!.validate()) Navigator.pop(ctx, result);
                },
                child: Text(action),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<String?> choose(String title, List options) =>
      showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        useSafeArea: true,
        builder: (ctx) => ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 30),
          children: [
            heading(title),
            gap(10),
            for (final v in options)
              ListTile(
                title: Text(v),
                trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 15),
                onTap: () => Navigator.pop(ctx, v),
              ),
          ],
        ),
      );
  Future<bool> confirm(String title, String details) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(details),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
      ) ??
      false;
  Widget gap([double h = 12]) => SizedBox(height: h);
  Widget heading(String s, [double size = 21]) => Text(
    s,
    style: TextStyle(
      fontWeight: FontWeight.w800,
      fontSize: size,
      letterSpacing: -.65,
    ),
  );
  Widget small(String s) =>
      Text(s, style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant));
  Widget box(Widget child, {Color? color, double pad = 16}) => Press(
    child: Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.all(pad),
      decoration: BoxDecoration(
        color: color ?? colors.surface,
        gradient: color == ink
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Color(0xff184638),
                  Color(0xff0d2924),
                  Color(0xff091c19),
                ],
              )
            : null,
        boxShadow: [
          BoxShadow(
            blurRadius: 18,
            offset: const Offset(0, 6),
            color: Colors.black.withValues(alpha: color == ink ? 0.12 : .035),
          ),
        ],
        border: Border.all(color: colors.onSurface.withValues(alpha: .05)),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Material(type: MaterialType.transparency, child: child),
    ),
  );
  Widget tile(
    IconData icon,
    String title,
    String subtitle,
    VoidCallback onTap, {
    Widget? end,
  }) => box(
    ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: colors.primary.withValues(alpha: .1),
        foregroundColor: colors.primary,
        child: Icon(icon, size: 20),
      ),
      title: heading(title, 16),
      subtitle: small(subtitle),
      trailing: end ?? const Icon(Icons.chevron_right_rounded, size: 20),
    ),
    pad: 3,
  );
  Widget section(String title, [String? link, VoidCallback? tap]) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      children: [
        Expanded(child: heading(title, 19)),
        if (link != null) TextButton(onPressed: tap, child: Text(link)),
      ],
    ),
  );
  Widget avatar(RowData m, {double radius = 22}) => CircleAvatar(
    radius: radius,
    backgroundColor: const Color(0xffe0ebdf),
    foregroundColor: ink,
    backgroundImage: m['photo'] == null
        ? null
        : MemoryImage(base64Decode(m['photo'])),
    child: m['photo'] == null
        ? Text(
            m['name']
                .toString()
                .split(' ')
                .where((x) => x.isNotEmpty)
                .take(2)
                .map((x) => x[0])
                .join()
                .toUpperCase(),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
          )
        : null,
  );
  Widget member(RowData m) {
    final s = status(m);
    final c = s == 'Expired'
        ? const Color(0xffb83b31)
        : s == 'Due soon'
        ? const Color(0xff955708)
        : s == 'Frozen'
        ? Colors.indigo
        : green;
    return box(
      ListTile(
        onTap: () => profile(m),
        leading: avatar(m),
        title: heading(m['name'], 16),
        subtitle: small(
          "${m['plan']['name']} • ${DateFormat('d MMM').format(DateTime.parse(m['until']))}",
        ),
        trailing: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(25),
            color: Color.alphaBlend(c.withValues(alpha: .12), Colors.white),
          ),
          child: Text(
            s,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: c,
            ),
          ),
        ),
      ),
      pad: 2,
    );
  }

  void go(int i, [String f = 'All']) => setState(() {
    tab = i;
    query = '';
    filter = f;
  });
  Widget home() {
    final visits = here('visits');
    final counts = List.generate(
      7,
      (i) => visits.where((v) => v['date'] == day(i - 6)).length,
    );
    final due =
        members
            .where((m) => status(m) == 'Due soon' || status(m) == 'Expired')
            .toList()
          ..sort((a, b) => left(a).compareTo(left(b)));
    final pending = here('payments').where((p) => p['pending']).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        small(DateFormat('EEEE, d MMMM').format(DateTime.now()).toUpperCase()),
        gap(4),
        Row(
          children: [
            Expanded(child: heading('Overview', 32)),
            if (owner)
              IconButton.filledTonal(
                tooltip: 'Ask GymSetu',
                onPressed: assistant,
                icon: const Icon(Icons.auto_awesome_outlined),
              ),
            if (owner)
              IconButton.filledTonal(
                tooltip: 'Renewal desk',
                onPressed: renewals,
                icon: Badge(
                  isLabelVisible: members.any(
                    (m) => queueFor(m, list('payments')) == 'Owner decision',
                  ),
                  child: const Icon(Icons.notifications_none_rounded),
                ),
              ),
          ],
        ),
        gap(16),
        box(
          DefaultTextStyle.merge(
            style: const TextStyle(color: Colors.white),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.bolt_rounded, color: lime),
                    Expanded(
                      child: Text(
                        '  Check-ins today',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      '7 DAYS',
                      style: TextStyle(
                        fontSize: 11,
                        color: lime,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
                gap(),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      '${counts.last}',
                      style: const TextStyle(
                        fontSize: 46,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -2,
                      ),
                    ),
                    Flexible(
                      child: Text(
                        '  / ${members.length} members',
                        style: const TextStyle(color: Color(0xffbacdc1)),
                      ),
                    ),
                  ],
                ),
                gap(),
                PulseChart(
                  counts,
                  List.generate(
                    7,
                    (i) => DateFormat('E').format(DateTime.parse(day(i - 6))),
                  ),
                ),
              ],
            ),
          ),
          color: ink,
          pad: 22,
        ),
        Row(
          children: [
            for (final a in [
              (Icons.people_outline, 'Members', members.length, 'All'),
              (
                Icons.schedule,
                'Due soon',
                due.where((m) => left(m) >= 0).length,
                'Due soon',
              ),
              (
                Icons.block,
                'Expired',
                due.where((m) => left(m) < 0).length,
                'Expired',
              ),
            ])
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: a.$4 == 'Expired' ? 0 : 7),
                  child: GestureDetector(
                    onTap: () => go(1, a.$4),
                    child: box(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(a.$1, color: colors.primary, size: 21),
                          gap(),
                          heading('${a.$3}', 24),
                          small(a.$2),
                        ],
                      ),
                      pad: 12,
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (owner && pending > 0)
          tile(
            Icons.task_alt,
            '$pending awaiting approval',
            'Review received payments',
            () async {
              if (await unlock()) go(3);
            },
          ),
        if (owner)
          tile(
            Icons.mark_chat_unread_outlined,
            'Renewal desk',
            "${members.where((m) => queueFor(m, list('payments')) == 'Due today').length} due today • ${members.where((m) => queueFor(m, list('payments')) == 'Owner decision').length} need a decision",
            renewals,
          ),
        if (can('Enquiries') &&
            here('leads').any(
              (r) =>
                  !['Joined', 'Lost'].contains(r['Stage']) &&
                  r['Follow-up'].compareTo(day()) <= 0,
            ))
          tile(
            Icons.event_note,
            'Follow-ups due',
            'Review enquiries and trials',
            leads,
          ),
        section('Renewals', 'View all', () => go(1, 'Renewals')),
        if (due.isEmpty) small('No renewals due this week.'),
        for (final m in due.take(4)) member(m),
      ],
    );
  }

  Widget people() {
    final found = members
        .where(
          (m) =>
              (filter == 'All' ||
                  filter == status(m) ||
                  filter == 'Renewals' && left(m) < 7 && m['frozen'] == null) &&
              "${m['name']} ${m['phone']} ${m['id']}".toLowerCase().contains(
                query.toLowerCase(),
              ),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        section(
          'Members',
          can('Add members') ? '+ Add member' : null,
          () => edit(),
        ),
        TextField(
          onChanged: (v) => setState(() => query = v),
          decoration: const InputDecoration(
            hintText: 'Search name, phone or ID',
            prefixIcon: Icon(Icons.search),
          ),
        ),
        gap(),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final f in [
                'All',
                'Active',
                'Due soon',
                'Expired',
                'Frozen',
                'Renewals',
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(f),
                    selected: filter == f,
                    onSelected: (_) => setState(() => filter = f),
                  ),
                ),
            ],
          ),
        ),
        gap(),
        if (found.isEmpty) small('No matching members.'),
        for (final m in found) member(m),
      ],
    );
  }

  Future<void> edit([RowData? old]) async {
    final f = await form(
      old == null ? 'New member' : 'Edit member',
      {
        'Name': old?['name'] ?? '',
        'Phone': old?['phone'] ?? '',
        'Birthday (DD-MM)': old?['birthday'] ?? '',
      },
      optional: ['Birthday (DD-MM)'],
    );
    if (f == null) return;
    final p = await choose('Membership plan', [
      for (final p in list('plans')) p['name'],
    ]);
    if (p == null) return;
    final language = await choose('WhatsApp language', [
      'English',
      'Hindi',
      'Telugu',
    ]);
    if (language == null) return;
    final m =
        old ??
        <String, dynamic>{
          'id': token(),
          'joined': day(),
          'branch': branch,
          'until': day(-1),
        };
    if (old != null)
      m['previous'] = {
        for (final k in ['name', 'phone', 'birthday', 'plan', 'language'])
          k: m[k],
      };
    m.addAll({
      'name': f['Name'],
      'phone': f['Phone'],
      'birthday': f['Birthday (DD-MM)'],
      'plan': list('plans').firstWhere((v) => v['name'] == p),
      'language': language,
    });
    if (old == null) list('members').add(m);
    save("${old == null ? 'Added' : 'Updated'} ${m['name']}");
    if (old == null) toast('Record payment and approve to activate.');
  }

  Future<void> profile(RowData m) async {
    final action = await choose(m['name'], [
      if (can('Share cards')) 'Membership card',
      if (can('Edit members')) ...['Update photo', 'Edit details'],
      if (can('Coaching')) 'Coaching',
      if (!owner && can('Remove members')) 'Remove',
      'Attendance history',
      if (owner) ...[
        'Record cash',
        cloud ? 'Razorpay link' : 'Test online payment',
        'Referral',
        'WhatsApp consent',
        if (m['frozen'] != null)
          'Resume'
        else if (left(m) >= 0 && data['policies']['freeze'] == true)
          'Freeze',
        if (list('branches').length > 1) 'Transfer',
        if (m['previous'] != null) 'Undo edit',
        'Remove',
      ],
    ]);
    if (action == null) return;
    switch (action) {
      case 'Coaching':
        return coaching(m);
      case 'Referral':
        return referral(m);
      case 'WhatsApp consent':
        return consent(m);
      case 'Test online payment':
      case 'Razorpay link':
        return checkout(m);
      case 'Membership card':
        return card(m);
      case 'Edit details':
        return edit(m);
      case 'Attendance history':
        await choose('Check-ins', [
          for (final v in list('visits').where((v) => v['id'] == m['id']))
            "${v['date']} • ${v['branch']}",
          'Close',
        ]);
        return;
      case 'Update photo':
        final img = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 360,
          maxHeight: 360,
          imageQuality: 70,
        );
        if (img == null) return;
        m['photo'] = base64Encode(await img.readAsBytes());
        break;
      case 'Record cash':
        if (!await unlock()) return;
        if (list('payments').any((p) => p['id'] == m['id'] && p['pending']))
          return toast('Approval already pending');
        if (balance(m) == 0) {
          if (!await confirm(
            'Apply credit?',
            'Use available credit to request renewal?',
          ))
            return;
          list('payments').insert(0, {
            'id': m['id'],
            'amount': 0,
            'credit': membershipPrice(m['plan']),
            'pending': true,
            'days': m['plan']['days'],
            'branch': branch,
            'date': day(),
          });
          break;
        }
        final r = await form('Cash received', {
          'Amount': balance(m).toString(),
        });
        if (r == null) return;
        list('payments').insert(0, {
          'id': m['id'],
          'date': day(),
          'amount': int.parse(r['Amount']!),
          'credit': m['credit'] ?? 0,
          'pending': true,
          'days': m['plan']['days'],
          'branch': branch,
        });
        break;
      case 'Transfer':
        final b = await choose(
          'Transfer to',
          list('branches').where((b) => b != branch).toList(),
        );
        if (b == null) return;
        m['branch'] = b;
        break;
      case 'Freeze':
        m['frozen'] = day();
        break;
      case 'Resume':
        m['until'] = day(
          left(m) +
              DateTime.parse(
                day(),
              ).difference(DateTime.parse(m.remove('frozen'))).inDays,
        );
        break;
      case 'Undo edit':
        m.addAll(m.remove('previous'));
        break;
      case 'Remove':
        if (!await confirm('Remove member?', m['name'])) return;
        m['deleted'] = true;
        break;
    }
    save("$action • ${m['name']}");
  }

  Future<void> card(RowData m) async {
    final boundary = GlobalKey();
    await showDialog(
      context: context,
      builder: (ctx) => Dialog(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              RepaintBoundary(
                key: boundary,
                child: Container(
                  color: ink,
                  width: 320,
                  padding: const EdgeInsets.all(22),
                  child: DefaultTextStyle.merge(
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                    child: Column(
                      children: [
                        Text(
                          data['gym'],
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: lime,
                          ),
                        ),
                        gap(),
                        avatar(m, radius: 32),
                        gap(),
                        Text(m['name']),
                        gap(5),
                        Text("${m['branch']}  •  #${m['id'].substring(0, 8)}"),
                        gap(),
                        QrImageView(
                          data: "gymsetu:${m['id']}",
                          size: 200,
                          backgroundColor: Colors.white,
                        ),
                        gap(),
                        const Text(
                          'GYMSETU   /   MEMBER PASS',
                          style: TextStyle(
                            fontSize: 11,
                            letterSpacing: 2,
                            color: lime,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              TextButton.icon(
                icon: const Icon(Icons.ios_share),
                label: const Text('Share card'),
                onPressed: () async {
                  final b =
                      boundary.currentContext!.findRenderObject()
                          as RenderRepaintBoundary;
                  final img = await b.toImage(pixelRatio: 3);
                  final bytes = await img.toByteData(
                    format: ui.ImageByteFormat.png,
                  );
                  await SharePlus.instance.share(
                    ShareParams(
                      files: [
                        XFile.fromData(
                          bytes!.buffer.asUint8List(),
                          mimeType: 'image/png',
                        ),
                      ],
                      fileNameOverrides: ['GymSetu.png'],
                      sharePositionOrigin:
                          b.localToGlobal(Offset.zero) & b.size,
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> scan() async {
    if (!can('Check in')) return toast('Ask your owner for check-in access');
    final method = await choose('Check in', ['Scan QR', 'Enter member ID']);
    if (method == null || !mounted) return;
    String? code;
    if (method == 'Scan QR') {
      bool done = false;
      code = await Navigator.push<String>(
        context,
        MaterialPageRoute(
          builder: (ctx) => Scaffold(
            appBar: AppBar(title: const Text('Scan membership card')),
            body: MobileScanner(
              onDetect: (event) {
                final s = event.barcodes.firstOrNull?.rawValue;
                if (s != null && !done) {
                  done = true;
                  Navigator.pop(
                    ctx,
                    s.startsWith('gymsetu:') ? s.substring(9) : '',
                  );
                }
              },
            ),
          ),
        ),
      );
    } else {
      code = (await form('Member ID', {
        '8-character ID': '',
      }, action: 'Find'))?['8-character ID']?.toLowerCase();
    }
    if (code == null || !mounted) return;
    final matches = list('members')
        .where(
          (m) =>
              m['id'] == code || code!.length == 8 && m['id'].startsWith(code),
        )
        .toList();
    if (matches.length != 1) return toast('Invalid membership card');
    final m = matches.first;
    final reason = blocked(m, branch, list('visits'));
    if (reason != null) return toast(reason);
    if (m['photo'] == null) return toast('Add a member photo before check-in');
    if (await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(m['name']),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                avatar(m, radius: 80),
                gap(),
                Text('Does the photo match? • $branch'),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Reject'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Check in'),
              ),
            ],
          ),
        ) ==
        true) {
      final current = byId(m['id']);
      if (current == null || blocked(current, branch, list('visits')) != null)
        return toast('Check-in unavailable');
      list(
        'visits',
      ).insert(0, {'id': m['id'], 'date': day(), 'branch': branch});
      save("Checked in ${m['name']}");
      toast('Checked in');
    }
  }

  Future<bool> unlock() async {
    if (!cloud) return true;
    try {
      return await LocalAuthentication().authenticate(
        localizedReason: 'Unlock GymSetu owner tools',
      );
    } catch (_) {
      toast('Set up a device screen lock first.');
      return false;
    }
  }

  Future<void> approve(RowData p) async {
    if (!await unlock()) return;
    final m = byId(p['id']);
    if (!owner || !p['pending'] || m == null) return;
    if (m['deleted'] == true || m['frozen'] != null)
      return toast('Restore or resume membership first');
    if (!await confirm(
      'Approve renewal?',
      "${m['name']} • ${money(p['amount'])} • ${p['days']} days",
    ))
      return;
    p['pending'] = false;
    m.remove('link');
    m['credit'] = ((m['credit'] ?? 0) - (p['credit'] ?? 0)).clamp(0, 99999999);
    renew(m, p['days']);
    save("Approved ${m['name']}");
  }

  Widget payments() {
    final rows = here('payments');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        section('Payments', 'Record cash', () async {
          final pick = await choose('Select a member', [
            for (final m in members)
              "${m['name']} • ${m['id'].substring(0, 8)}",
          ]);
          if (pick != null)
            profile(
              members.firstWhere((m) => pick.endsWith(m['id'].substring(0, 8))),
            );
        }),
        small('Membership starts after owner approval.'),
        gap(),
        for (final pending in [true, false]) ...[
          section(pending ? 'Awaiting approval' : 'Approved'),
          if (!rows.any((p) => p['pending'] == pending))
            small('No payments here.'),
          for (final p in rows.where((p) => p['pending'] == pending))
            tile(
              pending ? Icons.timelapse : Icons.verified_outlined,
              byId(p['id'])?['name'] ?? 'Member',
              "${money(p['amount'])} • ${p['source'] ?? 'Cash'} • ${p['date']}",
              () => approve(p),
              end: pending
                  ? TextButton(
                      onPressed: () => approve(p),
                      child: const Text('Review'),
                    )
                  : const Icon(Icons.check),
            ),
        ],
      ],
    );
  }

  Future<void> finances() async {
    if (!owner || !await unlock()) return;
    final period = day().substring(0, 7);
    int total(String k, String field) => here(k)
        .where((x) => x['date'].startsWith(period))
        .fold<int>(0, (a, b) => a + (b[field] as int));
    final sales = total('payments', 'amount'),
        cost = total('expenses', 'Amount');
    final action = await choose('This month • $branch', [
      'Received  ${money(sales)}',
      'Expenses  ${money(cost)}',
      'Net cash  ${money(sales - cost)}',
      '+ Expense',
      for (final e in here('expenses'))
        "${e['Description']} • ${money(e['Amount'])}",
    ]);
    if (action == '+ Expense') {
      final f = await form('New expense', {'Description': '', 'Amount': ''});
      if (f == null) return;
      list('expenses').add({
        ...f,
        'Amount': int.parse(f['Amount']!),
        'branch': branch,
        'date': day(),
      });
      save('Expense added');
    }
  }

  Future<void> manage(String k, String title, List<String> fields) async {
    if (!owner) return;
    if (['staff', 'equipment'].contains(k) && !await unlock()) return;
    final rows = k == 'plans' ? list(k) : here(k);
    final pick = await choose(title, [
      '+ Add',
      for (final r in rows) fields.map((f) => r[f]).join(' • '),
    ]);
    if (pick == null) return;
    final old = rows
        .where((r) => fields.map((f) => r[f]).join(' • ') == pick)
        .firstOrNull;
    final formData = await form(title, {
      for (final f in fields)
        f[0].toUpperCase() + f.substring(1): old?[f]?.toString() ?? '',
    });
    if (formData == null) return;
    final item = <String, dynamic>{'branch': branch};
    for (final f in fields) {
      final v = formData[f[0].toUpperCase() + f.substring(1)]!;
      item[f] = ['days', 'price'].contains(f) ? int.parse(v) : v;
    }
    if (k == 'plans' && item['price'] <= (old?['discount'] ?? 0))
      return toast('Price must exceed discount');
    if (k == 'plans' && rows.any((r) => r != old && r['name'] == item['name']))
      return toast('Plan already exists');
    if (old == null) {
      list(k).add(item);
    } else {
      old.addAll(item);
    }
    save('Updated $title');
  }

  Future<void> outreach() async {
    final group = await choose('WhatsApp • manual send', [
      'Renewal reminders',

      'Birthdays',
      'All members',
    ]);
    if (group == null) return;
    if (group == 'Renewal reminders') return renewals();
    final pool = members
        .where(
          (m) => switch (group) {
            'Birthdays' =>
              m['marketing'] == true &&
                  m['birthday'] == DateFormat('dd-MM').format(DateTime.now()),
            _ => m['marketing'] == true,
          },
        )
        .toList();
    if (pool.isEmpty) return toast('No members in this group');
    final who = await choose('Select recipient', [
      for (final m in pool) "${m['name']} • ${m['id'].substring(0, 8)}",
    ]);
    if (who == null) return;
    final m = pool.firstWhere((m) => who.endsWith(m['id'].substring(0, 8)));
    await compose(m, group);
  }

  Future<void> branches() async {
    final b = await choose('Switch branch', [
      ...list('branches'),
      if (owner) '+ Add branch',
    ]);
    if (b == null) return;
    if (b == '+ Add branch') {
      final f = await form('New branch', {'Branch name': ''});
      if (f == null) return;
      final name = f.values.first;
      if (list('branches').contains(name) || name == b)
        return toast('Choose another name');
      list('branches').add(name);
      branch = name;
      save('Branch created');
    } else {
      branch = b;
    }
    go(0);
  }

  Widget tools() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      section('Workspace'),
      if (owner) ...[
        tile(
          Icons.hub_outlined,
          'Branches',
          '${list('branches').length} locations',
          branches,
        ),
        tile(
          Icons.loyalty_outlined,
          'Membership plans',
          'Pricing and duration',
          () => manage('plans', 'Plans', ['name', 'days', 'price']),
        ),
        tile(
          Icons.chat_outlined,
          'WhatsApp',
          'Review reminders and greetings',
          outreach,
        ),
        tile(
          Icons.auto_awesome,
          'Campaign studio',
          'Posters, offers and scheduling',
          campaigns,
        ),
        tile(
          Icons.person_search_outlined,
          'Enquiries',
          'Trials and follow-ups',
          leads,
        ),
        tile(Icons.redeem, 'Referrals', 'Approve days and discounts', rewards),
        tile(
          Icons.admin_panel_settings_outlined,
          'Trainer access',
          'Branch permissions',
          access,
        ),
        tile(
          Icons.insights,
          'All branches',
          'Cash flow and conversions',
          report,
        ),
        tile(
          Icons.tune,
          'Gym preferences',
          'Freezing and notifications',
          policy,
        ),
        tile(
          Icons.local_offer_outlined,
          'Plan benefits',
          'Discounts and personal training',
          planExtras,
        ),
        tile(
          Icons.credit_card,
          'GymSetu subscription',
          cloud
              ? "${account['plan'] ?? 'Pilot'} • ${account['valid_until'] ?? 'Setup and pricing'}"
              : "Test • ${data['testPlan'] ?? 'Setup and pricing'} ${data['testUntil'] ?? ''}",
          () => checkout(),
        ),
        section('Owner tools'),
        tile(
          Icons.account_balance_wallet_outlined,
          'Monthly finances',
          'Receipts and expenses',
          finances,
        ),
        tile(
          Icons.badge_outlined,
          'Team & payroll',
          'Attendance, payouts and bonuses',
          team,
        ),
        tile(
          Icons.fitness_center,
          'Equipment',
          'Service dates and notes',
          () => manage('equipment', 'Equipment', [
            'Machine',
            'Service date',
            'Notes',
          ]),
        ),
        tile(
          Icons.history,
          'Activity',
          'Branch history',
          () => choose('Recent activity', [
            for (final e in here('log'))
              "${e['text']} • ${e['role']} • ${e['at']}",
            'Close',
          ]),
        ),
        tile(
          Icons.restore,
          'Restore members',
          'Recover removed records',
          () async {
            final removed = list('members')
                .where((m) => m['deleted'] == true && m['branch'] == branch)
                .toList();
            if (removed.isEmpty) return toast('No removed members');
            final s = await choose('Restore member', [
              for (final m in removed)
                "${m['name']} • ${m['id'].substring(0, 8)}",
            ]);
            if (s == null) return;
            removed.firstWhere(
              (m) => s.endsWith(m['id'].substring(0, 8)),
            )['deleted'] = false;
            save('Restored $s');
          },
        ),
      ],
      if (!owner && can('Enquiries'))
        tile(Icons.person_search, 'Enquiries', 'Follow-ups', leads),
      section('Preferences'),
      if (connected && !cloud)
        tile(
          Icons.cloud_outlined,
          'Cloud sign in',
          'Keep demo data separate',
          () {
            cloud = true;
            owner = true;
            data = {};
            version = 0;
            go(0);
            start();
          },
        ),
      tile(Icons.contrast, 'Appearance', 'System, light or dark', () async {
        final s = await choose('Appearance', ['System', 'Light', 'Dark']);
        if (s == null) return;
        final mode = ThemeMode.values.byName(s.toLowerCase());
        widget.theme(mode);
        prefs.setInt('mode', mode.index);
      }),
      if (!cloud)
        tile(
          Icons.swap_horiz,
          'Preview as ${owner ? 'trainer' : 'owner'}',
          'Demo only • sample data',
          () {
            owner = !owner;
            go(0);
          },
        ),
      if (cloud)
        tile(
          Icons.logout,
          'Sign out',
          'Remove cached data from this device',
          () async {
            if (dirty || syncing)
              return toast('Wait for sync before signing out');
            timer?.cancel();
            timer = null;
            await prefs.remove(cache);
            await db.auth.signOut();
            data = {};
            version = 0;
            owner = true;
            account = {};
            error = '';
            go(0);
          },
        ),
    ],
  );
  Future<void> login(bool register) async {
    final r = await form(register ? 'Create account' : 'Sign in', {
      'Email': '',
      'Password': '',
    }, action: 'Continue');
    if (r == null) return;
    try {
      if (register) {
        await db.auth.signUp(email: r['Email'], password: r['Password']!);
      } else {
        await db.auth.signInWithPassword(
          email: r['Email'],
          password: r['Password']!,
        );
      }
      if (db.auth.currentUser == null)
        return toast('Check your email to confirm sign-up.');
      await start();
    } catch (_) {
      toast('Check email, password and network.');
    }
  }

  Widget welcome() => Scaffold(
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Mark(size: 76),
              gap(18),
              heading('GymSetu', 36),
              gap(6),
              small('Your gym, in one place.'),
              gap(24),
              if (db.auth.currentUser != null && !syncing)
                TextButton(
                  onPressed: () async {
                    timer?.cancel();
                    timer = null;
                    await db.auth.signOut();
                    if (mounted) setState(() => error = '');
                  },
                  child: const Text('Sign out'),
                ),
              if (syncing)
                const CircularProgressIndicator()
              else if (db.auth.currentUser == null) ...[
                FilledButton(
                  onPressed: () => login(false),
                  child: const Text('Sign in'),
                ),
                TextButton(
                  onPressed: () => login(true),
                  child: const Text('Create account'),
                ),
                TextButton(
                  onPressed: () async {
                    cloud = false;
                    owner = true;
                    await start();
                  },
                  child: const Text('Explore demo'),
                ),
              ] else if (error == 'Subscription required') ...[
                FilledButton(
                  onPressed: () => checkout(),
                  child: const Text('Set up or renew subscription'),
                ),
                TextButton(
                  onPressed: sync,
                  child: const Text('Refresh payment status'),
                ),
              ] else if (error.isNotEmpty)
                FilledButton(
                  onPressed: sync,
                  child: Text(
                    error == 'Suspended'
                        ? 'Suspended • Retry'
                        : 'Retry connection',
                  ),
                )
              else
                FilledButton(
                  onPressed: () async {
                    final f = await form('First location', {
                      'Gym name': '',
                      'Branch name': '',
                    });
                    if (f == null) return;
                    branch = f['Branch name']!;
                    owner = true;
                    data = empty(f['Gym name']!, branch);
                    save('Workspace created');
                  },
                  child: const Text('Set up gym'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    if (!ready || !introduced)
      return Intro(
        busy: !ready,
        finish: () {
          if (mounted && !introduced) setState(() => introduced = true);
        },
      );
    if (data.isEmpty) return welcome();
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 12, 14, 14),
                  child: Row(
                    children: [
                      const Mark(),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            heading('GymSetu', 20),
                            small(
                              cloud
                                  ? (error.isNotEmpty
                                        ? error
                                        : dirty
                                        ? 'Sync pending'
                                        : data['gym'])
                                  : 'Demo • ${owner ? 'Owner' : 'Trainer'}',
                            ),
                          ],
                        ),
                      ),
                      Flexible(
                        child: TextButton.icon(
                          onPressed: branches,
                          icon: const Icon(Icons.place_outlined, size: 17),
                          label: Text(
                            '$branch',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (syncing) const LinearProgressIndicator(minHeight: 2),
                if (error == 'Conflict')
                  TextButton(
                    onPressed: () async {
                      if (await confirm(
                        'Reload cloud copy?',
                        'Discard unsynced changes on this device?',
                      )) {
                        dirty = false;
                        version = -1;
                        error = '';
                        await sync();
                      }
                    },
                    child: const Text('Sync conflict • Review cloud reload'),
                  ),
                Expanded(
                  child: Reveal(
                    key: ValueKey('page-$branch-$tab'),
                    child: ListView(
                      key: ValueKey('$branch-$tab'),
                      padding: const EdgeInsets.fromLTRB(18, 4, 18, 36),
                      children: [
                        switch (tab) {
                          0 => home(),
                          1 => people(),
                          3 => payments(),
                          _ => tools(),
                        },
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: !owner && tab == 4 ? 3 : tab,
        onDestinationSelected: (i) async {
          if (i == 2) return scan();
          if (i == 3 && owner && !await unlock()) return;
          go(!owner && i == 3 ? 4 : i);
        },
        height: 74,
        indicatorColor: lime,
        indicatorShape: const StadiumBorder(),
        destinations: [
          for (final entry in [
            (Icons.grid_view_rounded, 'Home'),
            (Icons.people_outline, 'Members'),
            (Icons.qr_code_scanner, 'Check in'),
            if (owner) (Icons.wallet_outlined, 'Payments'),
            (Icons.tune, 'More'),
          ])
            NavigationDestination(
              icon: entry.$2 == 'Check in'
                  ? Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: lime,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(entry.$1, color: ink),
                    )
                  : Icon(entry.$1),
              selectedIcon: Icon(entry.$1, color: ink),
              label: entry.$2,
            ),
        ],
      ),
    );
  }
}
