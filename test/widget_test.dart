import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/main.dart';
import 'package:pulse/state/theme_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('shows setup screen when Supabase is not configured', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final theme = await ThemeController.load();
    await tester.pumpWidget(PulseApp(theme: theme));
    expect(find.text('Connect Supabase'), findsOneWidget);
  });
}
