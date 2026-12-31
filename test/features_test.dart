import 'package:flutter_test/flutter_test.dart';
import 'package:gymsetu/model.dart';
import 'package:gymsetu/features.dart';
import 'package:gymsetu/main.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('Upgrade, plan math and annual branch cost', () {
    final d = sample();
    upgrade(d);
    upgrade(d);
    expect(subscriptionPrice('Setup', 4), 299);
    expect(subscriptionPrice('Yearly', 2), 12787);
    expect(subscriptionPrice('Monthly', 3), 1597);
    expect(membershipPrice({'price': 1500, 'discount': 200}), 1300);
  });
  test('Rewards require review and cannot be redeemed twice', () {
    final m = sample()['members'][5];
    final before = left(m);
    final e = <String, dynamic>{
      'status': 'Pending',
      'for': m['id'],
      'kind': 'Days',
      'value': 5,
    };
    expect(applyReward(e, m), true);
    expect(left(m), before + 5);
    expect(applyReward(e, m), false);
  });
  test('Campaign excludes non-consenting members and late joiners', () {
    final m = sample()['members'][5];
    m['phone'] = '0000000000';
    expect(audience([m], 'Active', []), isEmpty);
    m['marketing'] = true;
    expect(audience([m], 'Active', []), hasLength(1));
    m['joined'] = day();
    expect(inactive([m], [], 10), isEmpty);
  });
  test('Voice intent uses mixed-language keywords', () {
    expect(intent('ఆదాయం ఎంత'), 'income');
    expect(intent('आज की हाजिरी'), 'attendance');
    expect(intent('Who has not visited in 10 days?'), 'inactive');
  });
  testWidgets('Demo online payment waits for separate approval', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(const GymSetu());
    await t.pumpAndSettle();
    for (final s in [
      'Members',
      'Meera Shah',
      'Test online payment',
      'Confirm',
      'Payments',
    ]) {
      await t.tap(find.text(s).last);
      await t.pumpAndSettle();
    }
    expect(find.text('Review'), findsNWidgets(2));
  });
  testWidgets('Owner tools render on a narrow screen', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(const GymSetu());
    await t.pumpAndSettle();
    await t.tap(find.text('More'));
    await t.pumpAndSettle();
    for (final title in [
      'Campaign studio',
      'Trainer access',
      'Referrals',
      'All branches',
      'Team & payroll',
    ]) {
      expect(find.text(title), findsOneWidget);
    }
  });
}
