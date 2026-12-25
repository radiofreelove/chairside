import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

void main() {
  group('JsonObject.parse', () {
    test('decodes a valid JSON object', () {
      final json = JsonObject.parse('{"name":"Chairside","count":2}');
      expect(json.path, isEmpty);
      expect(json.text('name'), 'Chairside');
      expect(json.count('count'), 2);
    });

    test('uses a custom path for decoded objects and field errors', () {
      final json = JsonObject.parse('{"name":"Chairside"}', path: 'audit_json');
      expect(json.path, 'audit_json');
      expect(json.pathOf('name'), 'audit_json.name');
      expect(
        () => json.text('missing'),
        throwsA(
          isA<EditionFormatException>().having(
            (error) => error.path,
            'path',
            'audit_json.missing',
          ),
        ),
      );
    });

    test('throws EditionFormatException on malformed JSON', () {
      for (final source in ['', '{', '{not json', '{"a": 1,}']) {
        expect(
          () => JsonObject.parse(source),
          throwsA(
            isA<EditionFormatException>()
                .having((error) => error.path, 'path', '')
                .having(
                  (error) => error.problem,
                  'problem',
                  startsWith('not JSON: '),
                ),
          ),
          reason: source,
        );
      }

      expect(
        () => JsonObject.parse('{bad', path: 'audit_json'),
        throwsA(
          isA<EditionFormatException>()
              .having((error) => error.path, 'path', 'audit_json')
              .having(
                (error) => error.problem,
                'problem',
                startsWith('not JSON: '),
              ),
        ),
      );
    });

    test('throws EditionFormatException on non-object JSON roots', () {
      for (final source in ['[]', '"text"', '42', 'true', 'null']) {
        expect(
          () => JsonObject.parse(source),
          throwsA(
            isA<EditionFormatException>()
                .having((error) => error.path, 'path', '')
                .having(
                  (error) => error.problem,
                  'problem',
                  'expected an object',
                ),
          ),
          reason: source,
        );
      }

      expect(
        () => JsonObject.parse('[]', path: 'identifiers_json'),
        throwsA(
          isA<EditionFormatException>()
              .having((error) => error.path, 'path', 'identifiers_json')
              .having(
                (error) => error.problem,
                'problem',
                'expected an object',
              ),
        ),
      );
    });
  });
}
