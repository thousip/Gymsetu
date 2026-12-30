import 'dart:math';

typedef RowData = Map<String, dynamic>;
String token() => List.generate(
  16,
  (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();
String day([int delta = 0]) => DateTime.now()
    .add(Duration(days: delta))
    .toIso8601String()
    .substring(0, 10);
int left(RowData member) =>
    DateTime.parse(member['until']).difference(DateTime.parse(day())).inDays;
String status(RowData m) => m['frozen'] != null
    ? 'Frozen'
    : left(m) < 0
    ? 'Expired'
    : left(m) < 7
    ? 'Due soon'
    : 'Active';
String? blocked(RowData m, String branch, List visits) {
  if (m['branch'] != branch) return 'Registered at another branch';
  if (m['deleted'] == true) return 'Removed member';
  if (m['frozen'] != null) return 'Membership frozen';
  if (left(m) < 0) return 'Expired • Owner approval required';
  if (visits.any((v) => v['id'] == m['id'] && v['date'] == day()))
    return 'Already checked in today';
  return null;
}

void renew(RowData m, int days) {
  m['until'] = day(max(0, left(m)) + days);
}

List<int> reminderDays() => [7, 6, 5, 4, 3, 2, 1, -1, -2, -3, -4, -5, -6, -7];
bool reminderDue(RowData m, List payments) =>
    m['deleted'] != true &&
    m['frozen'] == null &&
    reminderDays().contains(left(m)) &&
    !payments.any((p) => p['id'] == m['id'] && p['pending'] == true);
RowData empty(String gym, String branch) => {
  'gym': gym,
  'branches': [branch],
  'members': [],
  'visits': [],
  'payments': [],
  'plans': [
    {'name': 'Monthly', 'days': 30, 'price': 1500},
  ],
  'expenses': [],
  'leads': [],
  'staff': [],
  'log': [],
  'drafts': [],
  'equipment': [],
};
RowData sample() {
  final d = empty('Iron District', 'Madhapur');
  d['branches'].add('Kondapur');
  d['plans'].add({'name': 'Quarterly', 'days': 90, 'price': 3900});
  final names =
      'Aarav Reddy,Meera Shah,Arjun Rao,Sana Khan,Vikram Das,Kavya Nair,Ali Hassan,Diya Jain,Ravi Kumar,Priya Roy,Anil Babu,Saira Ali,Kiran Raj,Isha Patel,John Paul,Rohit Sen,Shreya Rao,Dev Joshi'
          .split(',');
  for (int i = 0; i < names.length; i++) {
    final id = token();
    d['members'].add({
      'name': names[i],
      'id': id,
      'branch': i < 16 ? 'Madhapur' : 'Kondapur',
      'until': day(i < 5 ? i - 2 : i + 8),
      'plan': d['plans'][i % 2],
      'phone': '',
      'language': 'English',
    });
    if (i != 1)
      d['payments'].add({
        'id': id,
        'date': day(),
        'branch': i < 16 ? 'Madhapur' : 'Kondapur',
        'amount': d['plans'][i % 2]['price'],
        'pending': i == 0,
        'days': 30,
      });
    for (int j = 0; j < 7; j++) {
      if (i >= 2 && i < [10, 13, 9, 15, 7, 12, 8][j])
        d['visits'].add({'id': id, 'date': day(-j), 'branch': 'Madhapur'});
    }
  }
  return d;
}
