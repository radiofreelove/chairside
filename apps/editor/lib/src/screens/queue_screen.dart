/// Drafts waiting for review, newest first.
library;

import 'package:material_ui/material_ui.dart';

import '../desk/models.dart';
import '../ui/chips.dart';
import '../ui/format.dart';
import '../ui/loader.dart';
import '../ui/theme.dart';
import 'review_screen.dart';

/// Which drafts the queue shows.
enum QueueFilter {
  all('All'),
  supportive('Supportive care'),
  flagged('Fact check flagged'),
  passing('Passes the gate');

  const QueueFilter(this.label);

  final String label;

  bool keeps(DraftSummary draft) => switch (this) {
    all => true,
    supportive => draft.isSupportiveCare,
    flagged => (draft.factCheckFlags ?? 0) > 0,
    passing => draft.gatePasses,
  };
}

class QueueScreen extends StatefulWidget {
  const QueueScreen({super.key});

  @override
  State<QueueScreen> createState() => _QueueScreenState();
}

class _QueueScreenState extends State<QueueScreen> {
  QueueFilter _filter = QueueFilter.all;

  @override
  Widget build(BuildContext context) => DeskLoader<List<DraftSummary>>(
    load: (desk) => desk.queue(),
    builder: (context, drafts, reload) {
      final shown = drafts.where(_filter.keeps).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Queue: ${drafts.length} waiting',
                    style: headlineStyle(context),
                  ),
                ),
                const SizedBox(width: 8),
                for (final filter in QueueFilter.values)
                  ChoiceChip(
                    label: Text(
                      '${filter.label} '
                      '(${drafts.where(filter.keeps).length})',
                    ),
                    selected: _filter == filter,
                    onSelected: (_) => setState(() => _filter = filter),
                  ),
                IconButton(
                  tooltip: 'Reload the queue',
                  onPressed: reload,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
          ),
          Expanded(
            child: shown.isEmpty
                ? const Center(child: Text('Nothing waiting here.'))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    itemCount: shown.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) => DraftTile(
                      draft: shown[index],
                      onOpen: () async {
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                ReviewScreen(draftId: shown[index].id),
                          ),
                        );
                        reload();
                      },
                    ),
                  ),
          ),
        ],
      );
    },
  );
}

/// One draft in a list.
class DraftTile extends StatelessWidget {
  const DraftTile({required this.draft, required this.onOpen, super.key});

  final DraftSummary draft;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final flags = draft.factCheckFlags;
    return Card(
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(draft.headline, style: headlineStyle(context, size: 18)),
              const SizedBox(height: 4),
              Text(
                draft.sourceTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  Tag(draft.cancerTag.wire),
                  Tag(stageWords(draft.evidenceStage)),
                  if (draft.isSupportiveCare) const Tag('supportive care'),
                  Tag('score ${draft.composite}'),
                  GateTag(passes: draft.gatePasses),
                  if (draft.findingCount > 0)
                    Tag(
                      '${draft.findingCount} finding'
                      '${draft.findingCount == 1 ? '' : 's'}',
                      color: findingRed,
                    ),
                  Tag(
                    flags == null
                        ? 'fact check pending'
                        : '$flags fact check flag${flags == 1 ? '' : 's'}',
                    color: (flags ?? 0) > 0
                        ? Theme.of(context).colorScheme.secondary
                        : null,
                  ),
                  if (draft.version > 1) Tag('draft ${draft.version}'),
                  Tag(statusWords(draft.status)),
                  if (draft.retraction.wire != 'clear')
                    Tag(draft.retraction.wire, color: findingRed),
                  Tag(utcTime(draft.createdAt)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
