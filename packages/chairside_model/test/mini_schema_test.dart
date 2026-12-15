import 'package:test/test.dart';

import 'support/mini_schema.dart';

void main() {
  MiniSchema schema(Map<String, Object?> root) => MiniSchema(root);

  test('accepts a value that meets every keyword', () {
    final s = schema({
      r'$schema': 'https://json-schema.org/draft/2020-12/schema',
      'title': 'T',
      'description': 'D',
      'type': 'object',
      'required': ['a', 'b', 'c', 'd'],
      'properties': {
        'a': {r'$ref': r'#/$defs/word'},
        'b': {
          'type': 'array',
          'maxItems': 2,
          'uniqueItems': true,
          'items': {'type': 'integer'},
        },
        'c': {'const': 1},
        'd': {
          'enum': ['x', 'y'],
        },
        'e': {
          'type': ['string', 'null'],
        },
      },
      r'$defs': {
        'word': {
          'type': 'string',
          'minLength': 2,
          'maxLength': 4,
          'pattern': r'^[a-z]+$',
        },
      },
    });
    expect(
      s.validate({
        'a': 'abc',
        'b': [1, 2],
        'c': 1,
        'd': 'y',
        'e': null,
        'unknown': true,
      }),
      isEmpty,
    );
  });

  group('rejects', () {
    final cases = <String, (Map<String, Object?>, Object?)>{
      'wrong type': ({'type': 'string'}, 3),
      'wrong type in a list of types': (
        {
          'type': ['string', 'null'],
        },
        false,
      ),
      'a const mismatch': ({'const': 'a'}, 'b'),
      'a value outside the enum': (
        {
          'enum': ['a'],
        },
        'b',
      ),
      'a pattern mismatch': ({'pattern': r'^\d+$'}, '12a'),
      'a short string': ({'minLength': 3}, 'ab'),
      'a long string': ({'maxLength': 1}, 'ab'),
      'too many items': ({'maxItems': 1}, [1, 2]),
      'repeated items': ({'uniqueItems': true}, ['a', 'a']),
      'a bad item': (
        {
          'items': {'type': 'string'},
        },
        [1],
      ),
      'a missing required field': (
        {
          'required': ['a'],
        },
        <String, Object?>{},
      ),
      'a bad property': (
        {
          'properties': {
            'a': {'type': 'string'},
          },
        },
        {'a': 1},
      ),
    };
    for (final MapEntry(key: name, value: (root, value)) in cases.entries) {
      test(name, () => expect(schema(root).validate(value), isNotEmpty));
    }
  });

  test('follows local references', () {
    final s = schema({
      r'$ref': r'#/$defs/n',
      r'$defs': {
        'n': {'type': 'integer'},
      },
    });
    expect(s.validate(1), isEmpty);
    expect(s.validate('1'), isNotEmpty);
  });

  test('throws on a keyword it does not support', () {
    expect(
      () => schema({'additionalProperties': false}).validate({}),
      throwsUnsupportedError,
    );
    expect(
      () => schema({'format': 'date'}).validate('2026-01-01'),
      throwsUnsupportedError,
    );
  });

  test('throws on a remote reference', () {
    expect(
      () => schema({r'$ref': 'https://example.org/x.json'}).validate(1),
      throwsUnsupportedError,
    );
  });
}
