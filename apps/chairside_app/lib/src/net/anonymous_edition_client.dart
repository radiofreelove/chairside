import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';

/// Result returned by conditional `latest.json` fetches supporting HTTP `304`.
final class ConditionalEditionFetchResult {
  /// Creates a `304 Not Modified` response result.
  const ConditionalEditionFetchResult.notModified({this.etag})
    : isNotModified = true,
      payload = null,
      rawBytes = null;

  /// Creates an HTTP `200` verified response result.
  const ConditionalEditionFetchResult.fresh({
    required EditionPayload this.payload,
    required Uint8List this.rawBytes,
    this.etag,
  }) : isNotModified = false;

  /// Whether the edge responded `304 Not Modified` with zero body download.
  final bool isNotModified;

  /// Ed25519-verified edition payload when [isNotModified] is `false`.
  final EditionPayload? payload;

  /// Raw signed envelope bytes when [isNotModified] is `false`.
  final Uint8List? rawBytes;

  /// Response `ETag` header value when supplied by the edge.
  final String? etag;
}

/// Raw HTTP response returned by [AnonymousEditionHttpClient]'s conditional hook.
final class RawConditionalResponse {
  /// Creates a raw response envelope.
  const RawConditionalResponse({
    required this.statusCode,
    this.bytes,
    this.etag,
  });

  /// HTTP status code (`200` or `304`).
  final int statusCode;

  /// Response body bytes for HTTP `200`.
  final Uint8List? bytes;

  /// Response `ETag` header value when present.
  final String? etag;
}

/// Enforces Chairside's strictly two anonymous, cookieless GET URL patterns.
final class AnonymousEditionHttpClient {
  /// Creates an isolated cookieless network client backed by [verifier].
  AnonymousEditionHttpClient({
    required this.verifier,
    Future<Uint8List> Function(Uri uri, int maxBytes)? fetchBytes,
    Future<RawConditionalResponse> Function(
      Uri uri,
      int maxBytes, {
      String? ifNoneMatch,
    })?
    fetchConditional,
    this.timeout = defaultTimeout,
  }) : _customFetchBytes = fetchBytes,
       _customFetchConditional = fetchConditional;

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
  final Future<Uint8List> Function(Uri uri, int maxBytes)? _customFetchBytes;
  final Future<RawConditionalResponse> Function(
    Uri uri,
    int maxBytes, {
    String? ifNoneMatch,
  })?
  _customFetchConditional;
  HttpClient? _httpClient;

  /// Checks whether [uri] matches strictly one of the two allowed GET patterns.
  static bool isAllowedEndpoint(Uri uri) {
    if (uri.hasQuery || uri.hasFragment || uri.userInfo.isNotEmpty) {
      return false;
    }
    final text = uri.toString();
    return text == editionEndpoint || _audioPattern.hasMatch(text);
  }

  HttpClient _ensureClient() {
    final existing = _httpClient;
    if (existing != null) {
      return existing;
    }
    final created = HttpClient()
      ..connectionTimeout = timeout
      ..autoUncompress = true;
    _httpClient = created;
    return created;
  }

  /// Releases the persistent cookieless socket pool.
  void close({bool force = false}) {
    final client = _httpClient;
    _httpClient = null;
    client?.close(force: force);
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
    final result = await fetchLatestEditionIfModified(
      lastAcceptedPublishedAt: lastAcceptedPublishedAt,
    );
    if (result.isNotModified ||
        result.payload == null ||
        result.rawBytes == null) {
      throw const EditionVerificationException(
        'Unexpected HTTP 304 without conditional ETag.',
      );
    }
    return (result.payload!, result.rawBytes!);
  }

