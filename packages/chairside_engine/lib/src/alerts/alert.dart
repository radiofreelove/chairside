import 'package:chairside_core/chairside_core.dart';
import 'package:meta/meta.dart';

/// The labels that tell the owner what an issue is about.
enum AlertLabel {
  /// The month passed the warning line.
  spendWarning('spend-warning', 'fbca04', 'Gemini passed the warning line'),

  /// The month reached the hard stop.
  spendHalted('spend-halted', 'd93f0b', 'Gemini calls are stopped'),

  /// The pipeline is not well.
  pipelineHealth('pipeline-health', 'd93f0b', 'The daily run needs a look'),

  /// An FDA notice did not pass every check.
  tier1Quarantine('tier1-quarantine', 'fbca04', 'An FDA notice was held back'),

  /// A person has to read a notice about a live story.
  needsHumanReview('needs-human-review', 'd93f0b', 'A person has to decide'),

  /// A story was taken down.
  retractionExecuted(
    'P0-retraction-executed',
    'b60205',
    'A story was taken down by itself',
  );

  const AlertLabel(this.wire, this.color, this.description);

  /// The label on GitHub.
  final String wire;

  /// The color of the label.
  final String color;

  /// What the label means.
  final String description;
}

/// Ways in which the pipeline can be unwell.
enum PipelineProblem {
  /// Two runs in a row failed.
  repeatedFailure(
    'The daily run failed twice in a row',
    'The last good edition is still live. Read the log of the newest run.',
  ),

  /// Two answers in a row from Gemini were no use.
  geminiAnswers(
    'Gemini failed twice in a row',
    'The stage stopped by itself. Check whether the model or the key changed.',
  ),

  /// Two answers in a row from the auditors were no use.
  auditorAnswers(
    'The auditors failed twice in a row',
    'The stage stopped by itself. Check whether Cloudflare retired a model.',
  ),

  /// Workers AI reached the soft stop.
  neuronSoftStop(
    'Workers AI reached the daily soft stop',
    'No more audits run today. Look for repeated calls in the neuron ledger.',
  ),

  /// The daily run has not worked for days.
  staleDaily(
    'No daily run has worked for two days',
    'The last good edition is still live. Check whether GitHub paused the '
        'schedule, and read the log of the newest run.',
  ),

  /// The weekly sweep has not worked for two weeks.
  staleSweep(
    'No retraction sweep has worked for two weeks',
    'A retraction could go unnoticed. Start the retraction sweep by hand.',
  ),

  /// The live edition did not match the signed one.
  readBackFailed(
    'The live edition could not be confirmed',
    'The upload was sent, but the live file did not match in time. The next '
        'run looks again and sends the edition once more if it is missing.',
  );

  const PipelineProblem(this.title, this.advice);

  /// The title of the issue.
  final String title;

  /// What to look at.
  final String advice;
}

/// The names of [notices] in one order, as the owner writes them back.
String namesOfNotices(Set<IntegritySignal> notices) =>
    _inOrder(notices).map((notice) => notice.name).join(', ');

Iterable<IntegritySignal> _inOrder(Set<IntegritySignal> notices) =>
    IntegritySignal.values.where(notices.contains);

/// Something the owner should know.
///
/// Every alert is built from public facts by one of the named constructors.
/// None of them takes free text, so words from a source or an unpublished
/// draft cannot end up in a public issue.
@immutable
final class Alert {
  const Alert._({
    required this.label,
    required this.title,
    required this.body,
    this.canRepeat = false,
  });

  /// The month's cost passed the warning line.
  factory Alert.spendWarning({
    required String month,
    required int spentMicroUsd,
    required SpendCaps caps,
  }) => Alert._(
    label: AlertLabel.spendWarning,
    title:
        'Gemini spending passed ${_dollars(caps.warnMonthMicroUsd)} in $month',
    body: _body(
      'Gemini has cost more than the warning line this month.',
      _spendFacts(month, spentMicroUsd, caps),
      'Run the spend report to see which days cost most. Calls stop by '
          'themselves at the hard stop.',
    ),
  );

