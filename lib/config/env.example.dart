/// Copy this file to `env.dart` (git-ignored) and fill in your project values.
/// Supabase dashboard → Project Settings → API.
class Env {
  static const supabaseUrl = 'https://YOUR_PROJECT_REF.supabase.co';
  static const supabaseAnonKey = 'YOUR_SUPABASE_ANON_KEY';

  static bool get isConfigured =>
      !supabaseUrl.contains('YOUR_PROJECT_REF') &&
      !supabaseAnonKey.startsWith('YOUR_');
}
