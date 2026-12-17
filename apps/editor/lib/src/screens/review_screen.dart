/// Reviewing one draft: the source and the draft side by side, the rules
/// running on every keystroke, and the editor's decisions.
library;

import 'dart:async';

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';
import 'package:material_ui/material_ui.dart';

import '../desk/desk.dart';
import '../desk/models.dart';
import '../review/check_panel.dart';
import '../review/draft_fields.dart';
import '../review/live_check.dart';
import '../review/marks.dart';
import '../review/source_pane.dart';
import '../ui/chips.dart';
import '../ui/dialogs.dart';
import '../ui/format.dart';
import '../ui/loader.dart';
import '../ui/scope.dart';
import '../ui/theme.dart';

class ReviewScreen extends StatelessWidget {
  const ReviewScreen({required this.draftId, super.key});

  final String draftId;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Review')),
    body: DeskLoader<ReviewBundle>(
      load: (desk) => desk.review(draftId),
      builder: (context, bundle, reload) => ReviewBody(
        key: ValueKey(bundle.draft.updatedAt.value),
        bundle: bundle,
        reload: reload,
      ),
    ),
  );
}

class ReviewBody extends StatefulWidget {
  const ReviewBody({required this.bundle, required this.reload, super.key});

  final ReviewBundle bundle;
  final VoidCallback reload;

  @override
  State<ReviewBody> createState() => _ReviewBodyState();
}

