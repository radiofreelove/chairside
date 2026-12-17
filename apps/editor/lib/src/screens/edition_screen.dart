/// Building an edition: the approved stories, the six-slot limit and the
/// supportive-care reservation, in the order readers will see them.
library;

import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../desk/desk.dart';
import '../desk/models.dart';
import '../ui/chips.dart';
import '../ui/dialogs.dart';
import '../ui/format.dart';
import '../ui/loader.dart';
import '../ui/open_link.dart';
import '../ui/scope.dart';
import '../ui/theme.dart';
import 'review_screen.dart';

/// What the edition screen loads for one date.
final class EditionData {
  const EditionData({
    required this.date,
    required this.editions,
    required this.approved,
    required this.published,
    this.current,
  });

  final CalendarDate date;
  final List<EditionRow> editions;

  /// Approved stories with a clear status, waiting for an edition.
  final List<DraftSummary> approved;

  /// The stories already published in this date's edition, in order.
  final List<DraftSummary> published;

  /// This date's edition row, if there is one.
  final EditionRow? current;

  /// The edition assembly would build, before the editor changes anything.
  EditionPlan get plan => assembleEdition(
    published: [for (final s in published) s.editionEntry],
    approved: [for (final s in approved) s.editionEntry],
  );
}

/// The next scheduled publish run after [now], as "14:07 UTC".
String nextPublishRun(DateTime now) {
  final utc = now.toUtc();
  for (final time in EditorConfig.publishTimesUtc) {
    final [hour, minute] = [
      for (final part in time.split(':')) int.parse(part),
    ];
    if (utc.hour < hour || (utc.hour == hour && utc.minute < minute)) {
      return '$time UTC today';
    }
  }
  return '${EditorConfig.publishTimesUtc.first} UTC tomorrow';
}

class EditionScreen extends StatefulWidget {
  const EditionScreen({this.now, super.key});

  /// The current time, for tests.
  final DateTime Function()? now;

  @override
  State<EditionScreen> createState() => _EditionScreenState();
}

class _EditionScreenState extends State<EditionScreen> {
  DateTime _now() => (widget.now ?? DateTime.now)().toUtc();
  late CalendarDate _date = todayUtc(_now());

  Future<EditionData> _load(EditorDesk desk, CalendarDate date) async {
    final editions = await desk.editions();
    final approved = await desk.approved();
    EditionRow? current;
    for (final e in editions) {
      if (e.date == date) current = e;
    }
    final publishedIds = current?.storyIds ?? const <String>[];
    final byId = {
      for (final s in await desk.storiesById(publishedIds)) s.id: s,
    };
    return EditionData(
      date: date,
      editions: editions,
      approved: approved,
      published: [
        for (final id in publishedIds)
          if (byId[id] case final story?
              when story.status == EditorialStatus.published &&
                  story.editionDate == date)
            story,
      ],
      current: current,
    );
  }

  void _refresh(VoidCallback reload) {
    final today = todayUtc(_now());
    final choices = [today.addDays(-1), today, today.addDays(1)];
    if (!choices.contains(_date)) {
      setState(() => _date = today);
      return;
    }
    setState(() {});
    reload();
  }

  @override
  Widget build(BuildContext context) {
    final today = todayUtc(_now());
    final choices = [today.addDays(-1), today, today.addDays(1)];
    final selectedDate = choices.contains(_date) ? _date : today;
    return DeskLoader<EditionData>(
      key: ValueKey(selectedDate),
      load: (desk) => _load(desk, selectedDate),
      builder: (context, data, reload) {
        void refresh() => _refresh(reload);
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(
                  header: true,
                  child: Text('Edition', style: headlineStyle(context)),
                ),
                SegmentedButton<CalendarDate>(
                  segments: [
                    for (final (label, date) in [
                      ('Yesterday', choices[0]),
                      ('Today', choices[1]),
                      ('Tomorrow', choices[2]),
                    ])
                      ButtonSegment(value: date, label: Text('$label, $date')),
                  ],
                  selected: {selectedDate},
                  onSelectionChanged: (s) => setState(() => _date = s.first),
                ),
                IconButton(
                  tooltip: 'Reload',
                  onPressed: refresh,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Dates are in UTC. Readers keep the newest edition, so an '
              'edition can only be published for a date no older than the '
              'last one published.',
            ),
            const SizedBox(height: 16),
            EditionBuilder(
              key: ValueKey(
                '${data.date} ${data.current?.status} '
                '${data.current?.requestedAt?.toIso8601String()} '
                '${data.current?.requestedStoryIds.join(',')} '
                '${data.current?.lastError} '
                '${data.published.map((s) => s.updatedAt.value).join()} '
                '${data.approved.map((s) => s.updatedAt.value).join()}',
              ),
              data: data,
              nextRun: nextPublishRun(_now()),
              onQueued: refresh,
            ),
            const SizedBox(height: 24),
            _EditionHistory(editions: data.editions, onChanged: refresh),
          ],
        );
      },
    );
  }
}

class EditionBuilder extends StatefulWidget {
  const EditionBuilder({
    required this.data,
    required this.nextRun,
    required this.onQueued,
    super.key,
  });

