/// Makes [text] safe to print in a log that anyone can read.
///
/// The result is one line with no control or invisible characters and with
/// every one of [secrets] hidden. It cannot start a GitHub Actions command,
/// even when the text came from another website. Text over [maxLength]
/// characters is cut.
String publicText(
  String text, {
  Iterable<String> secrets = const [],
  int maxLength = 200,
}) {
  var result = text;
  for (final secret in secrets) {
    if (secret.trim().isNotEmpty) {
      result = result.replaceAll(secret, '[hidden]');
    }
  }
  result = result
      .replaceAll(_hiddenMarks, '')
      .replaceAll(_invisible, ' ')
      .replaceAll(_spaces, ' ')
      .replaceAllMapped(
        _workflowCommand,
        (match) => match[0]!.split('').join(' '),
      )
      .trim();
  final characters = result.runes;
  if (characters.length <= maxLength) return result;
  return '${String.fromCharCodes(characters.take(maxLength - 3))}...';
}

final _hiddenMarks = RegExp(
  r'[\u034f\u115f\u1160\u180b-\u180e\u3164\ufe00-\ufe0f\uffa0]|'
  r'[\u{e0100}-\u{e01ef}]',
  unicode: true,
);
final _invisible = RegExp(r'\p{C}', unicode: true);
final _spaces = RegExp(r'\s+');
final _workflowCommand = RegExp(r'::+|##+\[');
