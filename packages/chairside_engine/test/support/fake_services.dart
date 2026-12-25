import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'ai_answers.dart';
import 'fake_d1.dart';
import 'fake_github.dart';

/// A key that must never leave its header.
const testGeminiKey = 'gemini-test-key-0123456789';

/// What a fake model answers with: a map for a good answer, or a response for
/// anything else.
typedef FakeAnswer = FutureOr<Object> Function(String input);

/// Every service that the pipeline calls with a key, inside this process.
///
/// Gemini, Workers AI, D1, Cloudflare's upload API, GitHub, and the live
/// edition all answer the way the real ones do.
final class FakeServices {
  /// Creates the services. Without [schema] the database is still empty.
  FakeServices({bool schema = true}) : database = FakeD1(schema: schema);

  /// The private database.
  final FakeD1 database;

  /// The alerts.
  final FakeGitHub gitHub = FakeGitHub();

  /// Every AI call in order: triage, draft, repair, quotes, editorial, or
  /// smoke.
  final List<String> aiCalls = [];

  /// What each model was given to read, by the same names.
  final Map<String, List<String>> aiInputs = {};

  /// Every request to any service.
  final List<http.Request> requests = [];

  /// What the triage model says.
  FakeAnswer onTriage = (_) => triageJson();

  /// What the drafting model writes.
  FakeAnswer onDraft = (_) => draftJson();

  /// What the drafting model writes when it is asked to repair a card.
  FakeAnswer onRepair = (_) => draftJson();

  /// What the quote auditor says.
  FakeAnswer onQuotes = (_) => quoteAuditJson();

  /// What the editorial auditor says.
  FakeAnswer onEditorial = (_) => verdictJson();

  /// What a model says when somebody only tests the connection to it.
  FutureOr<Object> Function(String modelId) onSmoke = (_) => {'ok': true};

  /// The file that readers get.
  Uint8List? liveEdition;

  /// The header rules that came with the last upload.
  String? liveHeaders;

  /// How many times readers still get the old file after the next upload.
  int staleReads = 0;

  /// Whether Cloudflare refuses every upload.
  bool refusesUploads = false;

  /// Whether the public address gives no edition at all.
  bool isSiteDown = false;

  /// Called before every look at the public address.
  void Function() onLook = () {};

  static const _smokeTest = 'Connection test';

  Uint8List? _uploaded;
  Uint8List? _before;
  int _staleLeft = 0;

  /// Answers one request.
  Future<http.Response> answer(http.Request request) async {
    requests.add(request);
    final path = request.url.path;
    return switch (request.url.host) {
      'generativelanguage.googleapis.com' => _gemini(request),
      'api.github.com' => gitHub.answer(request),
      'readchairside.com' => _edition(request),
      'api.cloudflare.com' when path == FakeD1.path => database.answer(request),
      'api.cloudflare.com' when path.contains('/ai/run/') => _auditor(request),
      'api.cloudflare.com' when path.contains('/workers/') => _upload(request),
      _ => throw StateError('Not expected: ${request.method} ${request.url}'),
    };
  }

  Future<http.Response> _gemini(http.Request request) async {
    if (request.headers['x-goog-api-key'] != testGeminiKey) {
      return _json({'error': <String, Object?>{}}, 403);
    }
    final body = jsonDecode(request.body) as Map<String, Object?>;
    final input = body['input']! as String;
    final task = '${body['system_instruction']}';
    final isTriage = task.contains('Triage prompt');
    final isRepair = input.contains('<previous_draft>');
    final (name, reply) = task.startsWith(_smokeTest)
        ? ('smoke', (String _) => onSmoke('${body['model']}'))
        : isTriage
        ? ('triage', onTriage)
        : isRepair
        ? ('repair', onRepair)
        : ('draft', onDraft);
    final answer = await _ask(name, input, reply);
    if (answer is http.Response) return answer;
    return _json({
      'status': 'completed',
      'steps': [
        {
          'type': 'model_output',
          'content': [
            {'type': 'text', 'text': jsonEncode(answer)},
          ],
        },
      ],
      'usage': {
        'total_input_tokens': 1000,
        'total_output_tokens': 100,
        'total_thought_tokens': 100,
        'total_tokens': 1200,
      },
    });
  }

  Future<http.Response> _auditor(http.Request request) async {
    final body = jsonDecode(request.body) as Map<String, Object?>;
    final [system, user] = (body['messages']! as List<Object?>)
        .cast<Map<String, Object?>>();
    final task = '${system['content']}';
    final modelId = request.url.path.split('/ai/run/').last;
    final (name, reply) = task.startsWith(_smokeTest)
        ? ('smoke', (String _) => onSmoke(modelId))
        : task.contains('Quote audit prompt')
        ? ('quotes', onQuotes)
        : ('editorial', onEditorial);
    final answer = await _ask(name, '${user['content']}', reply);
    if (answer is http.Response) return answer;
    return _json({
      'success': true,
      'result': {
        'response': jsonEncode(answer),
        'usage': {'prompt_tokens': 1000, 'completion_tokens': 100},
      },
    });
  }

  Future<Object> _ask(String name, String input, FakeAnswer reply) async {
    aiCalls.add(name);
    aiInputs.putIfAbsent(name, () => []).add(input);
    return await reply(input);
  }

  http.Response _upload(http.Request request) {
    if (refusesUploads) {
      return _json({
        'success': false,
        'errors': [
          {'code': 10000, 'message': 'Authentication error'},
        ],
      }, 403);
    }
    final path = request.url.path;
    Object? result = <String, Object?>{'jwt': 'completion-token'};
    if (path.endsWith('assets-upload-session')) {
      final manifest =
          (jsonDecode(request.body) as Map<String, Object?>)['manifest']!
              as Map<String, Object?>;
      result = {
        'jwt': 'upload-token',
        'buckets': [
          [
            for (final file in manifest.values)
              (file! as Map<String, Object?>)['hash'],
          ],
        ],
      };
    } else if (path.endsWith('/assets/upload')) {
      _uploaded = base64.decode(_firstPart(request.body));
    } else {
      final metadata = jsonDecode(_firstPart(request.body));
      liveHeaders =
          (((metadata as Map)['assets'] as Map)['config'] as Map)['_headers']
              as String?;
      _before = liveEdition;
      liveEdition = _uploaded;
      _staleLeft = staleReads;
      staleReads = 0;
    }
    return _json({'success': true, 'result': result});
  }

  /// The body of the first part of a multipart request.
  static String _firstPart(String body) {
    final start = body.indexOf('\r\n\r\n') + 4;
    return body.substring(start, body.indexOf('\r\n--', start));
  }

  http.Response _edition(http.Request request) {
    if (request.url.path != '/edition/v1/latest.json') {
      throw StateError('Not expected: ${request.url}');
    }
    onLook();
    if (isSiteDown) return http.Response('Unavailable', 503);
    final file = _staleLeft > 0 ? _before : liveEdition;
    if (_staleLeft > 0) _staleLeft--;
    return file == null
        ? http.Response('Not found', 404)
        : http.Response.bytes(file, 200);
  }

  static http.Response _json(Object body, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status);
}
