import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse/app_scope.dart';
import 'package:pulse/screens/settings_screen.dart';
import 'package:pulse/services/demo_backend.dart';
import 'package:pulse/state/auth_controller.dart';
import 'package:pulse/state/theme_controller.dart';
import 'package:pulse/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<(ThemeController, AuthController, DemoChatBackend)> pumpSettings(
  WidgetTester tester,
) async {
  SharedPreferences.setMockInitialValues({});
  final theme = (await tester.runAsync(ThemeController.load))!;
  final gateway = DemoAuthGateway();
  await gateway.signInGuest();
  final auth = AuthController(gateway);
  final backend = DemoChatBackend(botDelayScale: 0);
  await tester.binding.setSurfaceSize(const Size(500, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    AppScope(
      theme: theme,
      auth: auth,
      backend: backend,
      child: ListenableBuilder(
        listenable: theme,
        builder: (_, _) => MaterialApp(
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: theme.mode,
          home: const Scaffold(body: SettingsScreen()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (theme, auth, backend);
}

void main() {
  testWidgets('shows the profile, demo badge and about info', (tester) async {
    await pumpSettings(tester);
    expect(find.text('Demo User'), findsOneWidget);
    expect(find.text('Guest session'), findsOneWidget);
    expect(find.text('Demo'), findsOneWidget);
    expect(find.textContaining('Version $appVersion'), findsOneWidget);
  });

  testWidgets('renames the user and validates input', (tester) async {
    final (_, _, backend) = await pumpSettings(tester);
    await tester.tap(find.byTooltip('Edit display name'));
    await tester.pumpAndSettle();

    // Empty name is rejected and the dialog stays open.
    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Enter a name.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Maya K');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Maya K'), findsOneWidget);
    expect((await backend.fetchMyProfile()).name, 'Maya K');
  });

  testWidgets('theme segments switch and persist the mode', (tester) async {
    final (theme, _, _) = await pumpSettings(tester);
    expect(theme.mode, ThemeMode.system);
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(theme.mode, ThemeMode.dark);
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(theme.mode, ThemeMode.light);
    final prefs = await tester.runAsync(SharedPreferences.getInstance);
    expect(prefs!.getString('theme_mode'), 'light');
  });

  testWidgets('sign out asks first, and warns guests', (tester) async {
    final (_, auth, _) = await pumpSettings(tester);
    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Guest accounts can’t be recovered'),
      findsOneWidget,
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(auth.signedIn, isTrue);

    await tester.tap(find.text('Sign out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Sign out'));
    await tester.pumpAndSettle();
    expect(auth.signedIn, isFalse);
  });

  test('demo backend rejects an invalid name', () async {
    final b = DemoChatBackend(botDelayScale: 0);
    expect(() => b.updateDisplayName(''), throwsArgumentError);
    expect(() => b.updateDisplayName('x' * 41), throwsArgumentError);
  });
}
