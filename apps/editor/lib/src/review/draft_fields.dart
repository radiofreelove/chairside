/// The draft's editable fields, each with its limits, its numbers and
/// comparisons linked to the source, and the rules it breaks right now.
library;

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';
import 'package:material_ui/material_ui.dart';

import '../desk/models.dart';
import '../ui/format.dart';
import '../ui/theme.dart';
import 'live_check.dart';
import 'marks.dart';

/// A text controller that marks numbers, endpoints and comparisons as the
/// editor types: underlined when the source has them, shaded when it does
/// not.
final class MarkingController extends TextEditingController {
  MarkingController({required String text, required this.source})
    : super(text: text);

  /// What the source holds. Null when the source text is gone.
  final SourceFacts? source;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    required bool withComposing,
    TextStyle? style,
  }) {
    final facts = source;
    if (facts == null || (withComposing && value.isComposingRangeValid)) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final scheme = Theme.of(context).colorScheme;
    final found = TextStyle(
      decoration: TextDecoration.underline,
      decorationColor: scheme.primary,
      decorationThickness: 2,
    );
    final missing = TextStyle(
      backgroundColor: scheme.secondary.withValues(alpha: 0.18),
      decoration: TextDecoration.underline,
      decorationStyle: TextDecorationStyle.dashed,
      decorationColor: scheme.secondary,
    );
    final spans = <TextSpan>[];
    var at = 0;
    for (final mark in inlineMarks(marksIn(text, facts))) {
      spans
        ..add(TextSpan(text: text.substring(at, mark.start)))
        ..add(
          TextSpan(
            text: text.substring(mark.start, mark.end),
            style: mark.found ? found : missing,
          ),
        );
      at = mark.end;
    }
    spans.add(TextSpan(text: text.substring(at)));
    return TextSpan(style: style, children: spans);
  }
}

/// One reader-facing field.
class FieldEditor extends StatelessWidget {
  const FieldEditor({
    required this.field,
    required this.controller,
    required this.enabled,
    required this.findings,
    required this.claims,
    required this.onFocus,
    super.key,
  });

  final DraftField field;
  final MarkingController controller;
  final bool enabled;

  /// The rules this field breaks with its current text.
  final List<Finding> findings;

  /// Fact-check claims about this field.
  final List<CheckedClaimView> claims;
  final ValueChanged<SourceFocus> onFocus;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final facts = controller.source;
    final marks = facts == null
        ? const <TextMark>[]
        : marksIn(controller.text, facts);
    final over = overLimit(field, controller.text);
    final label = fieldLabel(field.wire);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(label, style: theme.textTheme.labelLarge),
                ),
              ),
              Text(
                countLabel(field, controller.text),
                style: monoStyle(context)
                    .copyWith(color: over ? findingRed : null),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: controller,
            enabled: enabled,
            minLines: field == DraftField.headline || field == DraftField.badge
                ? 1
                : 3,
            maxLines: null,
            style: field == DraftField.headline
                ? headlineStyle(context, size: 18)
                : null,
            decoration: InputDecoration(
              hintText: label,
              errorText: findings.isEmpty
                  ? null
                  : '${findings.length} rule finding'
                        '${findings.length == 1 ? '' : 's'}',
            ),
          ),
          if (marks.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final mark in marks)
                  _MarkChip(mark: mark, onFocus: onFocus),
              ],
            ),
          ],
          for (final finding in findings) _FindingLine(finding: finding),
          for (final claim in claims) ClaimLine(claim: claim, onFocus: onFocus),
        ],
      ),
    );
  }
}

class _MarkChip extends StatelessWidget {
  const _MarkChip({required this.mark, required this.onFocus});

  final TextMark mark;
  final ValueChanged<SourceFocus> onFocus;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final kind = switch (mark.kind) {
      MarkKind.number => 'number',
      MarkKind.endpoint => 'endpoint',
      MarkKind.comparator => 'comparison',
    };
    final where = mark.found ? 'in the source' : 'not found in the source';
    return Tooltip(
      message: 'Show where the source has this $kind',
      child: Semantics(
        label: '${mark.text}, $kind, $where',
        excludeSemantics: true,
        button: true,
        onTap: () => onFocus(mark.focus),
        child: ActionChip(
          avatar: Icon(
            mark.found ? Icons.check : Icons.help_outline,
            size: 16,
            color: mark.found ? scheme.primary : scheme.secondary,
          ),
          label: Text(mark.text, style: monoStyle(context)),
          onPressed: () => onFocus(mark.focus),
        ),
      ),
    );
  }
}

class _FindingLine extends StatelessWidget {
  const _FindingLine({required this.finding});

