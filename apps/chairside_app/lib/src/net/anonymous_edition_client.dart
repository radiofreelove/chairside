import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';

/// Enforces Chairside's strictly two anonymous, cookieless GET URL patterns.
final class AnonymousEditionHttpClient {
  /// Creates an isolated cookieless network client backed by [verifier].
  AnonymousEditionHttpClient({
    required this.verifier,
    Future<Uint8List> Function(Uri uri, int maxBytes)? fetchBytes,
    this.timeout = defaultTimeout,
  }) : _fetchBytes =
           fetchBytes ??
           ((uri, maxBytes) => _defaultFetch(uri, maxBytes, timeout: timeout));

  /// Canonical signed edition manifest URL.
  static const String editionEndpoint =
      'https://readchairside.com/edition/v1/latest.json';

  /// Overall timeout covering connect, response headers, and body streaming.
  static const Duration defaultTimeout = Duration(seconds: 25);

  /// Maximum bytes permitted when downloading `latest.json` (`1 MiB`).
  static const int maxEditionBytes = 1024 * 1024;

  /// Maximum bytes permitted when downloading a reset `.m4a` (`1.6 MiB`).
  static const int maxAudioBytes = 1677721;

  static final RegExp _audioPattern = RegExp(
    r'^https://readchairside\.com/audio/v1/[a-z0-9-]+\.[0-9a-f]{12}\.m4a$',
  );

  /// Pure-Dart Ed25519 and SHA-256 verifier.
  final EditionVerifier verifier;

  /// Request timeout applied to both edition and audio fetches.
  final Duration timeout;
  final Future<Uint8List> Function(Uri uri, int maxBytes) _fetchBytes;

  /// Checks whether [uri] matches strictly one of the two allowed GET patterns.
  static bool isAllowedEndpoint(Uri uri) {
    if (uri.hasQuery || uri.hasFragment || uri.userInfo.isNotEmpty) {
      return false;
    }
    final text = uri.toString();
    return text == editionEndpoint || _audioPattern.hasMatch(text);
  }

  /// Fetches, Ed25519-verifies, and decodes the latest signed edition.
  Future<EditionPayload> fetchLatestEdition({
    DateTime? lastAcceptedPublishedAt,
  }) async {
    final (payload, _) = await fetchLatestEditionWithRaw(
      lastAcceptedPublishedAt: lastAcceptedPublishedAt,
    );
    return payload;
  }

  /// Fetches, Ed25519-verifies, and returns both the decoded payload and raw
  /// signed envelope bytes so the app can cache and re-verify offline.
  Future<(EditionPayload, Uint8List)> fetchLatestEditionWithRaw({
    DateTime? lastAcceptedPublishedAt,
  }) async {
    final uri = Uri.parse(editionEndpoint);
    final raw = await _fetchBytes(uri, maxEditionBytes).timeout(timeout);
    final payload = await verifier.verifyAndDecode(
      rawEnvelopeBytes: raw,
      lastAcceptedPublishedAt: lastAcceptedPublishedAt,
    );
    return (payload, raw);
  }

  /// Fetches a user-requested reset `.m4a` and checks SHA-256 before returning bytes.
  Future<Uint8List> fetchVerifiedAudio({
    required String url,
    required String expectedSha256,
  }) async {
    final uri = Uri.parse(url);
    if (!isAllowedEndpoint(uri) || url == editionEndpoint) {
      throw const EditionVerificationException(
        'Blocked unallowlisted audio URL.',
      );
    }
    final bytes = await _fetchBytes(uri, maxAudioBytes).timeout(timeout);
    final ok = await verifier.verifyAudioBytes(bytes, expectedSha256);
    if (!ok) {
      throw const EditionVerificationException(
        'Audio SHA-256 digest mismatch.',
      );
    }
    return bytes;
  }

  static Future<Uint8List> _defaultFetch(
    Uri uri,
    int maxBytes, {
    Duration timeout = defaultTimeout,
  }) async {
    if (!isAllowedEndpoint(uri)) {
      throw EditionVerificationException('Blocked unallowlisted URL: $uri');
    }
    final client = HttpClient()
      ..connectionTimeout = timeout
      ..autoUncompress = true;
    try {
      return await (() async {
        final request = await client.getUrl(uri);
        request.followRedirects = false;
        request.cookies.clear();
        request.headers.removeAll(HttpHeaders.userAgentHeader);
        final response = await request.close();
        if (response.statusCode != HttpStatus.ok) {
          throw EditionVerificationException(
            'Unexpected HTTP ${response.statusCode}.',
          );
        }
        final builder = BytesBuilder(copy: false);
        await for (final chunk in response) {
          builder.add(chunk);
          if (builder.length > maxBytes) {
            throw EditionVerificationException(
              'Response exceeded $maxBytes bytes.',
            );
          }
        }
        return builder.takeBytes();
      })().timeout(timeout);
    } finally {
      client.close(force: true);
    }
  }
}
