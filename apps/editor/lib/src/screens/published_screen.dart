/// Published stories: retraction flags from the weekly sweep first, then
/// the rest, for corrections and retractions.
library;

import 'package:chairside_model/chairside_model.dart';
import 'package:material_ui/material_ui.dart';

import '../desk/models.dart';
import '../ui/format.dart';
import '../ui/loader.dart';
import '../ui/theme.dart';
import 'queue_screen.dart';
import 'review_screen.dart';

class PublishedScreen extends StatelessWidget {
  const PublishedScreen({super.key});

  @override
  Widget build(BuildContext context) => DeskLoader<List<DraftSummary>>(
    load: (desk) => desk.published(),
    builder: (context, stories, reload) {
      final flagged = [
        for (final s in stories)
          if (s.retraction == RetractionStatus.flagged) s,
      ];
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Published stories',
                    style: headlineStyle(context),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Reload',
                onPressed: reload,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'The weekly sweep flags a story when its source shows a '
            'retraction, a withdrawal or a stopped trial. Open a story to '
            'retract it or clear the flag, or to add a correction. Readers '
            'get a retraction or correction with the next edition published.',
          ),
          const SizedBox(height: 12),
          if (flagged.isNotEmpty) ...[
            Text(
              'Flagged by the sweep: ${flagged.length}',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(color: findingRed),
            ),
            const SizedBox(height: 8),
            for (final story in flagged) ...[
              Text(
                'Flagged ${utcTime(story.flaggedAt)}: '
                '${story.retractionNote ?? 'no reason recorded'}',
                style: const TextStyle(color: findingRed),
              ),
              const SizedBox(height: 4),
              _tile(context, story, reload),
            ],
            const SizedBox(height: 16),
          ],
          if (stories.isEmpty) const Text('Nothing has been published yet.'),
          for (final story in stories)
            if (story.retraction != RetractionStatus.flagged)
              _tile(context, story, reload),
        ],
      );
    },
  );

  Widget _tile(BuildContext context, DraftSummary story, VoidCallback reload) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: DraftTile(
          draft: story,
          onOpen: () async {
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => ReviewScreen(draftId: story.id),
              ),
            );
            reload();
          },
        ),
      );
}