  /// Conditionally fetches `latest.json` using `If-None-Match` when [ifNoneMatch] is supplied.
  ///
  /// Returns [ConditionalEditionFetchResult.notModified] on HTTP `304` with zero
  /// body download or Ed25519 re-decode, and verifies HTTP `200` responses fully.
  Future<ConditionalEditionFetchResult> fetchLatestEditionIfModified({
    String? ifNoneMatch,
    DateTime? lastAcceptedPublishedAt,
  }) async {
    final uri = Uri.parse(editionEndpoint);
    final trimmedEtag = ifNoneMatch?.trim();
    final sentEtag = (trimmedEtag != null && trimmedEtag.isNotEmpty)
        ? trimmedEtag
        : null;

    final RawConditionalResponse rawResp;
    if (_customFetchConditional != null) {
      rawResp = await _customFetchConditional(
        uri,
        maxEditionBytes,
        ifNoneMatch: sentEtag,
      ).timeout(timeout);
    } else if (_customFetchBytes != null) {
      final bytes = await _customFetchBytes(
        uri,
        maxEditionBytes,
      ).timeout(timeout);
      rawResp = RawConditionalResponse(statusCode: HttpStatus.ok, bytes: bytes);
    } else {
      rawResp = await _defaultFetchRaw(
        uri,
        maxEditionBytes,
        ifNoneMatch: sentEtag,
      ).timeout(timeout);
    }

    if (rawResp.statusCode == HttpStatus.notModified && sentEtag != null) {
      return ConditionalEditionFetchResult.notModified(
        etag: rawResp.etag ?? sentEtag,
      );
    }
    if (rawResp.statusCode != HttpStatus.ok || rawResp.bytes == null) {
      throw EditionVerificationException(
        'Unexpected HTTP ${rawResp.statusCode}.',
      );
    }
    final payload = await verifier.verifyAndDecode(
      rawEnvelopeBytes: rawResp.bytes!,
      lastAcceptedPublishedAt: lastAcceptedPublishedAt,
    );
    return ConditionalEditionFetchResult.fresh(
      payload: payload,
      rawBytes: rawResp.bytes!,
      etag: rawResp.etag,
    );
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
    final Uint8List bytes;
    if (_customFetchBytes != null) {
      bytes = await _customFetchBytes(uri, maxAudioBytes).timeout(timeout);
    } else {
      final resp = await _defaultFetchRaw(uri, maxAudioBytes).timeout(timeout);
      if (resp.statusCode != HttpStatus.ok || resp.bytes == null) {
        throw EditionVerificationException(
          'Unexpected HTTP ${resp.statusCode}.',
        );
      }
      bytes = resp.bytes!;
    }
    final ok = await verifier.verifyAudioBytes(bytes, expectedSha256);
    if (!ok) {
      throw const EditionVerificationException(
        'Audio SHA-256 digest mismatch.',
      );
    }
    return bytes;
  }

  Future<RawConditionalResponse> _defaultFetchRaw(
    Uri uri,
    int maxBytes, {
    String? ifNoneMatch,
  }) async {
    if (!isAllowedEndpoint(uri)) {
      throw EditionVerificationException('Blocked unallowlisted URL: $uri');
    }
    final client = _ensureClient();
    final request = await client.getUrl(uri);
    request.followRedirects = false;
    request.cookies.clear();
    request.headers.removeAll(HttpHeaders.userAgentHeader);
    if (ifNoneMatch != null && ifNoneMatch.isNotEmpty) {
      request.headers.set(HttpHeaders.ifNoneMatchHeader, ifNoneMatch);
    }
    final response = await request.close();
    final etag = response.headers.value(HttpHeaders.etagHeader);
    if (response.statusCode == HttpStatus.notModified && ifNoneMatch != null) {
      await response.drain<void>();
      return RawConditionalResponse(
        statusCode: HttpStatus.notModified,
        etag: etag,
      );
    }
    if (response.statusCode != HttpStatus.ok) {
      await response.drain<void>();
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
    return RawConditionalResponse(
      statusCode: HttpStatus.ok,
      bytes: builder.takeBytes(),
      etag: etag,
    );
  }
}
