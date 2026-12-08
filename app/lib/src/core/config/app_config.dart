/// Chairside constants and optional backend configuration.
///
/// In debug/profile mode when SUPABASE_URL or SUPABASE_ANON_KEY are absent,
/// [defaultFeedRepository] uses [MockFeedRepository] on bundled sample data.
/// In release mode, missing configuration fails fast instead of falling back
/// silently to mock sample data.
class AppConfig {
  const AppConfig._();

  /// Finite session cap. A session never shows more than this many stories.
  static const int sessionCap = 6;

  /// Maximum published stories fetched in one unparameterized request before
  /// filtering strictly in memory.
  static const int feedFetchLimit = 360;

  /// HTTP request timeout enforced on every network call.
  static const Duration httpTimeout = Duration(seconds: 12);

  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY');

  static String normalizeBaseUrl(String raw) {
    final trimmed = raw.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isEmpty) return '';
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        uri.host.trim().isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      return '';
    }
    return trimmed;
  }

  static bool isValidHttpsBaseUrl(String raw) =>
      normalizeBaseUrl(raw).isNotEmpty;

  static String get normalizedSupabaseUrl => normalizeBaseUrl(supabaseUrl);

  static bool get hasBackend =>
      normalizedSupabaseUrl.isNotEmpty && supabaseAnonKey.trim().isNotEmpty;

  static const String appTitle = 'Chairside';
  static const String appVersion = '1.0.0';
  static const String caughtUpMessage =
      "You're all caught up for today. Rest easy.";
  static const String quietCompanyLine =
      'Curated for quiet company in the chair';
  static const String offlineCacheBannerText =
      'Offline - showing your last saved edition';

  static const String editorialMasthead = 'Chairside Editorial Desk';
  static const String privacyPolicyUrl = 'https://readchairside.com/privacy';
  static const String editorialStandardsUrl =
      'https://readchairside.com/editorial-standards';
  static const String editorialEmail = 'editorial@readchairside.com';

  static const String medicalDisclaimerVerbatim =
      'Chairside is not a medical device and does not diagnose, treat, cure, or prevent any medical condition.';
  static const String clinicianGuidance =
      'Chairside shares plain-language summaries of published cancer research for informational reading only. Always discuss treatments, clinical trials, and side effects with your oncologist or care team before making any care decisions.';
  static const String endOfFeedDisclaimer =
      'For informational reading only, not medical advice. Always discuss treatment options with your oncologist or care team.';
  static const String headerDisclaimerLine =
      'Curated oncology research summaries \u00B7 Educational only, not medical advice';
  static const String savedEndOfFeedMessage = 'End of your saved stories';
  static const String inactiveSavedStoryBannerText =
      'Verify status with your care team: this summary is no longer active in the live Chairside feed';
  static const int maxClinicQuestionLength = 280;
}
