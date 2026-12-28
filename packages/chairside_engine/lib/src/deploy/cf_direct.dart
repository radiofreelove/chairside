import 'dart:convert';
import 'dart:io';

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
  }) : _http = httpClient ?? http.Client();

  /// Cloudflare account ID.
  final String accountId;

  /// Scoped API token (`Workers Scripts: Edit`).
  final String apiToken;

  final http.Client _http;

  /// Computes Cloudflare's Wrangler-compatible 32-hex asset digest using BLAKE3.
  static String computeAssetHash(List<int> bytes, String relativePath) {
    final ext = p.extension(relativePath);
    final extNoDot = ext.startsWith('.') ? ext.substring(1) : ext;
    final payload = utf8.encode('${base64Encode(bytes)}$extNoDot');
    return blake3.convert(payload).hex().substring(0, 32);
  }

  /// Builds Worker multipart metadata enforcing `observability.enabled = false`.
  static Map<String, Object?> buildWorkerMetadata({
    required String completionJwt,
    required String headersText,
    String compatibilityDate = '2026-12-27',
  }) {
    return <String, Object?>{
      'main_module': 'worker.js',
      'compatibility_date': compatibilityDate,
      'observability': <String, Object?>{'enabled': false},
      'assets': <String, Object?>{
        'jwt': completionJwt,
        'config': <String, Object?>{
          '_headers': headersText,
          'html_handling': 'auto-trailing-slash',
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
  /// present on disk, [missingAssetFetcher] supplies its bytes fail-closed.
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
    final hashToFile = <String, ({File file, String relPath})>{};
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
      hashToFile[hash] = (file: file, relPath: rel);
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

    final sessionUri = Uri.parse(
      'https://api.cloudflare.com/client/v4/accounts/$accountId/workers/scripts/$scriptName/assets-upload-session',
    );
    final sessionResp = await _http.post(
      sessionUri,
      headers: {
        'Authorization': 'Bearer $apiToken',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'manifest': manifest}),
    );
    if (sessionResp.statusCode < 200 || sessionResp.statusCode >= 300) {
      throw StateError('Upload session failed: HTTP ${sessionResp.statusCode}');
    }
    final sessionJson = jsonDecode(sessionResp.body) as Map<String, Object?>;
    final sessionResult = sessionJson['result']! as Map<String, Object?>;
    var completionJwt = sessionResult['jwt']! as String;
    final rawBuckets = sessionResult['buckets'] as List<Object?>? ?? const [];

    var bucketCount = 0;
    for (final rawBucket in rawBuckets) {
      final hashes = (rawBucket! as List<Object?>).cast<String>();
      final uploadReq = http.MultipartRequest(
        'POST',
        Uri.parse(
          'https://api.cloudflare.com/client/v4/accounts/$accountId/workers/assets/upload?base64=true',
        ),
      );
      uploadReq.headers['Authorization'] = 'Bearer $completionJwt';
      for (final hash in hashes) {
        final item = hashToFile[hash];
        if (item != null) {
          uploadReq.fields[hash] = base64Encode(item.file.readAsBytesSync());
          continue;
        }
        final preservedPath = hashToPreservedPath[hash];
        if (preservedPath == null || missingAssetFetcher == null) {
          throw StateError('Upload requested missing asset hash $hash.');
        }
        final fetched = await missingAssetFetcher(preservedPath, hash);
        if (fetched == null) {
          throw StateError(
            'Fallback fetcher returned null for preserved asset $preservedPath.',
          );
        }
        uploadReq.fields[hash] = base64Encode(fetched);
      }
      final streamed = await _http.send(uploadReq);
      final body = await streamed.stream.bytesToString();
      if (streamed.statusCode != 201 && streamed.statusCode != 202) {
        throw StateError('Bucket upload failed: HTTP ${streamed.statusCode}');
      }
      final uploadJson = jsonDecode(body) as Map<String, Object?>;
      final res = uploadJson['result'] as Map<String, Object?>?;
      if (res != null && res['jwt'] is String) {
        completionJwt = res['jwt']! as String;
      }
      bucketCount++;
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
    deployReq.fields['metadata'] = jsonEncode(metadata);
    deployReq.files.add(
      http.MultipartFile.fromString(
        'worker.js',
        'export default { async fetch(request, env) { return env.ASSETS.fetch(request); } };\n',
        filename: 'worker.js',
        contentType: http.MediaType('application', 'javascript+module'),
      ),
    );
    final deployResp = await _http.send(deployReq);
    if (deployResp.statusCode < 200 || deployResp.statusCode >= 300) {
      throw StateError('Worker deploy failed: HTTP ${deployResp.statusCode}');
    }
    return CfDeployResult(
      scriptName: scriptName,
      uploadedBuckets: bucketCount,
      assetCount: manifest.length,
      observabilityEnabled: false,
    );
  }
}
