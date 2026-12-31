import 'package:flutter_test/flutter_test.dart';
import 'package:gymsetu/main.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:gymsetu/config.dart';

void main() {
  testWidgets('Cloud landing and isolated demo', (t) async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: endpoint,
      publishableKey: key,
      authOptions: const FlutterAuthClientOptions(
        detectSessionInUri: false,
        autoRefreshToken: false,
      ),
    );
    cloud = true;
    connected = true;
    await t.pumpWidget(const GymSetu());
    await t.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    await t.tap(find.text('Explore demo'));
    await t.pumpAndSettle();
    expect(find.text('Overview'), findsOneWidget);
    expect(cloud, isFalse);
    await t.tap(find.text('More'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Cloud sign in'));
    await t.pumpAndSettle();
    await t.tap(find.text('Cloud sign in'));
    await t.pumpAndSettle();
    expect(find.text('Sign in'), findsOneWidget);
    Supabase.instance.client.auth.stopAutoRefresh();
  });
}
