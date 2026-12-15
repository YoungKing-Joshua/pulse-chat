import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pulse/app_scope.dart';
import 'package:pulse/models/models.dart';
import 'package:pulse/screens/conversation_screen.dart';
import 'package:pulse/services/demo_backend.dart';
import 'package:pulse/state/auth_controller.dart';
import 'package:pulse/state/theme_controller.dart';
import 'package:pulse/theme/app_theme.dart';
import 'package:pulse/widgets/message_bubble.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('scrolling to the top loads older history', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final theme = await tester.runAsync(ThemeController.load);
    final backend = DemoChatBackend(botDelayScale: 0);
    await tester.binding.setSurfaceSize(const Size(500, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      AppScope(
        theme: theme!,
        auth: AuthController(DemoAuthGateway()),
        backend: backend,
        child: MaterialApp(
          theme: AppTheme.light,
          home: ConversationScreen(
            conversationId: 'c-ava',
            other: Profile(id: 'bot-ava', name: 'Ava Chen', isGuest: false),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    // Only the newest page is loaded: no day separator for the oldest day yet.
    expect(find.byType(DaySeparator), findsNothing);

    // Fling toward older messages until the whole history has loaded and the
    // first day's separator is built.
    for (
      var i = 0;
      i < 40 && find.byType(DaySeparator).evaluate().isEmpty;
      i++
    ) {
      await tester.fling(find.byType(ListView), const Offset(0, 600), 3000);
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(find.byType(DaySeparator), findsWidgets);
    expect(find.text('No messages yet.\nSay hi to Ava Chen 👋'), findsNothing);
  });
}
