/// The error raised when edition or envelope JSON breaks the format.
library;

/// A file or value that does not follow edition format version 1.
///
/// [path] names the field, for example `stories[2].cancer_tag`, so the
/// publish job and tests can say exactly what is wrong.
final class EditionFormatException implements Exception {
  const EditionFormatException(this.path, this.message);

  /// Where the problem is: `$` for the whole document, then field names
  /// and list positions.
  final String path;

  /// What is wrong, in plain words.
  final String message;

  @override
  String toString() => 'EditionFormatException at $path: $message';
}
