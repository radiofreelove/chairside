// A small JSON Schema (draft 2020-12) validator for the keywords the
// edition schemas use. It throws on any other keyword, so a schema can
// never use a rule this validator would silently skip.

import 'dart:convert';

/// The keywords this validator understands.
const supportedKeywords = {
  r'$schema',
  r'$defs',
  r'$ref',
  'title',
  'description',
  'type',
  'const',
  'enum',
  'pattern',
  'minLength',
  'maxLength',
  'maxItems',
  'uniqueItems',
  'items',
  'properties',
  'required',
};

/// Validates JSON values against one root schema.
final class MiniSchema {
  MiniSchema(Object? root)
    : root = root is Map<String, Object?>
          ? root
          : throw ArgumentError('A schema must be a JSON object');

  /// Reads a schema from JSON text.
  factory MiniSchema.parse(String text) => MiniSchema(jsonDecode(text));

  final Map<String, Object?> root;

  /// Every problem with [value], as `path: message`. Empty when valid.
  List<String> validate(Object? value) {
    final errors = <String>[];
    _check(root, value, r'$', errors);
    return errors;
  }

  void _check(
    Map<String, Object?> schema,
    Object? value,
    String path,
    List<String> errors,
  ) {
    for (final key in schema.keys) {
      if (!supportedKeywords.contains(key)) {
        throw UnsupportedError('Unsupported schema keyword "$key" at $path');
      }
    }
    if (schema[r'$ref'] case final String ref) {
      _check(_resolve(ref), value, path, errors);
    }
    if (schema.containsKey('type') && !_typeMatches(schema['type'], value)) {
      errors.add('$path: must be of type ${schema['type']}');
      return;
    }
    if (schema.containsKey('const') && !_equal(schema['const'], value)) {
      errors.add('$path: must equal ${jsonEncode(schema['const'])}');
    }
    if (schema['enum'] case final List<Object?> options) {
      if (!options.any((option) => _equal(option, value))) {
        errors.add('$path: must be one of ${jsonEncode(options)}');
      }
    }
    if (value is String) _checkString(schema, value, path, errors);
    if (value is List<Object?>) _checkList(schema, value, path, errors);
    if (value is Map<String, Object?>) {
      _checkObject(schema, value, path, errors);
    }
  }

  void _checkString(
    Map<String, Object?> schema,
    String value,
    String path,
    List<String> errors,
  ) {
    final length = value.runes.length;
    if (schema['minLength'] case final int min when length < min) {
      errors.add('$path: must be at least $min characters');
    }
    if (schema['maxLength'] case final int max when length > max) {
      errors.add('$path: must be at most $max characters');
    }
    if (schema['pattern'] case final String pattern) {
      if (!RegExp(pattern, unicode: true).hasMatch(value)) {
        errors.add('$path: must match $pattern');
      }
    }
  }

  void _checkList(
    Map<String, Object?> schema,
    List<Object?> value,
    String path,
    List<String> errors,
  ) {
    if (schema['maxItems'] case final int max when value.length > max) {
      errors.add('$path: must have at most $max items');
    }
    if (schema['uniqueItems'] == true) {
      final seen = <String>{};
      for (final item in value) {
        if (!seen.add(jsonEncode(item))) {
          errors.add('$path: items must be unique');
          break;
        }
      }
    }
    if (schema['items'] case final Map<String, Object?> items) {
      for (var i = 0; i < value.length; i++) {
        _check(items, value[i], '$path[$i]', errors);
      }
    }
  }

  void _checkObject(
    Map<String, Object?> schema,
    Map<String, Object?> value,
    String path,
    List<String> errors,
  ) {
    if (schema['required'] case final List<Object?> required) {
      for (final key in required) {
        if (!value.containsKey(key)) errors.add('$path.$key: is missing');
      }
    }
    if (schema['properties'] case final Map<String, Object?> properties) {
      for (final MapEntry(key: name, value: property) in properties.entries) {
        if (value.containsKey(name) && property is Map<String, Object?>) {
          _check(property, value[name], '$path.$name', errors);
        }
      }
    }
  }

  Map<String, Object?> _resolve(String ref) {
    if (!ref.startsWith(r'#/$defs/')) {
      throw UnsupportedError('Only local #/\$defs references: $ref');
    }
    final name = ref.substring(r'#/$defs/'.length);
    final defs = root[r'$defs'];
    if (defs is Map<String, Object?> && defs[name] is Map<String, Object?>) {
      return defs[name]! as Map<String, Object?>;
    }
    throw ArgumentError('Unknown reference $ref');
  }

  static bool _typeMatches(Object? type, Object? value) => switch (type) {
    final String name => _isType(name, value),
    final List<Object?> names => names.any(
      (name) => name is String && _isType(name, value),
    ),
    _ => throw ArgumentError('Bad type keyword: $type'),
  };

  static bool _isType(String name, Object? value) => switch (name) {
    'null' => value == null,
    'boolean' => value is bool,
    'string' => value is String,
    'integer' => value is int,
    'number' => value is num,
    'array' => value is List<Object?>,
    'object' => value is Map<String, Object?>,
    _ => throw ArgumentError('Unknown type "$name"'),
  };

  static bool _equal(Object? a, Object? b) => jsonEncode(a) == jsonEncode(b);
}