  final EditionData data;
  final String nextRun;
  final VoidCallback onQueued;

  @override
  State<EditionBuilder> createState() => _EditionBuilderState();
}

class _EditionBuilderState extends State<EditionBuilder> {
  late final EditionPlan _plan = widget.data.plan;
  late List<String> _chosen = List.of(_plan.storyIds);
  bool _working = false;

  Map<String, DraftSummary> get _stories => {
    for (final s in widget.data.approved) s.id: s,
    for (final s in widget.data.published) s.id: s,
  };

  Set<String> get _publishedIds => {
    for (final s in widget.data.published)
      if (s.retraction == RetractionStatus.clear) s.id,
  };

  List<DraftSummary> get _waiting => [
    for (final s in widget.data.approved)
      if (!_chosen.contains(s.id)) s,
  ];

  List<Finding> get _findings {
    final stories = _stories;
    return checkEdition(
      [for (final id in _chosen) stories[id]!.editionEntry],
      waiting: [for (final s in _waiting) s.editionEntry],
    );
  }

  void _move(int index, int by) => setState(() {
    final id = _chosen.removeAt(index);
    _chosen.insert(index + by, id);
  });

  Future<void> _queue() async {
    final stories = _stories;
    final date = widget.data.date;
    final sure = await confirm(
      context,
      title: 'Queue the edition for $date',
      action: 'Queue for publishing',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'The publish job checks every story against every rule again, '
            'signs the edition and publishes it at its next run '
            '(${widget.nextRun}). Readers get it the next time their app '
            'checks. In this order:',
          ),
          const SizedBox(height: 8),
          for (final (i, id) in _chosen.indexed)
            Text('${i + 1}. ${stories[id]!.headline}'),
        ],
      ),
    );
    if (!sure || !mounted) return;
    setState(() => _working = true);
    var ok = false;
    try {
      ok = await runDeskChange(
        context,
        (desk) => desk.queueEdition(date, _chosen),
        done:
            'Queued. It publishes at ${widget.nextRun}, or start the '
            'publish job now from GitHub Actions.',
      );
    } finally {
      if (mounted) setState(() => _working = false);
    }
    if (ok && mounted) widget.onQueued();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.data.current;
    final stories = _stories;
    final findings = _findings;
    final locked = current != null && current.status == 'publishing';
    final waiting = _waiting;
    final full = _chosen.length >= maxStoriesPerEdition;
    final supportiveWaiting = widget.data.approved
        .where((s) => s.isSupportiveCare)
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (current != null) _currentStatus(context, current),
        Text(
          'In this edition: ${_chosen.length} of $maxStoriesPerEdition',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          supportiveWaiting == 0
              ? 'No supportive-care stories are approved, so no slots are '
                    'held for them.'
              : 'Up to $supportiveCareReserve slots are held for '
                    'supportive-care stories while any are approved. '
                    'Assembly held ${_plan.reserved}.',
        ),
        const SizedBox(height: 8),
        if (_chosen.isEmpty)
          const Text('No stories yet. Approve stories in the queue first.'),
        for (final (i, id) in _chosen.indexed)
          _StoryRow(
            index: i,
            story: stories[id]!,
            alreadyPublished: _publishedIds.contains(id),
            onReturned: widget.onQueued,
            onUp: i == 0 || locked ? null : () => _move(i, -1),
            onDown: i == _chosen.length - 1 || locked
                ? null
                : () => _move(i, 1),
            onRemove: _publishedIds.contains(id) || locked
                ? null
                : () => setState(() => _chosen.removeAt(i)),
          ),
        if (_plan.droppedIds.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${_plan.droppedIds.length} stor'
              '${_plan.droppedIds.length == 1 ? 'y' : 'ies'} left out because '
              'of a retraction or flag.',
              style: const TextStyle(color: findingRed),
            ),
          ),
        const SizedBox(height: 8),
        for (final finding in findings)
          Text(
            'Blocks publishing: ${finding.message}  (${finding.rule.id})',
            style: const TextStyle(color: findingRed),
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              onPressed:
                  _working || locked || _chosen.isEmpty || findings.isNotEmpty
                  ? null
                  : _queue,
              icon: const Icon(Icons.schedule_send_outlined),
              label: Text(
                current?.status == 'queued'
                    ? 'Replace the queued edition'
                    : 'Queue for publishing',
              ),
            ),
            OutlinedButton(
              onPressed: _working
                  ? null
                  : () => setState(() => _chosen = List.of(_plan.storyIds)),
              child: const Text('Back to the assembled order'),
            ),
            TextButton.icon(
              onPressed: () => openLink(EditorConfig.publishWorkflowUrl),
              icon: const Icon(Icons.open_in_new),
              label: const Text('Publish job on GitHub Actions'),
            ),
            IconButton(
              tooltip: 'Copy the publish job link',
              onPressed: () => Clipboard.setData(
                const ClipboardData(text: EditorConfig.publishWorkflowUrl),
              ),
              icon: const Icon(Icons.copy),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Queued editions publish at the next scheduled run '
          '(${EditorConfig.publishTimesUtc.join(', ')} UTC); the job can '
          'also be started by hand.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 20),
        Text(
          'Waiting: ${waiting.length}',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final story in waiting)
          _StoryRow(
            story: story,
            onReturned: widget.onQueued,
            onAdd: full || locked
                ? null
                : () => setState(() => _chosen.add(story.id)),
          ),
      ],
    );
  }

  Widget _currentStatus(BuildContext context, EditionRow current) {
    final text = switch (current.status) {
      'queued' =>
        'Queued ${utcTime(current.requestedAt)} with '
            '${current.requestedStoryIds.length} stories. It publishes at '
            '${widget.nextRun}. Queuing again replaces it.',
      'publishing' =>
        'The publish job is publishing this edition now (started '
            '${utcTime(current.publishStartedAt)}). It cannot be changed '
            'until the job finishes.',
      'published' =>
        'Published ${utcTime(current.publishedAt)} with '
            '${current.storyIds.length} stories, signed with key '
            '${current.keyId}. Queuing again republishes the date, keeping '
            'every story already in it.',
      'failed' =>
        'The last attempt failed: ${current.lastError ?? 'no reason was '
                'recorded'}. Readers still have the previous edition.',
      _ => 'Status: ${current.status}.',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        text,
        style: TextStyle(color: current.status == 'failed' ? findingRed : null),
      ),
    );
  }
}

