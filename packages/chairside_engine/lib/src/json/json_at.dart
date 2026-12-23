/// The value at [path] inside decoded [json], or null when it is missing or
/// has another type.
///
/// Steps are parted by dots, and a number picks an item of a list, as in
/// `studies.0.protocolSection`. Answers from other services are read this way,
/// so that a change in their shape is a missing value and never a crash.
T? jsonAt<T extends Object>(Object? json, String path) {
  var value = json;
  for (final step in path.split('.')) {
    if (value is Map<String, Object?>) {
      value = value[step];
    } else if (value is List<Object?>) {
      final index = int.tryParse(step) ?? -1;
      value = index >= 0 && index < value.length ? value[index] : null;
    } else {
      return null;
    }
  }
  return value is T ? value : null;
}

/// The list at [path] inside decoded [json]. It is empty when there is none.
List<Object?> jsonListAt(Object? json, String path) =>
    jsonAt<List<Object?>>(json, path) ?? const [];

/// The texts in the list at [path] inside decoded [json].
List<String> jsonTextsAt(Object? json, String path) => [
  ...jsonListAt(json, path).whereType<String>(),
];
