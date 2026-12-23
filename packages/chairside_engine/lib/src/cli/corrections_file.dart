import 'package:chairside_core/chairside_core.dart';

import '../storage/story_store.dart';
import 'engine_context.dart';

/// The file behind the website's page of corrections.
const correctionsPath = 'config/corrections.json';

/// Brings the file at [correctionsPath] in line with the database.
///
/// What the file already tells keeps its words, because somebody may have
/// improved them. Only the correction of the story [justCorrected] is written
/// anew.
Future<void> updateCorrectionsFile(
  EngineContext context,
  StoryStore stories, {
  String? justCorrected,
}) async {
  final file = context.file(correctionsPath);
  final before = file.readAsStringSync();
  var log = CorrectionsLog.parse(before);
  for (final entry in await stories.corrections()) {
    final isNew =
        entry.storyId == justCorrected &&
        entry.kind == CorrectionKind.correction;
    if (isNew || !log.tellsOf(entry)) log = log.withEntry(entry);
  }
  final after = log.encode();
  if (after == before) return;
  file.writeAsStringSync(after);
  context.out.writeln('Updated $correctionsPath. Publish the website next.');
}
