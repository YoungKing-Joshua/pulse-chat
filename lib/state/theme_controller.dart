import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Holds the light/dark choice and remembers it between launches.
class ThemeController extends ChangeNotifier {
  ThemeController._(this._mode);

  static const _key = 'theme_mode';
  ThemeMode _mode;
  ThemeMode get mode => _mode;

  static Future<ThemeController> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_key);
    return ThemeController._(
      ThemeMode.values.where((m) => m.name == saved).firstOrNull ??
          ThemeMode.system,
    );
  }

  bool isDark(BuildContext context) =>
      _mode == ThemeMode.dark ||
      (_mode == ThemeMode.system &&
          MediaQuery.platformBrightnessOf(context) == Brightness.dark);

  Future<void> toggle(BuildContext context) =>
      setMode(isDark(context) ? ThemeMode.light : ThemeMode.dark);

  Future<void> setMode(ThemeMode mode) async {
    _mode = mode;
    notifyListeners();
    (await SharedPreferences.getInstance()).setString(_key, _mode.name);
  }
}
