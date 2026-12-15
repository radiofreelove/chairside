/// Typed reading of decoded JSON, with errors that name the field.
library;

import 'dates.dart';
import 'enums.dart';
import 'format_exception.dart';

/// Reads fields from one JSON object.
final class JsonObjectReader {
  JsonObjectReader(Object? value, this.path)
    : map = value is Map<String, Object?>
          ? value
          : throw EditionFormatException(path, 'must be a JSON object');

  final Map<String, Object?> map;
  final String path;

  String _at(String key) => '$path.$key';

  Object? _required(String key) {
    if (!map.containsKey(key)) {
      throw EditionFormatException(_at(key), 'is missing');
    }
    return map[key];
  }

  /// A string with at least one non-space character.
  String text(String key) {
    final value = _required(key);
    if (value is! String) {
      throw EditionFormatException(_at(key), 'must be a string');
    }
    if (value.trim().isEmpty) {
      throw EditionFormatException(_at(key), 'must not be empty');
    }
    return value;
  }

  /// Like [text], but the value may be null. The field itself is required.
  String? nullableText(String key) {
    if (_required(key) == null) return null;
    return text(key);
  }

  /// A string matching [pattern] exactly.
  String matching(String key, RegExp pattern, String description) {
    final value = text(key);
    if (!pattern.hasMatch(value)) {
      throw EditionFormatException(_at(key), 'must be $description');
    }
    return value;
  }

  /// Like [text], but the field may be absent. Null is not allowed:
  /// optional fields are omitted rather than null.
  String? optionalText(String key, {int? maxLength}) {
    if (!map.containsKey(key)) return null;
    final value = text(key);
    if (maxLength != null && value.runes.length > maxLength) {
      throw EditionFormatException(
        _at(key),
        'must be at most $maxLength characters',
      );
    }
    return value;
  }

  /// Like [matching], but the field may be absent. Null is not allowed:
  /// optional fields are omitted rather than null.
  String? optionalMatching(String key, RegExp pattern, String description) {
    if (!map.containsKey(key)) return null;
    return matching(key, pattern, description);
  }

  int integer(String key) {
    final value = _required(key);
    if (value is! int) {
      throw EditionFormatException(_at(key), 'must be a whole number');
    }
    return value;
  }

  bool boolean(String key) {
    final value = _required(key);
    if (value is! bool) {
      throw EditionFormatException(_at(key), 'must be true or false');
    }
    return value;
  }

  /// A string that must equal [expected].
  void constant(String key, Object expected) {
    final value = _required(key);
    if (value != expected) {
      throw EditionFormatException(_at(key), 'must be ${_quote(expected)}');
    }
  }

  CalendarDate date(String key) {
    final date = CalendarDate.tryParse(text(key));
    if (date == null) {
      throw EditionFormatException(_at(key), 'must be a date (YYYY-MM-DD)');
    }
    return date;
  }

  DateTime timestamp(String key) {
    final time = tryParseUtcTimestamp(text(key));
    if (time == null) {
      throw EditionFormatException(
        _at(key),
        'must be a UTC time (YYYY-MM-DDTHH:MM:SSZ)',
      );
    }
    return time;
  }

  T wire<T extends WireValue>(
    String key,
    T? Function(String) fromWire,
    String vocabulary,
  ) {
    final raw = text(key);
    final value = fromWire(raw);
    if (value == null) {
      throw EditionFormatException(
        _at(key),
        '"$raw" is not one of the $vocabulary values',
      );
    }
    return value;
  }

  JsonObjectReader object(String key) =>
      JsonObjectReader(_required(key), _at(key));

  /// A list whose items are read by [item], given each item and its path.
  List<T> list<T>(
    String key,
    T Function(Object? value, String path) item, {
    int? maxLength,
  }) {
    final value = _required(key);
    if (value is! List<Object?>) {
      throw EditionFormatException(_at(key), 'must be a list');
    }
    if (maxLength != null && value.length > maxLength) {
      throw EditionFormatException(
        _at(key),
        'must have at most $maxLength items, found ${value.length}',
      );
    }
    return [
      for (var i = 0; i < value.length; i++) item(value[i], '${_at(key)}[$i]'),
    ];
  }

  static String _quote(Object value) => value is String ? '"$value"' : '$value';
}
