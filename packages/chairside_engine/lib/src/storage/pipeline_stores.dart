import 'package:chairside_core/chairside_core.dart';

import 'd1_client.dart';
import 'run_log.dart';
import 'spend_ledger.dart';
import 'story_store.dart';
import 'study_store.dart';

/// Everything that the pipeline keeps in its private database.
final class PipelineStores {
  /// Opens the stores in [database] for the sources in [sources].
  PipelineStores(D1Client database, SourceRegistry sources)
    : studies = StudyStore(database, sources),
      stories = StoryStore(database),
      runs = RunLog(database),
      ledger = SpendLedger(database);

  /// Pages that were seen and the studies that came of them.
  final StudyStore studies;

  /// Approved stories and signed editions.
  final StoryStore stories;

  /// Every run, and how well each source answered.
  final RunLog runs;

  /// Every paid or counted AI call.
  final SpendLedger ledger;
}
