import 'package:flutter/widgets.dart';

import 'services/chat_backend.dart';
import 'state/auth_controller.dart';
import 'state/theme_controller.dart';

/// Makes the app-wide singletons reachable without a DI package.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.theme,
    required this.auth,
    required this.backend,
    required super.child,
  });

  final ThemeController theme;
  final AuthController auth;
  final ChatBackend backend;

  static AppScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope old) => false;
}
