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

  static const _looks = 10;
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

  /// Publishes [edition] and remembers it once readers get it.
  Future<void> publish(Edition edition) async {
    final envelope = await signEditionPayload(
      payload: utf8.encode(jsonEncode(edition.toJson())),
      keyId: _keyId,
      signer: _signer,
    );
    final file = utf8.encode(jsonEncode(envelope.toJson()));
    await verifyAndParseEdition(file, _trustedKeys, now: _now());

    final url = Uri.parse(AppLinks.editionUrl);
    await _upload.deploy(
      StaticWorker.edition,
      StaticFiles(files: {url.path: file}, headers: _headers),
    );
    await _readBack(url, file);
    await _stories.recordEdition(envelope);
  }

  /// Publishes the newest edition again when one of its stories was retracted
  /// or corrected since, or when another key signs now, and returns whether it
  /// did.
  ///
  /// The edition keeps its date. It also carries every retracted id, so an app
  /// learns of a retraction in a story that it saved long ago.
  Future<bool> refresh() async {
    final latest = await _stories.latestEdition();
    if (latest == null) return false;
    final revised = await _stories.revise(latest);
    if (revised == latest && await _stories.latestKeyId() == _keyId) {
      return false;
    }
    await publish(
      Edition(
        editionDate: revised.editionDate,
        publishedAt: publishTimeAfter(latest, _now()),
        stories: revised.stories,
        retractedIds: revised.retractedIds,
      ),
    );
    return true;
  }

  /// Waits until [url] gives back exactly the bytes in [file].
  Future<void> _readBack(Uri url, Uint8List file) async {
    for (var look = 1; ; look++) {
      if (await _isLive(url, file)) return;
      if (look == _looks) throw const ReadBackException();
      await _wait(_pause);
    }
  }

  Future<bool> _isLive(Uri url, Uint8List file) async {
    try {
      final response = await _live.send(
        () => http.Request('GET', url)..headers['Cache-Control'] = 'no-cache',
      );
      return response.statusCode == 200 &&
          _sameBytes.equals(response.bytes, file);
    } on ApiUnreachableException {
      return false;
    }
  }
}
