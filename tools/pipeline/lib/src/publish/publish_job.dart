/// The publish job: claim the queued edition, check, sign, then confirm it
/// is live before the desk calls it published.
///
/// The workflow (.github/workflows/publish.yml) runs it in three steps, with
/// the deploy to Cloudflare in between:
///
/// 1. [PublishJob.prepare] claims the newest queued edition, runs every
///    rule again, builds and signs the edition and returns the file to
///    deploy and a [PublishState] for the next step.
/// 2. The workflow deploys the file with Wrangler.
/// 3. [PublishJob.confirm] reads the file back from the public address,
///    checks it is byte for byte what was signed and verifies it with the
///    app's own code, and only then marks the edition published. If the
///    deploy failed, [PublishJob.fail] marks it failed instead.
///
/// Whatever goes wrong, the editor sees the reason in the Editor, and what
/// readers had before stays live.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';
import 'package:http/http.dart' as http;

import '../desk/desk.dart';
import '../integrity/recheck.dart';
import '../sources/source_config.dart';
import 'edition_build.dart';
import 'publish_desk.dart';
import 'signing.dart';

/// The public address of the edition.
final Uri liveEditionUrl = Uri.parse(
  'https://readchairside.com/edition/v1/latest.json',
);

/// What the prepare step hands to the confirm or fail step.
final class PublishState {
  const PublishState({
    required this.runId,
    required this.date,
    required this.storyIds,
    required this.retractedIds,
    required this.keyId,
    required this.payloadSha256,
    required this.publishedAt,
  });

  /// Throws [FormatException] when [json] is not a state this code wrote.
  factory PublishState.fromJson(Object? json) {
    if (json case {
      'run_id': final int runId,
      'edition_date': final String date,
      'story_ids': final List<Object?> storyIds,
      'retracted_ids': final List<Object?> retractedIds,
      'key_id': final String keyId,
      'payload_sha256': final String sha,
      'published_at': final String publishedAt,
    }) {
      final day = CalendarDate.tryParse(date);
      final at = DateTime.tryParse(publishedAt);
      if (day != null && at != null) {
        return PublishState(
          runId: runId,
          date: day,
          storyIds: [for (final id in storyIds) id! as String],
          retractedIds: [for (final id in retractedIds) id! as String],
          keyId: keyId,
          payloadSha256: sha,
          publishedAt: at.toUtc(),
        );
      }
    }
    throw const FormatException('The publish state file is not valid');
  }

  final int runId;
  final CalendarDate date;
  final List<String> storyIds;
  final List<String> retractedIds;
  final String keyId;
  final String payloadSha256;
  final DateTime publishedAt;

  Map<String, Object?> toJson() => {
    'run_id': runId,
    'edition_date': date.toString(),
    'story_ids': storyIds,
    'retracted_ids': retractedIds,
    'key_id': keyId,
    'payload_sha256': payloadSha256,
    'published_at': formatUtcTimestamp(publishedAt),
  };

  PublishedEdition toPublished() => PublishedEdition(
    date: date,
    storyIds: storyIds,
    retractedIds: retractedIds,
    keyId: keyId,
    payloadSha256: payloadSha256,
    publishedAt: publishedAt,
  );
}

/// A signed edition ready to deploy.
final class PreparedEdition {
  const PreparedEdition(this.envelope, this.state);

  final SignedEditionEnvelope envelope;
  final PublishState state;

  /// The exact bytes to deploy at `/edition/v1/latest.json`.
  Uint8List get fileBytes => utf8.encode(envelope.toPrettyJson());
}

/// The publish job could not publish. [message] is what the editor sees.
final class PublishFailure implements Exception {
  const PublishFailure(this.message);

  final String message;

  @override
  String toString() => 'PublishFailure: $message';
}

/// Reads the live edition file. Returns the HTTP status and body.
typedef LiveFetch = Future<({int status, Uint8List body})> Function(Uri url);

/// A [LiveFetch] over HTTP that asks caches for a fresh copy.
LiveFetch httpLiveFetch(http.Client client) => (url) async {
  final response = await client
      .get(url, headers: const {'cache-control': 'no-cache'})
      .timeout(const Duration(seconds: 30));
  return (status: response.statusCode, body: response.bodyBytes);
};

/// The hex SHA-256 of [bytes].
String sha256OfBytes(List<int> bytes) =>
    [for (final byte in sha256(bytes)) byte.toRadixString(16).padLeft(2, '0')]
        .join();

final class PublishJob {
  PublishJob({
    required this.desk,
    required this.sources,
    this.keys = trustedEditionKeys,
    DateTime Function()? now,
    Future<void> Function(Duration)? sleep,
    this.rechecker,
    this.githubRunId,
    void Function(String)? log,
  }) : _now = now ?? DateTime.now,
       _sleep = sleep ?? Future<void>.delayed,
       _log = log ?? ((_) {});

