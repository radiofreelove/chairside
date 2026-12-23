/// Thrown when edition data breaks the frozen wire format.
///
/// The message names the field and the problem. It never repeats the value,
/// because error text can reach public logs.
final class EditionFormatException implements Exception {
  /// Creates an exception for the field at [path].
  const EditionFormatException(this.path, this.problem);

  /// Where the problem is, such as `stories[1].primary_source.url`.
  final String path;

  /// What is wrong, in plain words.
  final String problem;

  @override
  String toString() => 'Invalid edition data at "$path": $problem.';
}