  /// The month's cost reached the hard stop.
  factory Alert.spendHalted({
    required String month,
    required int spentMicroUsd,
    required SpendCaps caps,
  }) => Alert._(
    label: AlertLabel.spendHalted,
    title: 'Gemini calls are stopped for $month',
    body: _body(
      'The next call could pass the monthly cap, so no more are sent. The '
          'last good edition stays live.',
      _spendFacts(month, spentMicroUsd, caps),
      'Run the spend report. Calls start again next month.',
    ),
  );

  /// The pipeline is unwell.
  factory Alert.pipelineHealth(PipelineProblem problem) => Alert._(
    label: AlertLabel.pipelineHealth,
    title: problem.title,
    body: '${problem.title}.\n\n${problem.advice}',
    canRepeat: true,
  );

  /// The FDA notice at [url] did not pass every check.
  ///
  /// Without [rules], it was a model that gave no usable answer about it.
  factory Alert.tier1Quarantine({
    required String url,
    required Set<RuleId> rules,
  }) => Alert._(
    label: AlertLabel.tier1Quarantine,
    title: 'FDA notice held back: $url',
    body: _body(
      'An FDA notice did not pass every check, so no story was published '
          'about it.',
      {
        'Notice': url,
        'Failed checks': rules.isEmpty
            ? 'no usable answer from a model'
            : [for (final rule in rules) rule.name].join(', '),
      },
      'Read the notice. Nothing has to be done. The story stays unpublished.',
    ),
  );

  /// Somebody published [notices] about the study behind a live [story].
  factory Alert.needsHumanReview({
    required Story story,
    required Set<IntegritySignal> notices,
  }) => Alert._(
    label: AlertLabel.needsHumanReview,
    // With the notices in the title, one that comes later opens another issue.
    title: 'Read a notice about story ${story.id}: ${_inWords(notices)}',
    body: _body(
      'A journal or registry published something about the study behind a '
          'live story. The story is still live.',
      {'Story': story.id, 'Notice': _inWords(notices), ..._studyLinks(story)},
      'Read the notice. Then run the editorial override workflow with this '
          'story id. Choose correct or retract with a note for readers. Or '
          'choose dismiss-flag and write what you read in the note: '
          '${namesOfNotices(notices)}',
    ),
    // Notices that a person dismissed are not reported again. So another
    // report is about a new notice, or about one that nobody decided on.
    canRepeat: true,
  );

  /// The [story] was retracted because its paper is no longer valid.
  factory Alert.retractionExecuted({
    required Story story,
    required RetractionStatus status,
  }) => Alert._(
    label: AlertLabel.retractionExecuted,
    title: 'Took down story ${story.id}',
    body: _body(
      'The study behind a story is no longer valid, so Chairside retracted '
          'the story.',
      {
        'Story': story.id,
        'Reason': 'the paper was ${status.wire}',
        ..._studyLinks(story),
      },
      'Read the notice and check the wording on the corrections page.',
    ),
  );

  /// The label of the issue.
  final AlertLabel label;

  /// The title. An alert with the same title is the same alert.
  final String title;

  /// The text of the issue.
  final String body;

  /// Whether the same thing may be reported again after its issue was closed.
  final bool canRepeat;

  static String _inWords(Set<IntegritySignal> notices) =>
      _inOrder(notices).map((notice) => notice.description).join(', ');

  static String _dollars(int microUsd) {
    final text = formatMicroUsd(microUsd);
    return text.endsWith('0000') ? text.substring(0, text.length - 4) : text;
  }

  static Map<String, String> _spendFacts(
    String month,
    int spentMicroUsd,
    SpendCaps caps,
  ) => {
    'Spent in $month': formatMicroUsd(spentMicroUsd),
    'Warning line': formatMicroUsd(caps.warnMonthMicroUsd),
    'Hard stop': formatMicroUsd(caps.perMonthMicroUsd),
  };

  static Map<String, String> _studyLinks(Story story) {
    final SourceIdentifiers(:doi, :nct) = story.primarySource.identifiers;
    return {
      if (doi != null) 'Paper': 'https://doi.org/$doi',
      if (nct != null) 'Trial': 'https://clinicaltrials.gov/study/$nct',
      if (doi == null && nct == null) 'Source': story.primarySource.url,
    };
  }

  static String _body(
    String opening,
    Map<String, String> facts,
    String advice,
  ) => [
    opening,
    [for (final MapEntry(key: name, :value) in facts.entries) '- $name: $value']
        .join('\n'),
    advice,
  ].join('\n\n');
}