class _ReviewBodyState extends State<ReviewBody>
    with SingleTickerProviderStateMixin {
  late DraftEdit _classification;
  late final SourceFacts? _facts;
  late final Map<DraftField, MarkingController> _fields;
  final List<GlossaryRow> _glossary = [];
  late final TextEditingController _correction;
  late final TabController _tabs = TabController(
    length: 2,
    initialIndex: 1,
    vsync: this,
  );
  StoryAssessment? _live;
  SourceFocus? _focus;
  bool _narrow = false;
  bool _correcting = false;
  bool _working = false;
  Timer? _debounce;

  DraftDetail get _draft => widget.bundle.draft;
  DraftSummary get _summary => _draft.summary;

  @override
  void initState() {
    super.initState();
    final stored = _draft.stored;
    _classification = stored;
    final record = _draft.candidate.sourceRecord;
    _facts = record == null ? null : SourceFacts.of(record.groundingText);
    _fields = {
      for (final field in DraftField.storyText)
        field: MarkingController(text: _storedText(field), source: _facts)
          ..addListener(_changed),
    };
    for (final entry in stored.glossary) {
      _addGlossaryRow(entry);
    }
    _correction = TextEditingController(text: stored.correctionNote ?? '')
      ..addListener(_changed);
    _live = assessEdit(_draft, _current);
  }

  String _storedText(DraftField field) => switch (field) {
    DraftField.badge => _summary.badge,
    DraftField.headline => _summary.headline,
    DraftField.whyItMatters => _draft.whyItMatters,
    DraftField.layerTwoBody => _draft.layerTwoBody,
    DraftField.studyContext => _draft.studyContext,
    _ => '',
  };

  void _addGlossaryRow(GlossaryEntry? entry) {
    final row = GlossaryRow(entry);
    row.term.addListener(_changed);
    row.definition.addListener(_changed);
    _glossary.add(row);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _tabs.dispose();
    for (final controller in _fields.values) {
      controller.dispose();
    }
    for (final row in _glossary) {
      row.dispose();
    }
    _correction.dispose();
    super.dispose();
  }

  /// The draft as the editor has it now.
  DraftEdit get _current {
    final note = _correction.text.trim();
    return DraftEdit(
      cancerTag: _classification.cancerTag,
      evidenceStage: _classification.evidenceStage,
      jurisdiction: _classification.jurisdiction,
      approvalPathway: _classification.approvalPathway,
      isSupportiveCare: _classification.isSupportiveCare,
      badge: _fields[DraftField.badge]!.text,
      headline: _fields[DraftField.headline]!.text,
      whyItMatters: _fields[DraftField.whyItMatters]!.text,
      layerTwoBody: _fields[DraftField.layerTwoBody]!.text,
      studyContext: _fields[DraftField.studyContext]!.text,
      glossary: [for (final row in _glossary) row.entry],
      correctionNote: _correcting
          ? (note.isEmpty ? null : note)
          : _draft.stored.correctionNote,
    );
  }

  bool get _edited => !_current.sameTextAs(_draft.stored);

  bool get _canEdit =>
      _summary.status == EditorialStatus.needsReview ||
      _summary.status == EditorialStatus.held ||
      _correcting;

  void _changed() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 150), () {
      if (!mounted) return;
      setState(() => _live = assessEdit(_draft, _current));
    });
  }

  void _classify(DraftEdit edit) {
    setState(() => _classification = edit);
    _changed();
  }

  StoryAssessment? _assessNow() {
    _debounce?.cancel();
    final live = assessEdit(_draft, _current);
    setState(() => _live = live);
    return live;
  }

  void _resetEdits() {
    final stored = _draft.stored;
    for (final MapEntry(key: field, value: controller) in _fields.entries) {
      controller.text = _storedText(field);
    }
    for (final row in _glossary) {
      row.dispose();
    }
    _glossary.clear();
    for (final entry in stored.glossary) {
      _addGlossaryRow(entry);
    }
    _correction.text = stored.correctionNote ?? '';
    _debounce?.cancel();
    setState(() {
      _classification = stored;
      _correcting = false;
      _live = assessEdit(_draft, _current);
    });
  }

  Future<void> _act(
    Future<void> Function(EditorDesk desk) change,
    String done,
  ) async {
    if (_working) return;
    setState(() => _working = true);
    var ok = false;
    try {
      ok = await runDeskChange(context, change, done: done);
    } finally {
      if (mounted) setState(() => _working = false);
    }
    if (ok && mounted) widget.reload();
  }

  Future<void> _transition(DraftAction action) async {
    String? reason;
    if (action.needsReason) {
      reason = await askForText(
        context,
        title: switch (action) {
          DraftAction.reject => 'Reject this draft',
          DraftAction.retract => 'Retract this story',
          _ => 'Clear the retraction flag',
        },
        label: 'Reason',
        action: action.label,
        explanation: switch (action) {
          DraftAction.reject =>
            'Rejection reasons are kept and used to improve the prompts.',
          DraftAction.retract =>
            'The next edition published lists this story as retracted, and '
                'readers\' apps remove it. Readers who saved it see that it '
                'was retracted.',
          _ =>
            'Say why the source is still sound, for example that the '
                'notice the sweep found is about a different paper.',
        },
        initial: action == DraftAction.retract ? _summary.retractionNote : null,
      );
      if (reason == null) return;
    }
    if (!mounted) return;
    await _act(
      (desk) =>
          desk.transition(_draft.id, _draft.updatedAt, action, reason: reason),
      switch (action) {
        DraftAction.approve =>
          'Approved. It can go into an edition from the Edition tab.',
        DraftAction.retract =>
          'Retracted. Queue an edition so readers get the retraction.',
        _ => '${action.label}: done.',
      },
    );
  }

  Future<void> _save() async {
    final live = _assessNow();
    if (live == null) return;
    final edit = _current;
    await _act(
      (desk) =>
          desk.edit(_draft.id, _draft.updatedAt, edit, live.toCheckJson()),
      live.passes
          ? 'Saved. The draft passes the gate.'
          : 'Saved. The draft still fails the gate.',
    );
  }

  Future<void> _redraft() async {
    final note = await askForText(
      context,
      title: 'Ask for a new draft',
      label: 'What should the new draft change?',
      action: 'Send back',
      explanation:
          'This draft is rejected with your note as the reason. The next '
          'nightly run writes a new draft from the same source with your '
          'note in the prompt, under the usual daily limits and spend guard. '
          'It is checked against the source like every draft.',
    );
    if (note == null || !mounted) return;
    await _act(
      (desk) => desk.requestRedraft(_draft.id, _draft.updatedAt, note),
      'Sent back. A new draft arrives after the next nightly run.',
    );
  }

  Future<void> _publishCorrection() async {
    final note = _correction.text.trim();
    if (note.isEmpty || validateCorrectionNote(note).isNotEmpty) return;
    final edited = _edited;
    final live = edited ? _assessNow() : _live;
    if (edited && (live == null || !live.passes)) return;
    final edit = edited ? _current : null;
    final date = _summary.editionDate;
    final sure = await confirm(
      context,
      title: 'Save this correction',
      action: 'Save the correction',
      body: Text(
        'Readers see the note "$note"'
        '${edited ? ' and the changed text' : ''} once the edition '
        '${date == null ? 'holding this story' : 'dated $date'} is queued '
        'and published again from the Edition tab.',
      ),
    );
    if (!sure || !mounted) return;
    await _act(
      (desk) => desk.correct(
        _draft.id,
        _draft.updatedAt,
        note,
        text: edit,
        check: edited ? live!.toCheckJson() : null,
      ),
      'Correction saved. Queue the edition again to publish it.',
    );
  }

  Future<void> _rate(int rating, String? notes) => _act(
    (desk) => desk.rate(_draft.id, rating, notes: notes),
    'Rating saved.',
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final narrow = constraints.maxWidth < 1100;
      _narrow = narrow;
      final source = SourcePane(candidate: _draft.candidate, focus: _focus);
      final draft = Column(
        children: [
          Expanded(child: _draftList(context)),
          _actionBar(context),
        ],
      );
      if (!narrow) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 5, child: source),
            const VerticalDivider(width: 1),
            Expanded(flex: 6, child: draft),
          ],
        );
      }
      return Column(
        children: [
          TabBar(
            controller: _tabs,
            tabs: const [
              Tab(text: 'Source'),
              Tab(text: 'Draft'),
            ],
          ),
          Expanded(
            child: TabBarView(controller: _tabs, children: [source, draft]),
          ),
        ],
      );
    },
  );

  void _setFocus(SourceFocus focus) {
    setState(() => _focus = focus);
    if (_narrow) _tabs.animateTo(0);
  }

  Widget _draftList(BuildContext context) {
    final live = _live;
    final byField = findingsByField(live?.findings ?? const []);
    final claims = _draft.factCheck ?? const <CheckedClaimView>[];
    final storyFields = {for (final f in DraftField.storyText) f.wire};
    final otherClaims = [
      for (final claim in claims)
        if (!storyFields.contains(claim.field)) claim,
    ];
    return ListView(
      key: const ValueKey('draft-column'),
      padding: const EdgeInsets.all(16),
      children: [
        _header(context),
        const SizedBox(height: 12),
        CheckPanel(draft: _draft, live: live, edited: _edited),
        const SizedBox(height: 16),
        ClassificationEditor(
          edit: _classification,
          enabled: _canEdit && !_working,
          onChanged: _classify,
        ),
        const SizedBox(height: 16),
        for (final field in DraftField.storyText)
          FieldEditor(
            field: field,
            controller: _fields[field]!,
            enabled: _canEdit && !_working,
            findings: byField[field.wire] ?? const [],
            claims: [
              for (final claim in claims)
                if (claim.field == field.wire) claim,
            ],
            onFocus: _setFocus,
          ),
        GlossaryEditor(
          rows: _glossary,
          enabled: _canEdit && !_working,
          findings: [
            ...?byField['glossary.term'],
            ...?byField['glossary.definition'],
          ],
          onAdd: () {
            setState(() => _addGlossaryRow(null));
            _changed();
          },
          onRemove: (i) {
            setState(() => _glossary.removeAt(i).dispose());
            _changed();
          },
        ),
        if (_correcting || _summary.correctionNote != null) ...[
          const SizedBox(height: 16),
          _correctionField(context, byField['correction_note'] ?? const []),
        ],
        if (otherClaims.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Other fact check claims',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          for (final claim in otherClaims)
            ClaimLine(claim: claim, onFocus: _setFocus),
        ],
        if (_draft.factCheck == null) ...[
          const SizedBox(height: 16),
          const Text(
            'The fact check has not returned for this draft yet. It runs '
            'in a batch and is added within a day.',
          ),
        ],
        const SizedBox(height: 16),
        _RatingCard(
          initial: widget.bundle.rating,
          enabled: !_working,
          onSave: _rate,
        ),
        const SizedBox(height: 16),
        _history(context),
      ],
    );
  }

  Widget _header(BuildContext context) {
    final versions = widget.bundle.versions;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Tag(statusWords(_summary.status)),
        if (_summary.retraction != RetractionStatus.clear)
          Tag(_summary.retraction.wire, color: findingRed),
        if (_summary.editionDate case final date?) Tag('edition $date'),
        Tag('draft ${_summary.version} of ${versions.length}'),
        for (final v in versions)
          if (v.id != _draft.id)
            ActionChip(
              label: Text('Open draft ${v.version} (${statusWords(v.status)})'),
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ReviewScreen(draftId: v.id),
                  ),
                );
                widget.reload();
              },
            ),
        Tag('${_draft.model}, prompts ${_draft.promptVersion}'),
        if (_summary.retractionNote case final note?)
          Text(
            'Retraction note: $note',
            style: const TextStyle(color: findingRed),
          ),
      ],
    );
  }

  Widget _correctionField(BuildContext context, List<Finding> findings) {
    final note = _correction.text;
    final noteFindings = _correcting
        ? validateCorrectionNote(note.trim())
        : const <Finding>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Correction note for readers',
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
            Text(
              countLabel(DraftField.correctionNote, note),
              style: monoStyle(context),
            ),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _correction,
          enabled: _correcting && !_working,
          minLines: 2,
          maxLines: null,
          decoration: const InputDecoration(
            hintText: 'What changed and why, in plain words',
          ),
        ),
        for (final finding in {...findings, ...noteFindings})
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${finding.message}  (${finding.rule.id})',
              style: const TextStyle(color: findingRed),
            ),
          ),
      ],
    );
  }

  Widget _history(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(
        header: true,
        child: Text('History', style: Theme.of(context).textTheme.labelLarge),
      ),
      const SizedBox(height: 4),
      Text(
        'Drafted ${utcTime(_summary.createdAt)}'
        '${_summary.approvedAt == null ? '' : ', approved ${utcTime(_summary.approvedAt)}'}'
        '${_summary.publishedAt == null ? '' : ', published ${utcTime(_summary.publishedAt)}'}',
      ),
      for (final d in widget.bundle.decisions)
        Text(
          '${utcTime(d.createdAt)}: ${d.action} '
          '(${d.fromStatus} to ${d.toStatus})'
          '${d.reason == null ? '' : ': ${d.reason}'}',
        ),
    ],
  );

  Widget _actionBar(BuildContext context) {
    final status = _summary.status;
    final edited = _edited;
    final live = _live;
    final reviewable =
        status == EditorialStatus.needsReview || status == EditorialStatus.held;
    final correctable =
        status == EditorialStatus.published &&
        _summary.retraction != RetractionStatus.retracted;
    final livePasses = live?.passes ?? true;
    final noteOk =
        _correction.text.trim().isNotEmpty &&
        validateCorrectionNote(_correction.text.trim()).isEmpty;
    final busy = _working;

    String? approveBlock;
    if (edited) {
      approveBlock = 'Save or discard your edits first.';
    } else if (!_summary.gatePasses) {
      approveBlock = 'The stored draft fails the gate.';
    } else if (!livePasses) {
      approveBlock = 'The rules find problems now; edit and save first.';
    }

    final buttons = <Widget>[
      if (reviewable && edited) ...[
        FilledButton.icon(
          onPressed: busy || live == null ? null : _save,
          icon: const Icon(Icons.save_outlined),
          label: const Text('Save edits'),
        ),
        OutlinedButton(
          onPressed: busy ? null : _resetEdits,
          child: const Text('Discard edits'),
        ),
      ],
      for (final action in DraftAction.allowedFrom(status, _summary.retraction))
        if (action == DraftAction.approve)
          Tooltip(
            message: approveBlock ?? 'Approve for an edition',
            child: FilledButton(
              onPressed: busy || approveBlock != null
                  ? null
                  : () => _transition(action),
              child: Text(action.label),
            ),
          )
        else
          OutlinedButton(
            onPressed: busy || (edited && reviewable)
                ? null
                : () => _transition(action),
            child: Text(action.label),
          ),
      if (reviewable)
        OutlinedButton(
          onPressed: busy || edited || _draft.candidate.publicText == null
              ? null
              : _redraft,
          child: const Text('Ask for a new draft'),
        ),
      if (correctable && !_correcting)
        OutlinedButton(
          onPressed: busy ? null : () => setState(() => _correcting = true),
          child: const Text('Correct this story'),
        ),
      if (_correcting) ...[
        FilledButton(
          onPressed:
              busy || !noteOk || (edited && (live == null || !live.passes))
              ? null
              : _publishCorrection,
          child: const Text('Save the correction'),
        ),
        OutlinedButton(
          onPressed: busy ? null : _resetEdits,
          child: const Text('Cancel the correction'),
        ),
      ],
    ];
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Expanded(child: Wrap(spacing: 8, runSpacing: 8, children: buttons)),
            if (busy)
              const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
      ),
    );
  }
}

