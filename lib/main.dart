import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_scope.dart';
import 'config/env.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/chat_backend.dart';
import 'services/demo_backend.dart';
import 'services/supabase_chat_backend.dart';
import 'state/auth_controller.dart';
import 'state/theme_controller.dart';
import 'theme/app_theme.dart';
import 'theme/tokens.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final theme = await ThemeController.load();

  // Placeholder keys → run on the in-memory demo backend automatically.
  if (!Env.isConfigured) {
    runApp(
      PulseApp(
        theme: theme,
        auth: AuthController(DemoAuthGateway()),
        backend: DemoChatBackend(),
      ),
    );
    return;
  }

  await Supabase.initialize(url: Env.supabaseUrl, anonKey: Env.supabaseAnonKey);
  final client = Supabase.instance.client;
  runApp(
    PulseApp(
      theme: theme,
      auth: AuthController(SupabaseAuthGateway(client.auth)),
      backend: SupabaseChatBackend(client),
    ),
  );
}

class PulseApp extends StatelessWidget {
  const PulseApp({
    super.key,
    required this.theme,
    required this.auth,
    required this.backend,
  });
  final ThemeController theme;
  final AuthController auth;
  final ChatBackend backend;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      theme: theme,
      auth: auth,
      backend: backend,
      child: ListenableBuilder(
        listenable: Listenable.merge([theme, auth]),
        builder: (context, _) => MaterialApp(
          title: 'Pulse',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: theme.mode,
          builder: (context, child) => Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: Sizes.maxContentWidth,
              ),
              child: child,
            ),
          ),
          home: auth.signedIn ? const HomeScreen() : const LoginScreen(),
        ),
      ),
    );
  }
}
