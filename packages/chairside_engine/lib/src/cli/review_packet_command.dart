import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:path/path.dart' as p;

import '../pipeline/review_packet.dart';
import 'engine_command.dart';
import 'pipeline_setup.dart';

/// Puts the rehearsed stories into one private file for the owner to grade.
final class ReviewPacketCommand extends EngineCommand {
  /// Creates the command.
  ReviewPacketCommand(super.context) {
    argParser
      ..addOption('out', help: 'A folder outside the repository.')
      ..addOption(
        'since',
        valueHelp: 'YYYY-MM-DD',
        help: 'Leave out stories that were approved before this day.',
      );
  }

  @override
  String get name => 'review-packet';

  @override
  String get description =>
      'Write the rehearsed stories into one private file for a review.';

  @override
  Future<int> run() async {
    final out = argResults!.option('out') ?? '';
    if (out.isEmpty) usageException('Name a folder with --out.');
    final sinceText = argResults!.option('since');
    final since = sinceText == null ? null : CalendarDate.tryParse(sinceText);
    if (sinceText != null && since == null) {
      usageException('Write the day like 2027-01-15.');
    }
    if (context.environment['GITHUB_ACTIONS'] == 'true') {
      context.err.writeln(
        'The packet holds unpublished stories, and anyone can download what '
        'GitHub Actions keeps. Run this on your own computer.',
      );
      return 1;
    }
    final folder = Directory(p.join(context.root.absolute.path, out));
    if (_isInRepository(folder)) {
      context.err.writeln(
        'The packet holds unpublished stories. Choose a folder outside the '
        'repository.',
      );
      return 1;
    }
    return PipelineSetup.use(context, (setup) async {
      final stories = [
        for (final it in await setup.stores.stories.rehearsed())
          if (since == null || it.approvedOn.compareTo(since) >= 0) it,
      ];
      if (stories.isEmpty) {
        context.err.writeln('There is no rehearsed story to review yet.');
        return 1;
      }
      final today = CalendarDate.fromInstant(context.now());
      final file = File(
        p.join(p.normalize(folder.path), 'chairside-review-$today.html'),
      );
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(reviewPacketHtml(stories, on: today));
      context.out.writeln('Wrote ${stories.length} stories to ${file.path}.');
      return 0;
    });
  }

  /// Whether [folder] is the repository or lies in it, links included.
  bool _isInRepository(Directory folder) {
    var there = Directory(p.normalize(folder.path));
    final below = <String>[];
    while (!there.existsSync()) {
      below.add(p.basename(there.path));
      there = there.parent;
    }
    final target = p.joinAll([
      there.resolveSymbolicLinksSync(),
      ...below.reversed,
    ]);
    final root = context.root.resolveSymbolicLinksSync();
    return p.equals(root, target) || p.isWithin(root, target);
  }
}
