import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/main.dart';
import 'package:pulse/services/demo_backend.dart';
import 'package:pulse/state/auth_controller.dart';
import 'package:pulse/state/theme_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('demo mode: login → chat list', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final theme = await ThemeController.load();
    final auth = AuthController(DemoAuthGateway());
    await tester.pumpWidget(
      PulseApp(
        theme: theme,
        auth: auth,
        backend: DemoChatBackend(botDelayScale: 0),
      ),
    );
    expect(find.text('Demo'), findsOneWidget);
    expect(find.text('Continue as guest'), findsOneWidget);

    await tester.tap(find.text('Continue as guest'));
    await tester.pumpAndSettle(const Duration(milliseconds: 500));
    expect(find.text('Chats'), findsWidgets);
    expect(find.text('Pulse Bot'), findsOneWidget);
  });
}
