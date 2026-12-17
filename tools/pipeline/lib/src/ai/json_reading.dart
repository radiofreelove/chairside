/// Strict readers for model output. Any surprise is a [FormatException].
///
/// Each error names what the answer held instead, such as "but it is a
/// list", so a failure stored on the desk shows what came back. Values are
/// never quoted: only their kind.
library;

import 'dart:convert';

/// Decodes [text] as one JSON object.
Map<String, Object?> decodeObject(String text) {
  final Object? value;
  try {
    value = json.decode(text);
  } on FormatException {
    throw const FormatException('The answer was not JSON');
  }
  if (value is! Map<String, Object?>) {
    throw FormatException(
      'The answer was not a JSON object, but ${_kind(value)}',
    );
  }
  return value;
}

/// What [key] holds in [json], for an error message.
String _found(Map<String, Object?> json, String key) {
  if (!json.containsKey(key)) return 'the answer has no $key';
  return 'it is ${_kind(json[key])}';
}

String _kind(Object? value) => switch (value) {
  null => 'null',
  final String text when text.trim().isEmpty => 'blank',
  String() => 'a string',
  bool() => 'true or false',
  int() || double() => 'a number',
  List<Object?>() => 'a list',
  Map<String, Object?>() => 'an object',
  _ => 'an unknown value',
};

/// A non-blank string, trimmed.
String readText(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException(
      '$key must be a non-empty string, but ${_found(json, key)}',
    );
  }
  return value.trim();
}

/// A string that may be empty, trimmed.
String readOptionalText(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String) {
    throw FormatException('$key must be a string, but ${_found(json, key)}');
  }
  return value.trim();
}

bool readBool(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! bool) {
    throw FormatException(
      '$key must be true or false, but ${_found(json, key)}',
    );
  }
  return value;
}

/// A whole number from [min] to [max].
int readInt(Map<String, Object?> json, String key, int min, int max) {
  final value = json[key];
  final number = switch (value) {
    final int n => n,
    final double d when d == d.roundToDouble() => d.toInt(),
    _ => null,
  };
  if (number == null) {
    throw FormatException(
      '$key must be a whole number from $min to $max, '
      'but ${_found(json, key)}',
    );
  }
  if (number < min || number > max) {
    throw FormatException(
      '$key must be a whole number from $min to $max, but it is $number',
    );
  }
  return number;
}

/// A value from a fixed vocabulary.
T readEnum<T>(
  Map<String, Object?> json,
  String key,
  T? Function(String) fromWire,
) {
  final value = json[key];
  final parsed = value is String ? fromWire(value) : null;
  if (parsed == null) {
    throw FormatException(
      value is String
          ? '$key has an unknown value'
          : '$key has an unknown value, because ${_found(json, key)}',
    );
  }
  return parsed;
}

List<Map<String, Object?>> readObjects(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! List<Object?>) {
    throw FormatException('$key must be a list, but ${_found(json, key)}');
  }
  return [
    for (final entry in value)
      if (entry is Map<String, Object?>)
        entry
      else
        throw FormatException(
          '$key must hold objects, but one is ${_kind(entry)}',
        ),
  ];
}

Map<String, Object?> readObject(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! Map<String, Object?>) {
    throw FormatException('$key must be an object, but ${_found(json, key)}');
  }
  return value;
}

/// The top-level field names of [text], when it is a JSON object, for an
/// error message: at most [limit] names, each cut to 40 characters of
/// letters, digits and underscores. Empty when [text] is not an object.
List<String> answerFields(String text, {int limit = 12}) {
  final Object? value;
  try {
    value = json.decode(text);
  } on FormatException {
    return const [];
  }
  if (value is! Map<String, Object?>) return const [];
  final names = <String>[];
  for (final key in value.keys) {
    if (names.length == limit) {
      names.add('and ${value.length - limit} more');
      break;
    }
    final clean = key.replaceAll(RegExp('[^A-Za-z0-9_]'), '');
    if (clean.isEmpty) {
      names.add('?');
    } else {
      names.add(clean.length > 40 ? clean.substring(0, 40) : clean);
    }
  }
  return names;
}
