import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gymsetu/main.dart';
import 'package:gymsetu/model.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Access checks and owner renewal', () {
    final m = sample()['members'][0];
    expect(blocked(m, 'Madhapur', []), contains('Expired'));
    renew(m, 30);
    expect(left(m), 30);
    expect(blocked(m, 'Kondapur', []), isNotNull);
    expect(blocked(m, 'Madhapur', []), isNull);
    expect(
      blocked(m, 'Madhapur', [
        {'id': m['id'], 'date': day()},
      ]),
      isNotNull,
    );
    m['frozen'] = day();
    expect(blocked(m, 'Madhapur', []), isNotNull);
  });
  test('No reminders after receipt or outside the two windows', () {
    final m = sample()['members'][1];
    for (int i = -10; i <= 10; i++) {
      m['until'] = day(i);
      expect(reminderDue(m, []), i != 0 && i.abs() <= 7);
      expect(
        reminderDue(m, [
          {'id': m['id'], 'pending': true},
        ]),
        isFalse,
      );
    }
  });
  testWidgets('Owner approves payment and opens member list', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(const GymSetu());
    await tester.pumpAndSettle();
    expect(find.text('Overview'), findsOneWidget);
    await tester.tap(find.text('Payments'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(find.text('Review'), findsNothing);
    await tester.tap(find.text('Members').last);
    await tester.pumpAndSettle();
    expect(find.text('Aarav Reddy'), findsOneWidget);
  });
  testWidgets('Dark theme, branch switch and trainer restrictions', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'mode': 2});
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(const GymSetu());
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.text('Overview'))).brightness,
      Brightness.dark,
    );
    await tester.tap(find.textContaining('Madhapur'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kondapur'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Kondapur'), findsOneWidget);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Preview as trainer'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Preview as trainer'));
    await tester.pumpAndSettle();
    expect(find.text('Payments'), findsNothing);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('Owner tools'), findsNothing);
  });
  test('Owner chooses follow-up after a week, payment suspends reminders', () {
    final m = sample()['members'][1];
    m['until'] = day(-8);
    expect(queueFor(m, []), 'Owner decision');
    m['follow'] = 'Continue daily';
    expect(queueFor(m, []), 'Due today');
    m['draftDay'] = day();
    expect(queueFor(m, []), 'Opened today');
    m['follow'] = 'Stop';
    expect(queueFor(m, []), 'Paused');
    m['follow'] = 'Follow up';
    expect(queueFor(m, []), 'Follow up');
    expect(
      queueFor(m, [
        {'pending': true, 'id': m['id']},
      ]),
      '',
    );
    renew(m, 30);
    expect(m['follow'], isNull);
    expect(queueFor(m, []), '');
  });
  test('Payroll preserves rates by month and prevents overpayment', () {
    final s = sample()['staff'][0];
    final l = ledger(s, '2026-12');
    l['bonus'] = 800;
    expect(outstanding(l), 20000);
    expect(payStaff(l, 5000), isTrue);
    expect(payStaff(l, 15001), isFalse);
    s['Salary'] = '20000';
    expect(outstanding(ledger(s, '2027-01')), 21200);
    expect(outstanding(ledger(s, '2026-12')), 15000);
  });
  testWidgets('Branded startup and renewal desk', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(360, 800);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(const GymSetu());
    await t.pump(const Duration(milliseconds: 650));
    expect(find.text('GymS'), findsOneWidget);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Renewal desk'));
    await t.pumpAndSettle();
    expect(find.textContaining('Due today'), findsOneWidget);
    await t.tap(find.text('Meera Shah').last);
    await t.pumpAndSettle();
    expect(find.text('Review WhatsApp message'), findsOneWidget);
  });
  testWidgets('Owner marks staff attendance', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(const GymSetu());
    await t.pumpAndSettle();
    await t.tap(find.text('More'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Team & payroll'));
    await t.pumpAndSettle();
    for (final label in [
      'Team & payroll',
      'Nikhil Rao',
      'Today • Mark attendance',
      'Present',
    ]) {
      await t.tap(find.text(label).last);
      await t.pumpAndSettle();
    }
    expect(find.text('Attendance saved'), findsOneWidget);
  });
}
