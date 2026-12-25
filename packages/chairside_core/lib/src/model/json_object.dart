import 'dart:convert';

import 'calendar_date.dart';
import 'edition_format_exception.dart';

/// A strict reader for one decoded JSON object.
///
/// Each method either returns a value of exactly the requested kind or throws
/// an [EditionFormatException] that names the full path. Nothing is converted,
/// and fields that nobody asks for are ignored, which is what lets old readers
/// accept optional fields added later within the same version.
final class JsonObject {
  JsonObject._(this._map, this.path);

  /// Wraps [value], which must be a JSON object, as the thing at [path].
  factory JsonObject.of(Object? value, {String path = ''}) {
    if (value is! Map<String, Object?>) {
      throw EditionFormatException(path, 'expected an object');
    }
    return JsonObject._(value, path);
  }

  /// Decodes [source] as a JSON object at [path].
  ///
  /// Throws an [EditionFormatException] when [source] is not valid JSON or does
  /// not decode to a JSON object.
  factory JsonObject.parse(String source, {String path = ''}) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException catch (error) {
      throw EditionFormatException(path, 'not JSON: ${error.message}');
    }
    return JsonObject.of(decoded, path: path);
  }

  final Map<String, Object?> _map;

  /// The path of this object, or an empty string at the top level.
  final String path;

  /// The decoded object itself.
  Map<String, Object?> get raw => _map;

  /// The full path of the field named [key].
  String pathOf(String key) => path.isEmpty ? key : '$path.$key';

  /// Throws an exception about the field named [key].
  Never fail(String key, String problem) =>
      throw EditionFormatException(pathOf(key), problem);

  Object? _required(String key) {
    if (!_map.containsKey(key)) fail(key, 'missing');
    return _map[key];
  }

  /// A required string with at least one character.
  String text(String key) {
    final value = _required(key);
    if (value is! String) fail(key, 'expected text');
    if (value.isEmpty) fail(key, 'empty');
    return value;
  }

  /// A string that may be null or missing, but never empty.
  String? optionalText(String key) {
    final value = _map[key];
    if (value == null) return null;
    if (value is! String) fail(key, 'expected text or null');
    if (value.isEmpty) fail(key, 'empty');
    return value;
  }

  /// A required string that must equal [expected].
  void constantText(String key, String expected) {
    if (_required(key) != expected) fail(key, 'expected "$expected"');
  }

  /// A required whole number that must equal [expected].
  void constantInteger(String key, int expected) {
    final value = _required(key);
    if (value is! int || value != expected) fail(key, 'expected $expected');
  }

  /// A required whole number that is zero or more.
  int count(String key) {
    final value = _required(key);
    if (value is! int) fail(key, 'expected a whole number');
    if (value < 0) fail(key, 'negative');
    return value;
  }

  /// A required finite number, whole or not.
  double number(String key) {
    final value = _required(key);
    if (value is! num) fail(key, 'expected a number');
    return value.toDouble();
  }

  /// A required list of shapes, each a list of points with two numbers.
  List<List<List<double>>> numberLists(String key) => [
    for (final (shapeIndex, shape) in _list(key).indexed)
      if (shape is List<Object?>)
        [
          for (final (index, point) in shape.indexed)
            if (point case [final num x, final num y])
              [x.toDouble(), y.toDouble()]
            else
              fail('$key[$shapeIndex][$index]', 'expected two numbers'),
        ]
      else
        fail('$key[$shapeIndex]', 'expected a list'),
  ];

  /// A required true or false value.
  bool flag(String key) {
    final value = _required(key);
    if (value is! bool) fail(key, 'expected true or false');
    return value;
  }

  /// A required strict calendar date.
  CalendarDate date(String key) =>
      CalendarDate.tryParse(text(key)) ?? fail(key, 'not a YYYY-MM-DD date');

  /// A required strict UTC timestamp.
  DateTime timestamp(String key) =>
      parseUtcTimestamp(text(key)) ??
      fail(key, 'not a YYYY-MM-DDTHH:MM:SSZ timestamp');

  /// A required value from a fixed vocabulary.
  T choice<T extends Object>(String key, T? Function(String wire) parse) =>
      parse(text(key)) ?? fail(key, 'unknown value');

  /// A required nested object.
  JsonObject object(String key) =>
      JsonObject.of(_required(key), path: pathOf(key));

  /// A required list of objects.
  List<JsonObject> objects(String key) => [
    for (final (index, item) in _list(key).indexed)
      JsonObject.of(item, path: '${pathOf(key)}[$index]'),
  ];

  /// A required list of strings, each with at least one character.
  List<String> texts(String key) => [
    for (final (index, item) in _list(key).indexed)
      if (item is String && item.isNotEmpty)
        item
      else
        fail('$key[$index]', 'expected text'),
  ];

  List<Object?> _list(String key) {
    final value = _required(key);
    if (value is! List<Object?>) fail(key, 'expected a list');
    return value;
  }
}
