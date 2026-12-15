/// Strict readers for model output. Any surprise is a [FormatException].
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
    throw const FormatException('The answer was not a JSON object');
  }
  return value;
}

/// A non-blank string, trimmed.
String readText(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('$key must be a non-empty string');
  }
  return value.trim();
}

/// A string that may be empty, trimmed.
String readOptionalText(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String) throw FormatException('$key must be a string');
  return value.trim();
}

bool readBool(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! bool) throw FormatException('$key must be true or false');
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
  if (number == null || number < min || number > max) {
    throw FormatException('$key must be a whole number from $min to $max');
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
  if (parsed == null) throw FormatException('$key has an unknown value');
  return parsed;
}

List<Map<String, Object?>> readObjects(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! List<Object?>) throw FormatException('$key must be a list');
  return [
    for (final entry in value)
      if (entry is Map<String, Object?>)
        entry
      else
        throw FormatException('$key must hold objects'),
  ];
}

Map<String, Object?> readObject(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! Map<String, Object?>) {
    throw FormatException('$key must be an object');
  }
  return value;
}
