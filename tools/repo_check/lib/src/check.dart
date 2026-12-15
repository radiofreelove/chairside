import 'repo.dart';

/// One problem found by a check.
final class Finding {
  const Finding(this.check, this.path, this.message, {this.line});

  /// Name of the check that raised it.
  final String check;

  /// Path relative to the repository root, with forward slashes.
  final String path;

  /// One-based line number, when the problem is on a line.
  final int? line;

  final String message;

  /// Plain text form, for example `[secrets] docs/a.md:3: Google API key`.
  String format() => '[$check] $path${line == null ? '' : ':$line'}: $message';

  /// GitHub Actions annotation form.
  String formatAnnotation() {
    final location = line == null ? 'file=$path' : 'file=$path,line=$line';
    return '::error $location,title=repo_check $check::$message';
  }

  @override
  String toString() => format();
}

/// A repository rule.
abstract interface class Check {
  /// Short name used in output and with `--only`.
  String get name;

  /// One line saying what the check enforces.
  String get description;

  List<Finding> run(Repo repo);
}

/// Line number (one-based) of [offset] in [text].
int lineOf(String text, int offset) {
  var line = 1;
  for (var i = 0; i < offset && i < text.length; i++) {
    if (text.codeUnitAt(i) == 0x0A) {
      line++;
    }
  }
  return line;
}
