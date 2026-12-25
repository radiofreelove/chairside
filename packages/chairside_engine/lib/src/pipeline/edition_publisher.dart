import 'dart:convert';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';
import 'package:collection/collection.dart';
import 'package:http/http.dart' as http;

import '../deploy/cf_direct.dart';
import '../deploy/static_files.dart';
import '../http/api_client.dart';
import '../logging/public_exception.dart';
import '../storage/story_store.dart';

/// Released apps do not trust the signing key.
final class UntrustedKeyException implements PublicException {
  /// Creates an exception.
  const UntrustedKeyException();

  @override
  String toString() =>
      'The signing key does not belong to a public key in '
      'config/edition_keys.json, so no app would accept the edition.';
}

/// Readers did not get the signed file in time.
final class ReadBackException implements PublicException {
  /// Creates an exception.
  const ReadBackException();

  @override
  String toString() =>
      'The edition was uploaded, but ${AppLinks.editionUrl} did not give it '
      'back in time.';
}

/// When the edition that follows [latest] is published.
///
/// Apps take only a newer file, and the format counts whole seconds. So the
/// time is always at least one second later, even if the clock went back.
DateTime publishTimeAfter(Edition? latest, DateTime now) {
  final time = parseUtcTimestamp(formatUtcTimestamp(now))!;
  if (latest == null || time.isAfter(latest.publishedAt)) return time;
  return latest.publishedAt.add(const Duration(seconds: 1));
}

/// Signs an edition, puts it online, and checks what readers then get.
final class EditionPublisher {
  /// Creates a publisher that signs with [signer].
  ///
  /// The public half of the key decides which key id goes into the file, so a
  /// planned change of keys needs no other change. Throws an
  /// [UntrustedKeyException] when the key is not one of [trustedKeys].
  EditionPublisher({
    required Ed25519Signer signer,
    required Map<String, Uint8List> trustedKeys,
    required this._headers,
    required this._upload,
    required http.Client client,
    required this._stories,
    required this._now,
    required this._wait,
  }) : _signer = signer,
       _keyId = trustedIdOf(signer, trustedKeys),
       _trustedKeys = trustedKeys,
       _live = ApiClient(client, timeout: const Duration(seconds: 20));

  final Ed25519Signer _signer;
  final String _keyId;
  final Map<String, Uint8List> _trustedKeys;
  final String _headers;
  final DirectUpload _upload;
  final ApiClient _live;
  final StoryStore _stories;
  final DateTime Function() _now;
  final Wait _wait;

  static const _looksAfterUpload = 10;
  static const _looksBeforeWork = 3;
  static const _pause = Duration(seconds: 5);
  static const _sameBytes = ListEquality<int>();

  /// The id under which [trustedKeys] lists the public half of [signer].
  static String trustedIdOf(
    Ed25519Signer signer,
    Map<String, Uint8List> trustedKeys,
  ) {
    for (final MapEntry(key: id, value: key) in trustedKeys.entries) {
      if (_sameBytes.equals(key, signer.publicKey)) return id;
    }
    throw const UntrustedKeyException();
  }

  /// Publishes [edition] and waits until readers get it.
  ///
  /// The edition is on record before it is uploaded. From then on a retraction
  /// or a correction finds its stories, even if this run ends early or nobody
  /// sees the file arrive.
  Future<void> publish(Edition edition) async {
    final envelope = await signEditionPayload(
      payload: utf8.encode(jsonEncode(edition.toJson())),
      keyId: _keyId,
      signer: _signer,
    );
    final file = _fileOf(envelope);
    await verifyAndParseEdition(file, _trustedKeys, now: _now());

    await _stories.recordEdition(envelope);
    await _upload.deploy(
      StaticWorker.edition,
      StaticFiles(files: {_address.path: file}, headers: _headers),
    );
    if (!await _comesBack(file, looks: _looksAfterUpload)) {
      throw const ReadBackException();
    }
  }

  /// Whether readers get the newest edition on record.
  ///
  /// They do not when its upload failed. Without an answer it counts as
  /// missing, because sending it once more does no harm. Pass [latest] when
  /// the newest edition was already loaded from the store.
  Future<bool> hasArrived({SignedEdition? latest}) async {
    final current = latest ?? await _stories.latest();
    return current == null ||
        await _comesBack(_fileOf(current.envelope), looks: _looksBeforeWork);
  }

  /// Publishes the newest edition again when one of its stories was retracted
  /// or corrected since, when another key signs now, or when readers never got
  /// it, and returns whether it did.
  ///
  /// The edition keeps its date. It also carries every retracted id, so an app
  /// learns of a retraction in a story that it saved long ago. Pass [latest]
  /// when the newest edition was already loaded from the store, [revised] when
  /// [StoryStore.revise] already ran for it, and [arrived] when [hasArrived]
  /// already checked whether readers got it.
  Future<bool> refresh({
    SignedEdition? latest,
    Edition? revised,
    bool? arrived,
  }) async {
    final current = latest ?? await _stories.latest();
    if (current == null) return false;
    final (:envelope, :edition) = current;
    final currentRevised = revised ?? await _stories.revise(edition);
    if (currentRevised == edition &&
        envelope.keyId == _keyId &&
        (arrived ?? await hasArrived(latest: current))) {
      return false;
    }
    await publish(
      Edition(
        editionDate: currentRevised.editionDate,
        publishedAt: publishTimeAfter(edition, _now()),
        stories: currentRevised.stories,
        retractedIds: currentRevised.retractedIds,
      ),
    );
    return true;
  }

  static final _address = Uri.parse(AppLinks.editionUrl);

  static Uint8List _fileOf(SignedEditionEnvelope envelope) =>
      utf8.encode(jsonEncode(envelope.toJson()));

  /// Whether readers get exactly the bytes in [file] after a few [looks].
  Future<bool> _comesBack(Uint8List file, {required int looks}) async {
    for (var look = 1; ; look++) {
      if (await _isLive(file)) return true;
      if (look == looks) return false;
      await _wait(_pause);
    }
  }

  Future<bool> _isLive(Uint8List file) async {
    try {
      final response = await _live.send(
        () => http.Request('GET', _address)
          ..headers['Cache-Control'] = 'no-cache',
      );
      return response.statusCode == 200 &&
          _sameBytes.equals(response.bytes, file);
    } on ApiUnreachableException {
      return false;
    }
  }
}
