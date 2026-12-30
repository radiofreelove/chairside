import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:hashlib/hashlib.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

/// Result returned after deploying a static-asset Worker to Cloudflare.
final class CfDeployResult {
  /// Creates a deployment result.
  const CfDeployResult({
    required this.scriptName,
    required this.uploadedBuckets,
    required this.assetCount,
    required this.observabilityEnabled,
  });

  /// Deployed Worker script name.
  final String scriptName;

  /// Number of asset buckets uploaded in this session.
  final int uploadedBuckets;

  /// Total files registered in the asset manifest.
  final int assetCount;

  /// Confirmed metadata observability flag (always `false` for Chairside).
  final bool observabilityEnabled;
}

/// Pure-Dart BLAKE3 Cloudflare Workers Static Assets Direct Upload client.
///
/// Deploys both `chairside-site` and `chairside-edition` with
/// `"observability": {"enabled": false}` explicitly set in Worker metadata.
final class CloudflareDirectDeployer {
  /// Creates a deployer.
  CloudflareDirectDeployer({
    required this.accountId,
    required this.apiToken,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 30),
    StringSink? warningSink,
  }) : _http = httpClient ?? http.Client(),
       _warnings = warningSink ?? stderr;

  /// Cloudflare account ID.
  final String accountId;

  /// Scoped API token (`Workers Scripts: Edit`).
  final String apiToken;

  /// Per-request HTTP timeout (`30s` default).
  final Duration timeout;

  final http.Client _http;
  final StringSink _warnings;

  /// Computes Cloudflare's Wrangler-compatible 32-hex asset digest using BLAKE3.
  static String computeAssetHash(List<int> bytes, String relativePath) {
    final ext = p.extension(relativePath);
    final extNoDot = ext.startsWith('.') ? ext.substring(1) : ext;
    final payload = utf8.encode('${base64Encode(bytes)}$extNoDot');
    return blake3.convert(payload).hex().substring(0, 32);
  }

  /// Resolves the HTTP MIME type attached to an uploaded static asset part.
  static http.MediaType mediaTypeForPath(String relativePath) {
    switch (p.extension(relativePath).toLowerCase()) {
      case '.html':
        return http.MediaType('text', 'html', {'charset': 'utf-8'});
      case '.css':
        return http.MediaType('text', 'css', {'charset': 'utf-8'});
      case '.json':
        return http.MediaType('application', 'json', {'charset': 'utf-8'});
      case '.webmanifest':
        return http.MediaType('application', 'manifest+json');
      case '.svg':
        return http.MediaType('image', 'svg+xml');
      case '.png':
        return http.MediaType('image', 'png');
      case '.ico':
        return http.MediaType('image', 'x-icon');
      case '.woff2':
        return http.MediaType('font', 'woff2');
      case '.ttf':
        return http.MediaType('font', 'ttf');
      case '.txt':
        return http.MediaType('text', 'plain', {'charset': 'utf-8'});
      case '.xml':
        return http.MediaType('application', 'xml', {'charset': 'utf-8'});
      case '.m4a':
        return http.MediaType('audio', 'mp4');
      default:
        return http.MediaType('application', 'octet-stream');
    }
  }

  /// Builds Worker multipart metadata enforcing `observability.enabled = false`.
  static Map<String, Object?> buildWorkerMetadata({
    required String completionJwt,
    required String headersText,
    String compatibilityDate = '2026-12-27',
  }) {
    return <String, Object?>{
      'compatibility_date': compatibilityDate,
      'observability': <String, Object?>{'enabled': false},
      'assets': <String, Object?>{
        'jwt': completionJwt,
        'config': <String, Object?>{
          '_headers': headersText,
          'html_handling': 'drop-trailing-slash',
          'not_found_handling': '404-page',
        },
      },
    };
  }

  /// Uploads static files from [assetsDir] and deploys [scriptName].
  ///
  /// When [preservedManifest] is provided, existing asset paths (such as
  /// immutable `/audio/v1/*.m4a` clips and archived editions) are retained in
  /// the Worker manifest. If Cloudflare asks to re-upload a preserved hash not
  /// present on disk, [missingAssetFetcher] supplies its bytes; if it returns
  /// `null`, that stale preserved entry is dropped with a warning so
  /// retractions and deploys cannot be permanently blocked.
  Future<CfDeployResult> deployDirectory({
    required String scriptName,
    required String assetsDir,
    required String headersPath,
    Map<String, ({String hash, int size})> preservedManifest = const {},
    Future<List<int>?> Function(String assetPath, String hash)?
    missingAssetFetcher,
  }) async {
    final root = Directory(assetsDir);
    if (!root.existsSync()) {
      throw ArgumentError('Assets directory does not exist: $assetsDir');
    }
    final headersText = File(headersPath).readAsStringSync();
    final manifest = <String, Map<String, Object?>>{};
    final hashToFile = <String, ({Uint8List bytes, String relPath})>{};
    final hashToPreservedPath = <String, String>{};

    final files =
        root
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => p.basename(f.path) != '_headers')
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));

    for (final file in files) {
      final rel = p.relative(file.path, from: root.path).replaceAll('\\', '/');
      final bytes = file.readAsBytesSync();
      final hash = computeAssetHash(bytes, rel);
      manifest['/$rel'] = {'hash': hash, 'size': bytes.length};
      hashToFile[hash] = (bytes: bytes, relPath: rel);
    }

    for (final entry in preservedManifest.entries) {
      final normalizedPath = entry.key.startsWith('/')
          ? entry.key
          : '/${entry.key}';
      manifest.putIfAbsent(normalizedPath, () {
        hashToPreservedPath[entry.value.hash] = normalizedPath;
        return {'hash': entry.value.hash, 'size': entry.value.size};
      });
    }

    var completionJwt = '';
    var bucketCount = 0;
    for (var attempt = 0; attempt < 2; attempt++) {
      final sessionUri = Uri.parse(
        'https://api.cloudflare.com/client/v4/accounts/$accountId/workers/scripts/$scriptName/assets-upload-session',
      );
      final sessionResp = await _http
          .post(
            sessionUri,
            headers: {
              'Authorization': 'Bearer $apiToken',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'manifest': manifest}),
          )
          .timeout(timeout);
      if (sessionResp.statusCode < 200 || sessionResp.statusCode >= 300) {
        throw StateError(
          _formatCloudflareError(
            'Upload session failed',
            sessionResp.statusCode,
            sessionResp.body,
          ),
        );
      }
      final sessionJson = jsonDecode(sessionResp.body) as Map<String, Object?>;
      final sessionResult = sessionJson['result']! as Map<String, Object?>;
      final uploadJwt = sessionResult['jwt']! as String;
      completionJwt = uploadJwt;
      final rawBuckets = sessionResult['buckets'] as List<Object?>? ?? const [];

      final droppedPaths = <String>[];
      final fetchedCache = <String, List<int>>{};
      for (final rawBucket in rawBuckets) {
        final hashes = (rawBucket! as List<Object?>).cast<String>();
        for (final hash in hashes) {
          if (hashToFile.containsKey(hash) || fetchedCache.containsKey(hash)) {
            continue;
          }
          final preservedPath = hashToPreservedPath[hash];
          if (preservedPath == null || missingAssetFetcher == null) {
            throw StateError('Upload requested missing asset hash $hash.');
          }
          final fetched = await missingAssetFetcher(preservedPath, hash);
          if (fetched == null) {
            _warnings.writeln(
              'WARNING: Dropping stale preserved asset $preservedPath (missing/404).',
            );
            droppedPaths.add(preservedPath);
          } else {
            fetchedCache[hash] = fetched;
          }
        }
      }

      if (droppedPaths.isNotEmpty) {
        for (final path in droppedPaths) {
          manifest.remove(path);
        }
        hashToPreservedPath.removeWhere(
          (_, path) => droppedPaths.contains(path),
        );
        continue;
      }

      bucketCount = 0;
      const maxBucketConcurrency = 3;
      final bucketLists = rawBuckets
          .map((raw) => (raw! as List<Object?>).cast<String>())
          .toList(growable: false);
      for (var i = 0; i < bucketLists.length; i += maxBucketConcurrency) {
        final batchEnd = i + maxBucketConcurrency > bucketLists.length
            ? bucketLists.length
            : i + maxBucketConcurrency;
        final batch = bucketLists.sublist(i, batchEnd);
        final batchJwts = await Future.wait(
          batch.map((hashes) async {
            final uploadReq = http.MultipartRequest(
              'POST',
              Uri.parse(
                'https://api.cloudflare.com/client/v4/accounts/$accountId/workers/assets/upload?base64=true',
              ),
            );
            uploadReq.headers['Authorization'] = 'Bearer $uploadJwt';
            for (final hash in hashes) {
              final item = hashToFile[hash];
              if (item != null) {
                uploadReq.files.add(
                  http.MultipartFile.fromBytes(
                    hash,
                    utf8.encode(base64Encode(item.bytes)),
                    filename: hash,
                    contentType: mediaTypeForPath(item.relPath),
                  ),
                );
                continue;
              }
              final preservedPath = hashToPreservedPath[hash]!;
              final fetched = fetchedCache[hash]!;
              uploadReq.files.add(
                http.MultipartFile.fromBytes(
                  hash,
                  utf8.encode(base64Encode(fetched)),
                  filename: hash,
                  contentType: mediaTypeForPath(preservedPath),
                ),
              );
            }
            final streamed = await _http.send(uploadReq).timeout(timeout);
            final body = await streamed.stream.bytesToString().timeout(timeout);
            if (streamed.statusCode != 201 && streamed.statusCode != 202) {
              throw StateError(
                _formatCloudflareError(
                  'Bucket upload failed',
                  streamed.statusCode,
                  body,
                ),
              );
            }
            final uploadJson = jsonDecode(body) as Map<String, Object?>;
            final res = uploadJson['result'] as Map<String, Object?>?;
            final jwt = res?['jwt'];
            return (jwt is String && jwt.isNotEmpty) ? jwt : null;
          }),
        );
        for (final jwt in batchJwts) {
          if (jwt != null) {
            completionJwt = jwt;
          }
        }
        bucketCount += batch.length;
      }
      break;
    }

    final metadata = buildWorkerMetadata(
      completionJwt: completionJwt,
      headersText: headersText,
    );
    final deployReq = http.MultipartRequest(
      'PUT',
      Uri.parse(
        'https://api.cloudflare.com/client/v4/accounts/$accountId/workers/scripts/$scriptName',
      ),
    );
    deployReq.headers['Authorization'] = 'Bearer $apiToken';
    deployReq.files.add(
      http.MultipartFile.fromBytes(
        'metadata',
        utf8.encode(jsonEncode(metadata)),
        contentType: http.MediaType('application', 'json'),
      ),
    );
    final deployResp = await _http.send(deployReq).timeout(timeout);
    final deployBody = await deployResp.stream.bytesToString().timeout(timeout);
    if (deployResp.statusCode < 200 || deployResp.statusCode >= 300) {
      throw StateError(
        _formatCloudflareError(
          'Worker deploy failed',
          deployResp.statusCode,
          deployBody,
        ),
      );
    }

    var obsEnabled = _extractObservabilityEnabled(deployBody) ?? false;
    if (obsEnabled) {
      throw StateError(
        'Cloudflare deploy response reported observability.enabled=true for $scriptName.',
      );
    }
    try {
      final settingsResp = await _http
          .get(
            Uri.parse(
              'https://api.cloudflare.com/client/v4/accounts/$accountId/workers/scripts/$scriptName/settings',
            ),
            headers: {'Authorization': 'Bearer $apiToken'},
          )
          .timeout(timeout);
      if (settingsResp.statusCode >= 200 && settingsResp.statusCode < 300) {
        final settingsObs = _extractObservabilityEnabled(settingsResp.body);
        if (settingsObs == true) {
          obsEnabled = true;
          throw StateError(
            'Cloudflare Worker settings reported observability.enabled=true for $scriptName.',
          );
        }
      } else if (settingsResp.statusCode != 404) {
        _warnings.writeln(
          'WARNING: Worker settings verification returned HTTP ${settingsResp.statusCode} for $scriptName.',
        );
      }
    } catch (e) {
      if (e is StateError && e.message.contains('observability.enabled=true')) {
        rethrow;
      }
      _warnings.writeln(
        'WARNING: Worker settings verification failed after HTTP 200 deploy for $scriptName: $e',
      );
    }

    return CfDeployResult(
      scriptName: scriptName,
      uploadedBuckets: bucketCount,
      assetCount: manifest.length,
      observabilityEnabled: obsEnabled,
    );
  }

  static bool? _extractObservabilityEnabled(String responseBody) {
    try {
      final decoded = jsonDecode(responseBody);
      if (decoded is Map<String, Object?>) {
        final result = decoded['result'];
        if (result is Map<Object?, Object?>) {
          final obs = result['observability'];
          if (obs is Map<Object?, Object?> && obs['enabled'] is bool) {
            return obs['enabled']! as bool;
          }
        }
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  static String _formatCloudflareError(
    String action,
    int statusCode,
    String responseBody,
  ) {
    try {
      final decoded = jsonDecode(responseBody);
      if (decoded is Map<String, Object?>) {
        final rawErrors = decoded['errors'];
        if (rawErrors is List<Object?> && rawErrors.isNotEmpty) {
          final summary = rawErrors
              .whereType<Map<Object?, Object?>>()
              .map((e) {
                final code = e['code'];
                final msg = e['message'];
                return code != null ? '$code: $msg' : '$msg';
              })
              .join('; ');
          if (summary.isNotEmpty) {
            return '$action: HTTP $statusCode ($summary)';
          }
        }
      }
    } on FormatException {
      // Ignore non-JSON error bodies and report HTTP status only.
    }
    return '$action: HTTP $statusCode';
  }
}
