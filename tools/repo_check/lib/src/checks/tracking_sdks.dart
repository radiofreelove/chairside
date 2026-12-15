import '../check.dart';
import '../repo.dart';

/// No package that collects data about readers, and no AI client in the
/// reader app.
final class TrackingSdksCheck implements Check {
  /// Banned anywhere: analytics, crash reporting, ads, attribution, push
  /// marketing and Firebase.
  static final _banned = RegExp(
    r'^[ \t]+((?:firebase|cloud_firestore|google_mobile_ads|google_analytics|'
    r'sentry|amplitude|mixpanel|segment_analytics|appsflyer|adjust_sdk|'
    r'facebook_|flutter_facebook|onesignal|posthog|datadog|newrelic|bugsnag|'
    r'instabug|flutter_branch|smartlook|google_generative_ai)[a-z0-9_]*)[ \t]*:',
    multiLine: true,
  );

  /// Banned in the reader app only: anything that talks to an AI service.
  static final _readerBanned = RegExp(
    r'^[ \t]+((?:chairside_gemini|firebase_ai|firebase_vertexai|openai|'
    r'anthropic|google_generative|langchain)[a-z0-9_]*)[ \t]*:',
    multiLine: true,
  );

  static const readerPrefix = 'apps/reader/';

  @override
  String get name => 'tracking_sdks';

  @override
  String get description =>
      'No analytics, ads, crash or Firebase packages; no AI client in the reader app.';

  @override
  List<Finding> run(Repo repo) {
    final findings = <Finding>[];
    for (final file in repo.files) {
      if (!file.endsWith('pubspec.yaml')) {
        continue;
      }
      final text = repo.text(file);
      if (text == null) {
        continue;
      }
      for (final match in _banned.allMatches(text)) {
        findings.add(
          Finding(
            name,
            file,
            'Package ${match.group(1)} is not allowed; Chairside collects no data',
            line: lineOf(text, match.start),
          ),
        );
      }
      if (file.startsWith(readerPrefix)) {
        for (final match in _readerBanned.allMatches(text)) {
          findings.add(
            Finding(
              name,
              file,
              'Package ${match.group(1)} is not allowed in the reader app; it never talks to AI services',
              line: lineOf(text, match.start),
            ),
          );
        }
      }
    }
    return findings;
  }
}