class _StoryRow extends StatelessWidget {
  const _StoryRow({
    required this.story,
    required this.onReturned,
    this.index,
    this.alreadyPublished = false,
    this.onUp,
    this.onDown,
    this.onRemove,
    this.onAdd,
  });

  final DraftSummary story;
  final VoidCallback onReturned;
  final int? index;
  final bool alreadyPublished;
  final VoidCallback? onUp;
  final VoidCallback? onDown;
  final VoidCallback? onRemove;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 6),
    child: ListTile(
      leading: index == null
          ? null
          : Text('${index! + 1}', style: monoStyle(context, size: 16)),
      title: Text(story.headline, style: headlineStyle(context, size: 16)),
      subtitle: Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          Tag(story.cancerTag.wire),
          if (story.isSupportiveCare) const Tag('supportive care'),
          Tag('score ${story.composite}'),
          if (alreadyPublished) const Tag('already published'),
          if (story.approvedAt != null)
            Tag('approved ${utcTime(story.approvedAt)}'),
        ],
      ),
      onTap: () async {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ReviewScreen(draftId: story.id),
          ),
        );
        onReturned();
      },
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onAdd != null || index == null)
            IconButton(
              tooltip: 'Add to the edition',
              onPressed: onAdd,
              icon: const Icon(Icons.add),
            )
          else ...[
            IconButton(
              tooltip: 'Move up',
              onPressed: onUp,
              icon: const Icon(Icons.arrow_upward),
            ),
            IconButton(
              tooltip: 'Move down',
              onPressed: onDown,
              icon: const Icon(Icons.arrow_downward),
            ),
            IconButton(
              tooltip: alreadyPublished
                  ? 'A published story stays in its edition; retract it '
                        'instead'
                  : 'Take out of the edition',
              onPressed: onRemove,
              icon: const Icon(Icons.remove_circle_outline),
            ),
          ],
        ],
      ),
    ),
  );
}

class _EditionHistory extends StatelessWidget {
  const _EditionHistory({required this.editions, required this.onChanged});

  final List<EditionRow> editions;
  final VoidCallback onChanged;

  Future<void> _cancel(BuildContext context, EditionRow edition) async {
    final sure = await confirm(
      context,
      title: 'Cancel the edition for ${edition.date}',
      action: 'Cancel it',
      body: const Text(
        'The publish job will not publish it. Readers keep the edition they '
        'have.',
      ),
    );
    if (!sure || !context.mounted) return;
    final ok = await runDeskChange(
      context,
      (desk) => desk.cancelEdition(edition.date),
      done: 'Cancelled.',
    );
    if (ok) onChanged();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        header: true,
        child: Text(
          'Recent editions',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      const SizedBox(height: 8),
      if (editions.isEmpty) const Text('No editions yet.'),
      for (final e in editions)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            '${e.date}: ${e.status}',
            style: monoStyle(context, size: 14),
          ),
          subtitle: Text(
            [
              if (e.status == 'published')
                '${e.storyIds.length} stories, published '
                    '${utcTime(e.publishedAt)}, key ${e.keyId}',
              if (e.status == 'queued' || e.status == 'publishing')
                '${e.requestedStoryIds.length} stories queued '
                    '${utcTime(e.requestedAt)}',
              if (e.retractedIds.isNotEmpty)
                '${e.retractedIds.length} retracted listed',
              if (e.lastError case final error?) 'Last error: $error',
            ].join('. '),
          ),
          trailing: e.status == 'queued' || e.status == 'failed'
              ? TextButton(
                  onPressed: () => _cancel(context, e),
                  child: const Text('Cancel'),
                )
              : null,
        ),
    ],
  );
}