  final PublishDesk desk;
  final SourceList sources;

  /// The keys the app trusts. The job signs only with one of them.
  final Map<String, String> keys;

  /// Looks at each story's source again (Crossref and ClinicalTrials.gov)
  /// just before signing. Null skips the look, for tests only.
  final SourceRechecker? rechecker;
  final String? githubRunId;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _sleep;
  final void Function(String) _log;

  /// Claims and prepares the newest queued edition.
  ///
  /// Returns null when nothing is queued. Throws [PublishFailure] after
  /// marking the edition failed when it cannot be published.
  Future<PreparedEdition?> prepare(EditionSigner signer) async {
    final queued = await desk.queuedEditions();
    for (final stale in queued.where((q) => q.claimed)) {
      // Publish runs never overlap (one concurrency group), so a claim
      // still held when a run starts belongs to a run that stopped.
      await desk.markFailed(
        stale.date,
        'The publish run that claimed this edition stopped before it '
        'confirmed it was live. Readers may already have it. Queue it '
        'again to publish it.',
      );
      _log('Released the edition for ${stale.date}, left by a stopped run.');
    }
    final waiting = [
      for (final q in queued)
        if (!q.claimed) q,
    ];
    if (waiting.isEmpty) {
      _log('No edition is queued.');
      return null;
    }
    final edition = waiting.last;
    for (final older in waiting.take(waiting.length - 1)) {
      await desk.markFailed(
        older.date,
        'Not published: the edition for ${edition.date} was queued as well, '
        'and the app keeps only the newest edition. These stories are '
        'still approved.',
      );
      _log('Skipped the edition for ${older.date}: a newer one is queued.');
    }

    final runId = await desk.startRun(githubRunId: githubRunId);
    try {
      await desk.startPublishing(edition.date);
    } on Object catch (error) {
      await desk.finishRun(
        runId,
        status: RunStatus.failed,
        counts: {'edition_date': edition.date.toString()},
        stopReason: 'Could not claim the edition: $error',
      );
      rethrow;
    }
    _log(
      'Publishing the edition for ${edition.date}: '
      '${edition.storyIds.length} stories.',
    );

    try {
      final publishedAt = _now().toUtc();
      final stories = await desk.stories(edition.storyIds);
      final others = await desk.otherApprovedStories(edition.storyIds.toSet());
      final retracted = await desk.retractedSince(
        publishedAt.subtract(retractionNotice),
      );
      final build = buildEdition(
        queued: edition,
        stories: stories,
        otherApproved: others,
        retractedIds: retracted,
        sources: sources,
        publishedAt: publishedAt,
      );
      if (!build.ok) {
        final count = build.problems.length;
        throw PublishFailure(
          'The edition was not published: '
          '${count == 1 ? 'one check failed' : '$count checks failed'}.\n'
          '${build.problems.join('\n')}',
        );
      }
      final rechecked = await recheckSources(stories, rechecker, _log);
      if (rechecked.isNotEmpty) {
        throw PublishFailure(
          'The edition was not published: a source changed since it was '
          'drafted.\n${rechecked.join('\n')}',
        );
      }
      final built = build.edition!;
      final SignedEditionEnvelope envelope;
      try {
        envelope = await signEdition(built, signer, keys: keys);
      } on SigningException catch (error) {
        throw PublishFailure(
          'The edition passed every check but was not signed: '
          '${error.message}',
        );
      }
      _log('Signed with key ${envelope.keyId}.');
      return PreparedEdition(
        envelope,
        PublishState(
          runId: runId,
          date: built.editionDate,
          storyIds: [for (final story in built.stories) story.id],
          retractedIds: built.retractedIds,
          keyId: envelope.keyId,
          payloadSha256: sha256OfBytes(envelope.payload),
          publishedAt: built.publishedAt,
        ),
      );
    } on Object catch (error) {
      final message = error is PublishFailure
          ? error.message
          : 'The publish job stopped with an error: $error';
      await _markFailed(edition.date, runId, message);
      if (error is PublishFailure) rethrow;
      throw PublishFailure(message);
    }
  }