/// The owner's 1 to 5 rating, kept for shadow mode.
class _RatingCard extends StatefulWidget {
  const _RatingCard({
    required this.initial,
    required this.enabled,
    required this.onSave,
  });

  final DraftRating? initial;
  final bool enabled;
  final Future<void> Function(int rating, String? notes) onSave;

  @override
  State<_RatingCard> createState() => _RatingCardState();
}

class _RatingCardState extends State<_RatingCard> {
  late int? _rating = widget.initial?.rating;
  late final _notes = TextEditingController(text: widget.initial?.notes);

  @override
  void didUpdateWidget(_RatingCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initial?.rating != oldWidget.initial?.rating ||
        widget.initial?.notes != oldWidget.initial?.notes) {
      _rating = widget.initial?.rating;
      _notes.text = widget.initial?.notes ?? '';
    }
  }

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Your rating of the model\'s draft',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          const Text(
            'Ratings from 1 (unusable) to 5 (publish as written) measure the '
            'pipeline during shadow mode.',
          ),
          const SizedBox(height: 8),
          SegmentedButton<int>(
            emptySelectionAllowed: true,
            segments: [
              for (var i = 1; i <= 5; i++)
                ButtonSegment(value: i, label: Text('$i')),
            ],
            selected: {?_rating},
            onSelectionChanged: widget.enabled
                ? (s) => setState(() => _rating = s.isEmpty ? null : s.first)
                : null,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _notes,
            enabled: widget.enabled,
            decoration: const InputDecoration(labelText: 'Notes (optional)'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: !widget.enabled || _rating == null
                ? null
                : () => widget.onSave(
                    _rating!,
                    _notes.text.trim().isEmpty ? null : _notes.text.trim(),
                  ),
            child: const Text('Save the rating'),
          ),
        ],
      ),
    ),
  );
}
