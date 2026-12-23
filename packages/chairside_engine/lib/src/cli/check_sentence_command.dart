import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:path/path.dart' as p;

import 'engine_command.dart';

/// Checks one sentence against its source, with no network and no key.
final class CheckSentenceCommand extends EngineCommand {
  /// Creates the command.
  CheckSentenceCommand(super.context) {
    argParser
      ..addFlag(
        'example',
        negatable: false,
        help: 'Show the rules at work on an invented study.',
      )
      ..addOption('sentence', help: 'The sentence to check.')
      ..addOption('source-text', help: 'The public text it is based on.')
      ..addOption('source-file', help: 'A file that holds that text.');
  }

  static const _exampleSource =
      'In this randomized trial, 612 adults with colon cancer took '
      'zelvorafine or a placebo after surgery. Disease-free survival at 3 '
      'years was 81% with zelvorafine and 74% with placebo (hazard ratio, '
      '0.70; P=0.01). Overall survival data were immature.';

  /// Sentences about the invented study, with the rule that each one breaks.
  static const _examples = <(String, RuleId?)>[
    (
      'After 3 years, 81% of people who took zelvorafine were alive and free '
          'of cancer, compared with 74% of people who took a placebo.',
      null,
    ),
    (
      'After 3 years, 84% of people who took zelvorafine were free of cancer.',
      RuleId.numberNotInSource,
    ),
    (
      'After 3 years, 81% of people who took zelvorafine were still alive.',
      RuleId.endpointMismatch,
    ),
    ('People lived longer with zelvorafine.', RuleId.survivalClaimUnsupported),
    (
      'Zelvorafine lowered the risk that the cancer came back by 30%.',
      RuleId.absoluteMeasureMissing,
    ),
    ('Zelvorafine helped 30% of people.', RuleId.hrComplementFraming),
    (
      'Zelvorafine worked better than chemotherapy.',
      RuleId.comparatorNotInSource,
    ),
    ('Zelvorafine is a breakthrough.', RuleId.hypeBreakthrough),
  ];

  @override
  String get name => 'check-sentence';

  @override
  String get description =>
      'Check one sentence against its source. Needs no network and no key.';

  @override
  Future<int> run() async {
    final options = argResults!;
    final sentence = options.option('sentence')?.trim() ?? '';
    if (options.flag('example')) {
      if (sentence.isNotEmpty) {
        usageException('Use --example without a sentence of your own.');
      }
      return _showExamples();
    }
    if (sentence.isEmpty) usageException('Give a --sentence, or --example.');
    return _check(sentence, _source()) ? 0 : 1;
  }

  String _source() {
    final text = argResults!.option('source-text')?.trim() ?? '';
    final path = argResults!.option('source-file');
    if (text.isEmpty == (path == null)) {
      usageException('Give either --source-text or --source-file.');
    }
    if (path == null) return text;
    final file = File(p.join(context.root.path, path));
    if (!file.existsSync()) usageException('There is no file at $path.');
    return file.readAsStringSync();
  }

  int _showExamples() {
    context.out
      ..writeln('This study is invented. No such medicine exists.\n')
      ..writeln('$_exampleSource\n');
    var isAsExpected = true;
    for (final (sentence, rule) in _examples) {
      final broken = _rulesBrokenBy(sentence, _exampleSource);
      _check(sentence, _exampleSource);
      final isRight = rule == null ? broken.isEmpty : broken.contains(rule);
      if (!isRight) {
        isAsExpected = false;
        context.err.writeln(
          'This example should ${rule == null ? 'pass' : 'break ${rule.name}'}.',
        );
      }
    }
    return isAsExpected ? 0 : 1;
  }

  static Set<RuleId> _rulesBrokenBy(String sentence, String source) => {
    for (final finding in _findings(sentence, source)) finding.rule,
  };

  /// Prints what the rules say and returns whether they allow [sentence].
  bool _check(String sentence, String source) {
    final findings = _findings(sentence, source);
    context.out.writeln(
      '${findings.isEmpty ? 'Allowed' : 'Refused'}: $sentence',
    );
    for (final Finding(:rule, :message) in findings) {
      context.out.writeln('  ${rule.name}: $message');
    }
    return findings.isEmpty;
  }

  static List<Finding> _findings(String sentence, String source) =>
      checkSentence(
        sentence,
        SourceRecord(
          sourceId: 'typed_in',
          authority: SourceAuthority.peerReviewedJournal,
          title: '',
          text: source,
          url: AppLinks.site,
          publishedOn: CalendarDate.parse('2027-01-01'),
          identifiers: const SourceIdentifiers(),
        ),
      );
}
