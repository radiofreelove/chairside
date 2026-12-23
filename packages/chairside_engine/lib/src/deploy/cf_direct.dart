import 'dart:convert';

import 'package:http/http.dart' as http;

import '../http/api_client.dart';
import '../http/cloudflare_api.dart';
import 'static_files.dart';

/// A Cloudflare Worker that only serves files.
enum StaticWorker {
  /// The website.
  site(
    scriptName: 'chairside-site',
    htmlHandling: 'auto-trailing-slash',
    notFoundHandling: '404-page',
  ),

  /// The signed daily edition.
  edition(
    scriptName: 'chairside-edition',
    htmlHandling: 'none',
    notFoundHandling: 'none',
  );

  const StaticWorker({
    required this.scriptName,
    required this.htmlHandling,
    required this.notFoundHandling,
  });

  /// The name of the Worker.
  final String scriptName;

  /// How Cloudflare maps a path to an HTML file.
  final String htmlHandling;

  /// What Cloudflare answers when there is no file.
  final String notFoundHandling;
}

/// What a deploy did.
typedef DeployReport = ({int fileCount, int uploadedCount});

/// Publishes static files through Cloudflare's Direct Upload API.
///
/// A deploy has three steps: name every file, send the ones that Cloudflare
/// does not have, and attach them to the Worker. Readers see the new files
/// only after the last step, so a deploy that fails changes nothing.
///
/// See <https://developers.cloudflare.com/workers/static-assets/direct-upload/>.
final class DirectUpload {
  /// Creates an uploader for one account.
  DirectUpload({
    required String accountId,
    required String apiToken,
    required http.Client client,
    Uri? apiBase,
    Wait? wait,
  }) : _api = CloudflareApi(
         accountId: accountId,
         apiToken: apiToken,
         client: client,
         apiBase: apiBase,
         wait: wait,
       );

  final CloudflareApi _api;

  /// Publishes [content] as the only files of [worker].
  ///
  /// Throws a [DeployException] when any step fails.
  Future<DeployReport> deploy(StaticWorker worker, StaticFiles content) async {
    try {
      return await _deploy(worker, content);
    } on CloudflareException catch (error) {
      throw DeployException(error.message);
    }
  }

  Future<DeployReport> _deploy(StaticWorker worker, StaticFiles content) async {
    final script = 'workers/scripts/${worker.scriptName}';
    final hashes = {
      for (final MapEntry(key: path, value: bytes) in content.files.entries)
        path: assetHash(path, bytes),
    };
    final pathOfHash = {
      for (final MapEntry(key: path, value: hash) in hashes.entries) hash: path,
    };

    final session = await _api.call(
      'start the upload',
      () => http.Request('POST', _api.url('$script/assets-upload-session'))
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode({
          'manifest': {
            for (final MapEntry(key: path, value: hash) in hashes.entries)
              path: {'hash': hash, 'size': content.files[path]!.length},
          },
        }),
    );
    final (uploadToken, buckets) = _readSession(session, pathOfHash);

    // With nothing to send, the first token already completes the upload.
    var completionToken = buckets.isEmpty ? uploadToken : null;
    for (final (index, bucket) in buckets.indexed) {
      final result = await _api.call(
        'store files (part ${index + 1} of ${buckets.length})',
        () =>
            http.MultipartRequest(
                'POST',
                _api.url('workers/assets/upload', query: {'base64': 'true'}),
              )
              ..files.addAll([
                for (final hash in bucket)
                  http.MultipartFile.fromBytes(
                    hash,
                    ascii.encode(
                      base64Encode(content.files[pathOfHash[hash]!]!),
                    ),
                    filename: hash,
                    contentType: http.MediaType.parse(
                      StaticFiles.contentTypeOf(pathOfHash[hash]!),
                    ),
                  ),
              ]),
        bearer: uploadToken,
      );
      if (result case {'jwt': final String token} when token.isNotEmpty) {
        completionToken = token;
      }
    }
    if (completionToken == null) {
      throw const DeployException(
        'Cloudflare took every file but did not confirm the upload.',
      );
    }

    await _api.call(
      'publish the files',
      () => http.MultipartRequest('PUT', _api.url(script))
        ..files.add(
          http.MultipartFile.fromBytes(
            'metadata',
            utf8.encode(
              jsonEncode({
                'assets': {
                  'jwt': completionToken,
                  'config': {
                    'html_handling': worker.htmlHandling,
                    'not_found_handling': worker.notFoundHandling,
                    // Header rules go here as text, the way Wrangler sends
                    // them. They are not one of the files in the manifest.
                    '_headers': content.headers,
                  },
                },
              }),
            ),
            contentType: http.MediaType('application', 'json'),
          ),
        ),
    );
    return (
      fileCount: content.files.length,
      uploadedCount: buckets.fold(0, (sum, bucket) => sum + bucket.length),
    );
  }

  static (String, List<List<String>>) _readSession(
    Object? session,
    Map<String, String> pathOfHash,
  ) {
    if (session
        case {
          'jwt': final String token,
          'buckets': final List<Object?> rawBuckets,
        }
        when token.isNotEmpty) {
      final buckets = [
        for (final bucket in rawBuckets)
          if (bucket is List<Object?>)
            [
              for (final hash in bucket)
                if (hash is String && pathOfHash.containsKey(hash))
                  hash
                else
                  throw const DeployException(
                    'Cloudflare asked for a file that is not in this deploy.',
                  ),
            ]
          else
            throw const DeployException(_strangeSession),
      ];
      return (token, buckets);
    }
    throw const DeployException(_strangeSession);
  }

  static const _strangeSession =
      'Cloudflare answered the upload request in an unknown form.';
}
