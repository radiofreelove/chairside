import 'dart:convert';

import 'package:chairside_core/chairside_core.dart';
import 'package:meta/meta.dart';

/// The result of the review that comes before automatic publishing.
@immutable
final class CalibrationRecord {
  /// Creates a record.
  const CalibrationRecord({
    required this.finishedOn,
    required this.stories,
    required this.storiesWithErrors,
  });

  factory CalibrationRecord._fromJson(JsonObject json) {
    final stories = json.count('stories');
    final storiesWithErrors = json.count('stories_with_errors');
    if (stories < minStories) {
      json.fail('stories', 'fewer than $minStories');
    }
    if (storiesWithErrors > stories) {
      json.fail('stories_with_errors', 'more than the stories in the review');
    }
    return CalibrationRecord(
      finishedOn: json.date('finished_on'),
      stories: stories,
      storiesWithErrors: storiesWithErrors,
    );
  }

  /// The fewest stories that a review has to cover.
  static const minStories = 30;

  /// When a person signed the review.
  final CalendarDate finishedOn;

  /// How many stories a person compared with their sources.
  final int stories;

  /// How many of them had a factual error.
  final int storiesWithErrors;
}

/// What changes on the website as Chairside launches.
///
/// `launch.json` holds these values, so each release step is a change of one
/// line. The website never links to an app or a repository that is not there.
@immutable
final class LaunchSettings {
  /// Creates the settings. The default is the time before anything is public.
  const LaunchSettings({
    this.appStoreId,
    this.preOrder = false,
    this.sourceRepoUrl,
    this.calibration,
  });

  /// Reads the text of `launch.json`.
  ///
  /// Throws an [EditionFormatException] when a value is missing or malformed.
  factory LaunchSettings.parse(String text) {
    final Object? value;
    try {
      value = jsonDecode(text);
    } on FormatException {
      throw const EditionFormatException('', 'not JSON');
    }
    final json = JsonObject.of(value);
    for (final key in const [
      'app_store_id',
      'pre_order',
      'source_repo_url',
      'calibration',
    ]) {
      if (!json.raw.containsKey(key)) json.fail(key, 'missing');
    }
    final appStoreId = json.optionalText('app_store_id');
    if (appStoreId != null && !_appStoreId.hasMatch(appStoreId)) {
      json.fail('app_store_id', 'not a number of 9 to 12 digits');
    }
    final preOrder = json.flag('pre_order');
    if (preOrder && appStoreId == null) {
      json.fail('pre_order', 'needs app_store_id');
    }
    final sourceRepoUrl = json.optionalText('source_repo_url');
    if (sourceRepoUrl != null && !_repository.hasMatch(sourceRepoUrl)) {
      json.fail('source_repo_url', 'not the address of a GitHub repository');
    }
    return LaunchSettings(
      appStoreId: appStoreId,
      preOrder: preOrder,
      sourceRepoUrl: sourceRepoUrl,
      calibration: json.raw['calibration'] == null
          ? null
          : CalibrationRecord._fromJson(json.object('calibration')),
    );
  }

  static final _appStoreId = RegExp(r'^[1-9][0-9]{8,11}$');
  static final _repository = RegExp(
    r'^https://github\.com/[A-Za-z0-9-]+/[A-Za-z0-9._-]+$',
  );

  /// The app's number in the App Store, or null before it has a page there.
  final String? appStoreId;

  /// Whether the app can be ordered ahead but not yet downloaded.
  final bool preOrder;

  /// The address of the public repository, or null before it is public.
  final String? sourceRepoUrl;

  /// The result of the 30-story review, or null until a person signed it.
  final CalibrationRecord? calibration;

  /// The app's page in the App Store, or null.
  String? get appStoreUrl =>
      appStoreId == null ? null : 'https://apps.apple.com/us/app/id$appStoreId';

  /// The words on every link to the App Store.
  String get appStoreLabel => preOrder
      ? 'Pre-order Chairside on the App Store'
      : 'Get Chairside on the App Store';
}
