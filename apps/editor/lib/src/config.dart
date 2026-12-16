/// The Editor's settings, fixed when it is built.
library;

/// Read from `--dart-define` values at build time. Neither is secret: the
/// desk's publishable key only lets a browser ask Supabase Auth for a
/// session, and every table refuses requests without an editor's aal2
/// session. They are still kept out of the repository so a fork never
/// points at Chairside's desk by accident.
final class EditorConfig {
  const EditorConfig({required this.supabaseUrl, required this.publishableKey});

  factory EditorConfig.fromEnvironment() => const EditorConfig(
    supabaseUrl: String.fromEnvironment('SUPABASE_URL'),
    publishableKey: String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
  );

  final String supabaseUrl;
  final String publishableKey;

  /// Where the owner starts the publish job by hand.
  static const publishWorkflowUrl =
      'https://github.com/radiofreelove/chairside/actions/workflows/publish.yml';

  /// The publish job's scheduled runs, in UTC.
  static const publishTimesUtc = ['14:07', '17:07', '20:07', '23:07'];

  /// What is wrong with the settings, or null when they will work.
  String? get problem {
    final url = Uri.tryParse(supabaseUrl);
    if (supabaseUrl.isEmpty || publishableKey.isEmpty) {
      return 'This build has no desk address. Build it with SUPABASE_URL and '
          'SUPABASE_PUBLISHABLE_KEY set (see apps/editor/README.md).';
    }
    if (url == null || url.scheme != 'https' || url.host.isEmpty) {
      return 'The desk address must be an https URL.';
    }
    if (!publishableKey.startsWith('sb_publishable_')) {
      return 'The desk key must be a publishable key (sb_publishable_...). '
          'Never build the Editor with a secret key.';
    }
    return null;
  }
}
