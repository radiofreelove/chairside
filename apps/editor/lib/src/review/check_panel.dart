/// The gate and scores for the draft as it stands, beside what the desk
/// stored.
library;

import 'package:chairside_rules/chairside_rules.dart';
import 'package:material_ui/material_ui.dart';

import '../desk/models.dart';
import '../ui/chips.dart';
import '../ui/theme.dart';
import 'live_check.dart';

class CheckPanel extends StatelessWidget {
  const CheckPanel({
    required this.draft,
    required this.live,
    required this.edited,
    super.key,
  });

  final DraftDetail draft;

  /// The rules on the text as it stands. Null when the source is purged.
  final StoryAssessment? live;

  /// Whether the text differs from what the desk stored.
  final bool edited;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = live;
    final passes = now?.passes ?? draft.summary.gatePasses;
    final reasons = now?.gate.reasons ?? draft.gateReasons;
    final storyFindings = [
      for (final f in now?.findings ?? const <Finding>[])
        if (!_fieldsShownInline.contains(f.field)) f,
    ];
    final storedFindings = now == null
        ? draft.findings
        : const <StoredFinding>[];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      edited ? 'Checks on your edits' : 'Checks',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ),
                GateTag(passes: passes),
              ],
            ),
            const SizedBox(height: 8),
            if (now == null)
              const Text(
                'The source text is gone, so the rules cannot run again. '
                'These are the results stored when the draft was written.',
              ),
            _scores(context, now),
            if (reasons.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final reason in reasons)
                Text(
                  'Blocks approval: $reason',
                  style: const TextStyle(color: findingRed),
                ),
            ],
            for (final finding in storyFindings)
              Text(
                '${fieldLabel(finding.field)}: ${finding.message}  '
                '(${finding.rule.id})',
                style: const TextStyle(color: findingRed),
              ),
            for (final finding in storedFindings)
              Text(
                '${fieldLabel(finding.field)}: ${finding.message}  '
                '(${finding.rule})',
                style: const TextStyle(color: findingRed),
              ),
            if (edited && now != null && now.passes != draft.summary.gatePasses)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  now.passes
                      ? 'Your edits make this draft pass. Save them to '
                            'approve it.'
                      : 'The stored draft passed; your edits make it fail.',
                ),
              ),
          ],
        ),
      ),
    );
  }

  static const _fieldsShownInline = {
    'badge',
    'headline',
    'why_it_matters',
    'layer_two_body',
    'study_context',
    'glossary.term',
    'glossary.definition',
  };

  Widget _scores(BuildContext context, StoryAssessment? now) {
    final code = now?.codeScores ?? draft.codeScores;
    final model = draft.modelScores;
    final last = now?.finalScores ?? draft.finalScores;
    final mono = monoStyle(context, size: 13);
    TableRow row(String name, int Function(Subscores) pick, int? minimum) =>
        TableRow(
          children: [
            Text(name),
            Text('${pick(code)}', style: mono),
            Text(model == null ? '-' : '${pick(model)}', style: mono),
            Text(
              '${pick(last)}${minimum == null ? '' : ' (min $minimum)'}',
              style: mono.copyWith(
                color: minimum != null && pick(last) < minimum
                    ? findingRed
                    : null,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        );
    return Table(
      columnWidths: const {0: FlexColumnWidth(2)},
      children: [
        TableRow(
          children: [
            const Text(''),
            Text('Code', style: mono),
            Text('Model', style: mono),
            Text('Final', style: mono),
          ],
        ),
        row('Evidence', (s) => s.evidenceStage, Gate.minEvidenceStage),
        row('Patient relevance', (s) => s.patientRelevance, null),
        row('Clarity', (s) => s.clarity, null),
        row(
          'Constructive hope',
          (s) => s.constructiveHope,
          Gate.minConstructiveHope,
        ),
        row('Composite', (s) => s.composite, Gate.minComposite),
      ],
    );
  }
}
