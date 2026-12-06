/// Chairside constants and optional backend configuration.
///
/// When SUPABASE_URL or SUPABASE_ANON_KEY are absent, the app falls back
/// to [MockFeedRepository] and runs fully offline on bundled sample data.
class AppConfig {
  const AppConfig._();

  /// Finite session cap. A session never shows more than this many stories.
  static const int sessionCap = 6;

  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool get hasBackend =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  static const String appTitle = 'Chairside';
  static const String caughtUpMessage =
      "You're all caught up for today. Rest easy.";
  static const String quietCompanyLine =
      'Curated for quiet company in the chair';
}
