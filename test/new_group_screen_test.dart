import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse/app_scope.dart';
import 'package:pulse/screens/new_group_screen.dart';
import 'package:pulse/services/demo_backend.dart';
import 'package:pulse/state/auth_controller.dart';
import 'package:pulse/state/theme_controller.dart';
import 'package:pulse/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Create needs a name and 2+ people, then creates the group', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final theme = (await tester.runAsync(ThemeController.load))!;
    final backend = DemoChatBackend(botDelayScale: 1000000);
    (String, String)? result;

    await tester.binding.setSurfaceSize(const Size(500, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      AppScope(
        theme: theme,
        auth: AuthController(DemoAuthGateway()),
        backend: backend,
        child: MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async {
                    result = await Navigator.of(context).push<(String, String)>(
                      MaterialPageRoute(builder: (_) => const NewGroupScreen()),
                    );
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    bool createEnabled() =>
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Create'))
            .onPressed !=
        null;

    expect(createEnabled(), isFalse);
    expect(find.text('Pick at least 2 people (0 selected)'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Group name'),
      'Book club',
    );
    await tester.tap(find.text('Ava Chen'));
    await tester.pump();
    expect(createEnabled(), isFalse, reason: 'only one person picked');

    await tester.tap(find.text('Sam Rivera'));
    await tester.pump();
    expect(find.text('2 people selected'), findsOneWidget);
    expect(createEnabled(), isTrue);

    await tester.tap(find.widgetWithText(TextButton, 'Create'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.$2, 'Book club');
    final chats = await backend.fetchChats();
    expect(
      chats.where((c) => c.isGroup && c.title == 'Book club'),
      hasLength(1),
    );
  });
}
