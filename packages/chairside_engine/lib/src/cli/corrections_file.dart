import 'package:chairside_core/chairside_core.dart';

import '../storage/story_store.dart';
import 'engine_context.dart';

/// The file behind the website's page of corrections.
const correctionsPath = 'config/corrections.json';

/// Does [work] and then brings the file at [correctionsPath] in line with the
/// database, even when [work] failed.
///
/// The database learns of a change before readers do. When an edition gets
/// stuck on its way, the next run delivers it, and by then the website has to
/// tell of the change too.
///
/// What the file already tells keeps its words, because somebody may have
/// improved them. Only the note that [work] puts on a story, [newNote], is
/// written anew.
Future<void> withCorrectionsFile(
  EngineContext context,
  StoryStore stories,
  Future<void> Function() work, {
  ({String storyId, String words})? newNote,
}) async {
  try {
    await work();
  } finally {
    await _update(context, stories, newNote);
  }
}

Future<void> _update(
  EngineContext context,
  StoryStore stories,
  ({String storyId, String words})? newNote,
) async {
  final file = context.file(correctionsPath);
  final before = file.readAsStringSync();
  var log = CorrectionsLog.parse(before);
  for (final entry in await stories.corrections()) {
    // A note that was refused is not in the database, so nothing is new then.
    final isNew =
        entry.kind == CorrectionKind.correction &&
        (storyId: entry.storyId, words: entry.note) == newNote;
    if (isNew || !log.tellsOf(entry)) log = log.withEntry(entry);
  }
  final after = log.encode();
  if (after == before) return;
  file.writeAsStringSync(after);
  context.out.writeln('Updated $correctionsPath. Publish the website next.');
}