  final Finding finding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.block, size: 16, color: findingRed),
        const SizedBox(width: 6),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: finding.message,
                  style: const TextStyle(color: findingRed),
                ),
                if (finding.excerpt case final excerpt?)
                  TextSpan(text: ': "$excerpt"'),
                TextSpan(
                  text: '  ${finding.rule.id}',
                  style: monoStyle(context),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

/// One fact-check claim.
class ClaimLine extends StatelessWidget {
  const ClaimLine({required this.claim, required this.onFocus, super.key});

  final CheckedClaimView claim;
  final ValueChanged<SourceFocus> onFocus;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final doubt = [
      if (!claim.modelSupported) 'the fact check doubts this claim',
      if (!claim.quoteFound) 'its quote is not in the source',
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            claim.flagged ? Icons.flag_outlined : Icons.fact_check_outlined,
            size: 16,
            color: claim.flagged ? scheme.secondary : scheme.primary,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  claim.flagged
                      ? 'Flagged: ${doubt.join(', and ')}.'
                      : 'Checked against the source.',
                  style: TextStyle(
                    color: claim.flagged ? scheme.secondary : scheme.primary,
                  ),
                ),
                Text('Claim: ${claim.claim}'),
                if (claim.sourceQuote.trim().isNotEmpty)
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      alignment: Alignment.centerLeft,
                    ),
                    onPressed: () => onFocus(QuoteFocus(claim.sourceQuote)),
                    child: Text(
                      'Quote: "${claim.sourceQuote.trim()}"',
                      textAlign: TextAlign.start,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The classification fields: tag, evidence stage, jurisdiction, approval
/// pathway and supportive care.
class ClassificationEditor extends StatelessWidget {
  const ClassificationEditor({
    required this.edit,
    required this.enabled,
    required this.onChanged,
    super.key,
  });

  final DraftEdit edit;
  final bool enabled;
  final ValueChanged<DraftEdit> onChanged;

  Widget _menu<T>(
    String label,
    T value,
    List<T> values,
    String Function(T) name,
    ValueChanged<T> onPick,
  ) => SizedBox(
    width: 240,
    child: DropdownButtonFormField<T>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final v in values)
          DropdownMenuItem<T>(value: v, child: Text(name(v))),
      ],
      onChanged: enabled
          ? (v) {
              if (v != null) onPick(v);
            }
          : null,
    ),
  );

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 12,
    runSpacing: 12,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      _menu<CancerTag>(
        'Topic',
        edit.cancerTag,
        CancerTag.values,
        (v) => v.wire,
        (v) => onChanged(edit.copyWith(cancerTag: v)),
      ),
      _menu<EvidenceStage>(
        'Evidence stage',
        edit.evidenceStage,
        EvidenceStage.values,
        stageWords,
        (v) => onChanged(edit.copyWith(evidenceStage: v)),
      ),
      _menu<Jurisdiction>(
        'Jurisdiction',
        edit.jurisdiction,
        Jurisdiction.values,
        (v) => v.wire,
        (v) => onChanged(edit.copyWith(jurisdiction: v)),
      ),
      _menu<ApprovalPathway>(
        'Approval pathway',
        edit.approvalPathway,
        ApprovalPathway.values,
        (v) => v.wire,
        (v) => onChanged(edit.copyWith(approvalPathway: v)),
      ),
      SizedBox(
        width: 240,
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Supportive care'),
          value: edit.isSupportiveCare,
          onChanged: enabled
              ? (v) => onChanged(edit.copyWith(isSupportiveCare: v))
              : null,
        ),
      ),
    ],
  );
}

/// Controllers for one glossary entry.
final class GlossaryRow {
  GlossaryRow(GlossaryEntry? entry)
    : term = TextEditingController(text: entry?.term ?? ''),
      definition = TextEditingController(text: entry?.definition ?? '');

  final TextEditingController term;
  final TextEditingController definition;

  GlossaryEntry get entry =>
      GlossaryEntry(term: term.text, definition: definition.text);

  void dispose() {
    term.dispose();
    definition.dispose();
  }
}

class GlossaryEditor extends StatelessWidget {
  const GlossaryEditor({
    required this.rows,
    required this.enabled,
    required this.findings,
    required this.onAdd,
    required this.onRemove,
    super.key,
  });

  final List<GlossaryRow> rows;
  final bool enabled;
  final List<Finding> findings;
  final VoidCallback onAdd;
  final ValueChanged<int> onRemove;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: Text('Glossary', style: Theme.of(context).textTheme.labelLarge),
      ),
      const SizedBox(height: 6),
      for (var i = 0; i < rows.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 180,
                child: TextField(
                  controller: rows[i].term,
                  enabled: enabled,
                  decoration: const InputDecoration(labelText: 'Term'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: rows[i].definition,
                  enabled: enabled,
                  maxLines: null,
                  decoration: const InputDecoration(labelText: 'Definition'),
                ),
              ),
              IconButton(
                tooltip: 'Remove this glossary entry',
                onPressed: enabled ? () => onRemove(i) : null,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ),
      for (final finding in findings) _FindingLine(finding: finding),
      TextButton.icon(
        onPressed: enabled ? onAdd : null,
        icon: const Icon(Icons.add),
        label: const Text('Add a glossary entry'),
      ),
    ],
  );
}