  /// Reads the deployed file back and, if it is exactly [fileBytes] and
  /// verifies, marks the edition published.
  ///
  /// Throws [PublishFailure] after marking the edition failed otherwise.
  Future<void> confirm(
    PublishState state,
    List<int> fileBytes, {
    required LiveFetch fetch,
    Uri? url,
    int attempts = 10,
    Duration wait = const Duration(seconds: 15),
  }) async {
    final address = url ?? liveEditionUrl;
    try {
      final local = SignedEditionEnvelope.fromJsonText(utf8.decode(fileBytes));
      if (sha256OfBytes(local.payload) != state.payloadSha256) {
        throw const PublishFailure(
          'The file to confirm is not the one that was signed.',
        );
      }
      Uint8List? live;
      var lastStatus = 0;
      for (var attempt = 1; attempt <= attempts; attempt++) {
        final probe = address.replace(
          queryParameters: {
            ...address.queryParameters,
            'check': state.payloadSha256.substring(0, 16),
          },
        );
        try {
          final response = await fetch(probe);
          lastStatus = response.status;
          if (response.status == 200 && _same(response.body, fileBytes)) {
            live = response.body;
            break;
          }
        } on Object catch (error) {
          _log('Read-back attempt $attempt failed: $error');
        }
        if (attempt < attempts) {
          _log(
            'The live file is not the new edition yet '
            '(attempt $attempt of $attempts).',
          );
          await _sleep(wait);
        }
      }
      if (live == null) {
        throw PublishFailure(
          'The edition was deployed, but $address did not serve it after '
          '$attempts tries (last status $lastStatus). Readers may get it '
          'later; queue it again to confirm it.',
        );
      }
      final Edition edition;
      try {
        edition = readSignedEdition(utf8.decode(live), keys: keys);
      } on EditionFormatException catch (error) {
        throw PublishFailure(
          'The live edition does not pass the app\'s check: $error',
        );
      }
      final matches =
          edition.editionDate == state.date &&
          _listEquals([
            for (final s in edition.stories) s.id,
          ], state.storyIds) &&
          _listEquals(edition.retractedIds, state.retractedIds) &&
          edition.publishedAt == state.publishedAt;
      if (!matches) {
        throw const PublishFailure(
          'The live edition does not match the one that was prepared.',
        );
      }
      await desk.markPublished(state.toPublished());
      await desk.finishRun(
        state.runId,
        status: RunStatus.succeeded,
        counts: {
          'edition_date': state.date.toString(),
          'stories': state.storyIds.length,
          'retracted': state.retractedIds.length,
          'key_id': state.keyId,
        },
      );
      _log(
        'The edition for ${state.date} is live and verified: '
        '${state.storyIds.length} stories.',
      );
    } on Object catch (error) {
      final message = error is PublishFailure
          ? error.message
          : 'Confirming the edition stopped with an error: $error';
      await _markFailed(state.date, state.runId, message);
      if (error is PublishFailure) rethrow;
      throw PublishFailure(message);
    }
  }

  /// Marks the prepared edition failed, for a deploy that did not finish.
  Future<void> fail(PublishState state, String reason) =>
      _markFailed(state.date, state.runId, reason);

  Future<void> _markFailed(CalendarDate date, int runId, String reason) async {
    try {
      await desk.markFailed(date, reason);
    } on Object catch (error) {
      _log('Could not record the failure in the desk: $error');
    }
    try {
      await desk.finishRun(
        runId,
        status: RunStatus.failed,
        counts: {'edition_date': date.toString()},
        stopReason: reason,
      );
    } on Object catch (error) {
      _log('Could not finish the run record: $error');
    }
  }
}

bool _same(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

bool _listEquals(List<String> a, List<String> b) =>
    a.length == b.length &&
    [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((x) => x);

/// Looks at each story's source again just before signing, and returns
/// every reason to stop.
///
/// A retraction, withdrawal, expression of concern, or a trial that
/// stopped or disappeared stops the edition. A service that cannot be
/// reached stops it only if intake could not check that service either, so
/// nothing reaches readers unchecked, while a short outage does not block a
/// story that was checked when it was drafted (the weekly sweep looks
/// again).
Future<List<String>> recheckSources(
  List<StoryForPublish> stories,
  SourceRechecker? rechecker,
  void Function(String) log,
) async {
  if (rechecker == null) return const [];
  final problems = <String>[];
  for (final story in stories) {
    final candidate = story.candidate;
    final label = storyLabel(story.id, story.headline);
    final result = await rechecker.check(
      doi: candidate.doi,
      nct: candidate.nct,
    );
    for (final reason in result.reasons) {
      problems.add('$label: $reason');
    }
    for (final service in result.unavailable) {
      final checkedAtIntake = service.startsWith('Crossref')
          ? story.integrity['crossref'] is Map
          : story.integrity['registry'] is Map;
      if (checkedAtIntake) {
        log(
          forPublicLog(
            '$label: could not check again ($service); it passed at intake.',
          ),
        );
      } else {
        problems.add(
          '$label: $service could not be reached, and this source was never '
          'checked there. Queue the edition again later.',
        );
      }
    }
  }
  return problems;
}
