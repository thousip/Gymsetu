import 'model.dart';

const powers = [
  'Check in',
  'Add members',
  'Edit members',
  'Remove members',
  'Coaching',
  'Enquiries',
  'Share cards',
];
void upgrade(RowData data) {
  for (final k in ['referrals', 'campaigns', 'trainers', 'receipts']) {
    data.putIfAbsent(k, () => []);
  }
  data.putIfAbsent(
    'policies',
    () => <String, dynamic>{
      'freeze': true,
      'birthday': false,
      'renewals': false,
    },
  );
}

int subscriptionPrice(String plan, int count) => plan == 'Setup'
    ? 299
    : plan == 'Yearly'
    ? 7999 + 399 * 12 * (count - 1)
    : 799 + 399 * (count - 1);
int membershipPrice(RowData p) =>
    (p['price'] - (p['discount'] ?? 0)).clamp(0, p['price']).toInt();
bool applyReward(RowData event, RowData member) {
  if (event['status'] != 'Pending' ||
      event['for'] != member['id'] ||
      member['deleted'] == true ||
      member['frozen'] != null)
    return false;
  if (event['kind'] == 'Days') {
    if (left(member) < 0) return false;
    renew(member, event['value']);
  } else {
    member['credit'] = (member['credit'] ?? 0) + event['value'];
  }
  event['status'] = 'Approved';
  event['date'] = day();
  return true;
}

int balance(RowData m) => (membershipPrice(m['plan']) - (m['credit'] ?? 0))
    .clamp(0, 99999999)
    .toInt();
List inactive(List members, List visits, int days) {
  final recent = {
    for (final v in visits)
      if (v['date'].compareTo(day(1 - days)) >= 0) v['id'],
  };
  return members
      .where(
        (m) =>
            !recent.contains(m['id']) &&
            left(m) >= 0 &&
            m['frozen'] == null &&
            (m['joined'] ?? '').compareTo(day(1 - days)) < 0,
      )
      .toList();
}

String intent(String text) {
  final t = text.toLowerCase();
  for (final e in {
    'income': [
      'earn',
      'revenue',
      'income',
      'profit',
      'collection',
      'कमाई',
      'आय',
      'ఆదాయం',
      'సంపాద',
      'aamdani',
      'kamai',
    ],
    'inactive': [
      'absent',
      'inactive',
      'visited',
      'missing',
      'नहीं आए',
      'नहीं आये',
      'రాలే',
      'raledu',
    ],
    'renew': [
      'remind',
      'renew',
      'expir',
      'याद',
      'रिमाइंड',
      'గడువు',
      'రిమైండ',
      'renewal',
    ],
    'attendance': [
      'attendance',
      'check in',
      'check-in',
      'उपस्थिति',
      'हाजिरी',
      'హాజరు',
    ],
    'offers': ['offer', 'poster', 'campaign', 'ऑफर', 'ఆఫర్'],
    'members': ['members', 'सदस्य', 'సభ్య', 'మెంబర్'],
  }.entries) {
    if (e.value.any(t.contains)) return e.key;
  }
  return 'help';
}

List audience(List members, String group, List visits) {
  if (group == 'Inactive') members = inactive(members, visits, 10);
  return members
      .where(
        (m) =>
            m['marketing'] == true &&
            m['deleted'] != true &&
            m['phone'] != '' &&
            switch (group) {
              'Expired' => left(m) < 0,
              'Active' => left(m) >= 0 && m['frozen'] == null,
              'Birthdays' =>
                m['birthday'] ==
                    '${day().substring(8)}-${day().substring(5, 7)}',
              _ => true,
            },
      )
      .toList();
}
