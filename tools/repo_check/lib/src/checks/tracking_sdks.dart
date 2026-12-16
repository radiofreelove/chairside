import 'package:path/path.dart' as p;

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

  /// Banned native iOS SDK tokens in Podfile, SwiftPM and Xcode project files.
  static final _nativeBanned = RegExp(
    r'\b(?:Firebase[A-Za-z0-9_]*|GoogleAnalytics|Google-Mobile-Ads-SDK|'
    r'GoogleMobileAds|Sentry|Amplitude[A-Za-z0-9_-]*|'
    r'Mixpanel[A-Za-z0-9_-]*|AppsFlyer[A-Za-z0-9_-]*|'
    r'Adjust[A-Za-z0-9_-]*|FBSDKCoreKit|OneSignal[A-Za-z0-9_-]*|'
    r'PostHog[A-Za-z0-9_-]*|Datadog[A-Za-z0-9_-]*|NewRelic[A-Za-z0-9_-]*|'
    r'Bugsnag[A-Za-z0-9_-]*|Instabug[A-Za-z0-9_-]*|BranchSDK|Smartlook|'
    r'GoogleGenerativeAI|OpenAI)\b',
  );

  static const _nativeManifests = {
    'Podfile',
    'Podfile.lock',
    'Package.swift',
    'Package.resolved',
    'project.pbxproj',
  };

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
      if (file.startsWith(readerPrefix) &&
          _nativeManifests.contains(p.posix.basename(file))) {
        final text = repo.text(file);
        if (text == null) continue;
        for (final match in _nativeBanned.allMatches(text)) {
          findings.add(
            Finding(
              name,
              file,
              'Native SDK ${match.group(0)} is not allowed in the reader app',
              line: lineOf(text, match.start),
            ),
          );
        }
        continue;
      }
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
