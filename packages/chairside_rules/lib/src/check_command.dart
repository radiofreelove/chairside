/// The `check` command: try the draft rules on any passage and source by
/// hand, with no API key, database or network. `bin/check.dart` runs it
/// with the real terminal and files; the tests run it with fakes, so it has
/// no `dart:io` and also runs in the browser test run.
library;

import 'findings.dart';
import 'limits.dart';
import 'passage.dart';

/// Exit codes: the passage passes, a rule found something, or the command
/// was used wrongly (unknown option, missing file).
const int checkPasses = 0;
const int checkFound = 1;
const int checkUsageError = 2;

/// What `--help` prints.
const String checkUsage = '''
Check a passage of reader text against its source with Chairside's rules.

Usage:
  dart run bin/check.dart --example
  dart run bin/check.dart --source SOURCE_FILE [--field FIELD] "Passage to check."
  dart run bin/check.dart --source SOURCE_FILE [--field FIELD] < passage.txt

Options:
  --example        Run the worked examples from the wiki's Rules explained page.
  --source FILE    A plain-text file with the source: the title, abstract or
                   notice the passage must be grounded in.
  --field FIELD    Which part of a story the passage is (default
                   why_it_matters): badge, headline, why_it_matters,
                   layer_two_body, study_context or correction_note.
  --help           Show this text.

The passage is the remaining arguments joined by spaces, or standard input
when there are none. Exit status: 0 when the passage passes, 1 when a rule
finds something, 2 for a usage error.''';

/// The fields a passage can be checked as.
const Map<String, DraftField> checkFields = {
  'badge': DraftField.badge,
  'headline': DraftField.headline,
  'why_it_matters': DraftField.whyItMatters,
  'layer_two_body': DraftField.layerTwoBody,
  'study_context': DraftField.studyContext,
  'correction_note': DraftField.correctionNote,
};

/// Runs the command with [args]. [readFile] returns a file's text or null
/// when it cannot be read; [readInput] returns standard input.
int runCheck(
  List<String> args, {
  required String? Function(String path) readFile,
  required String Function() readInput,
  required StringSink out,
  required StringSink err,
}) {
  String? sourcePath;
  var field = DraftField.whyItMatters;
  var example = false;
  final words = <String>[];

  int usage(String message) {
    err
      ..writeln(message)
      ..writeln('Run with --help for usage.');
    return checkUsageError;
  }

  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    switch (arg) {
      case '--help' || '-h':
        out.writeln(checkUsage);
        return checkPasses;
      case '--example':
        example = true;
      case '--source' || '--field':
        if (i + 1 >= args.length) return usage('$arg needs a value.');
        final value = args[++i];
        if (arg == '--source') {
          sourcePath = value;
        } else {
          final chosen = checkFields[value];
          if (chosen == null) {
            return usage(
              'Unknown field "$value". Use one of: '
              '${checkFields.keys.join(', ')}.',
            );
          }
          field = chosen;
        }
      case '--':
        words.addAll(args.skip(i + 1));
        i = args.length;
      default:
        if (arg.startsWith('--')) return usage('Unknown option $arg.');
        words.add(arg);
    }
  }

  if (example) {
    if (sourcePath != null || words.isNotEmpty) {
      return usage('--example takes no source or passage.');
    }
    _runExamples(out);
    return checkPasses;
  }

  final path = sourcePath;
  if (path == null) return usage('Give a source with --source FILE.');
  final source = readFile(path);
  if (source == null) return usage('Cannot read the source file $path.');
  if (source.trim().isEmpty) return usage('The source file $path is empty.');

  final passage = (words.isEmpty ? readInput() : words.join(' ')).trim();
  if (passage.isEmpty) return usage('Give a passage to check.');

  final findings = checkPassage(passage, source, field: field);
  out.writeln('Checked as ${field.wire} against $path.');
  _report(out, findings);
  return findings.isEmpty ? checkPasses : checkFound;
}

void _runExamples(StringSink out) {
  out
    ..writeln('Source (invented, describes no real study):')
    ..writeln('  $exampleSource')
    ..writeln()
    ..writeln('Each sentence is checked as the first layer of a story.');
  for (final sentence in exampleSentences) {
    out
      ..writeln()
      ..writeln('"$sentence"');
    _report(out, checkPassage(sentence, exampleSource), indent: '  ');
  }
}

void _report(StringSink out, List<Finding> findings, {String indent = ''}) {
  if (findings.isEmpty) {
    out.writeln('${indent}Passes every rule.');
    return;
  }
  out.writeln(
    '${indent}Refused by ${findings.length} '
    '${findings.length == 1 ? 'finding' : 'findings'}:',
  );
  for (final finding in findings) {
    out.writeln('$indent  ${finding.rule.id}: ${finding.message}');
  }
}
