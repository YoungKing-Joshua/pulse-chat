import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_scope.dart';
import 'config/env.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/setup_screen.dart';
import 'services/chat_service.dart';
import 'state/auth_controller.dart';
import 'state/theme_controller.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final theme = await ThemeController.load();

  if (!Env.isConfigured) {
    runApp(PulseApp(theme: theme));
    return;
  }

  await Supabase.initialize(url: Env.supabaseUrl, anonKey: Env.supabaseAnonKey);
  final client = Supabase.instance.client;
  runApp(
    PulseApp(
      theme: theme,
      auth: AuthController(client.auth),
      service: ChatService(client),
    ),
  );
}

class PulseApp extends StatelessWidget {
  const PulseApp({super.key, required this.theme, this.auth, this.service});
  final ThemeController theme;
  final AuthController? auth;
  final ChatService? service;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([theme, ?auth]),
      builder: (context, _) {
        final Widget home;
        if (auth == null) {
          home = const SetupScreen();
        } else {
          home = auth!.signedIn ? const HomeScreen() : const LoginScreen();
        }
        final app = MaterialApp(
          title: 'Pulse',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: theme.mode,
          home: home,
        );
        if (auth == null) return app;
        return AppScope(
          theme: theme,
          auth: auth!,
          service: service!,
          child: app,
        );
      },
    );
  }
}
