import 'dart:io';

import 'package:html/parser.dart' as html;
import 'package:test/test.dart';

import '../support/ai_answers.dart';
import '../support/control_room.dart';
import '../support/fake_web.dart';

void main() {
  late ControlRoom room;
  late Directory folder;
  setUp(() async {
    room = await ControlRoom.open();
    folder = Directory.systemTemp.createTempSync('chairside_packet_');
  });
  tearDown(() {
    room.close();
    folder.deleteSync(recursive: true);
  });

  List<File> files() => folder.listSync().whereType<File>().toList();

  test('puts each rehearsed story beside its source and a checklist', () async {
    room.web.papers.addAll([1, 2]);
    room.services.onDraft = (_) => {
      ...draftJson(),
      'how_it_works':
          'People took zelvorafine or a placebo after surgery. Chance decided '
          'who got <which> one. The team then compared both groups.',
    };
    await room.run(['run', '--shadow']);
    final result = await room.run(['review-packet', '--out', folder.path]);
    expect(result.err, isEmpty);
    expect(result.exitCode, 0);
    expect(result.out, contains('2 stories'));

    final page = html.parse(files().single.readAsStringSync());
    final stories = page.querySelectorAll('article');
    expect(stories, hasLength(2));
    for (final story in stories) {
      expect(story.querySelector('h2')!.text, draftJson()['headline']);
      expect(story.querySelectorAll('input[type=checkbox]'), hasLength(6));
      expect(story.text, contains('got <which> one'));
    }
    expect(
      page.querySelectorAll('a').map((link) => link.attributes['href']),
      containsAll([
        'https://doi.org/${FakeWeb.doi(1)}',
        'https://doi.org/${FakeWeb.doi(2)}',
      ]),
    );
    expect(page.querySelector('meta[name=robots]'), isNotNull);
    // Its one script only remembers the ticks. Nothing is loaded or sent.
    final script = page.querySelectorAll('script').single;
    expect(script.attributes, isEmpty);
    expect(
      script.text,
      isNot(matches(RegExp('fetch|XMLHttp|import|beacon|https?:'))),
    );
    expect(page.querySelectorAll('[src], link'), isEmpty);
  });

  test('can leave out what was graded before', () async {
    room.web.papers.add(1);
    await room.run(['run', '--shadow']);
    room.now = room.now.add(const Duration(days: 1));
    room.web.papers.add(2);
    await room.run(['run', '--shadow']);
    final result = await room.run([
      'review-packet',
      '--out',
      folder.path,
      '--since',
      '2027-01-16',
    ]);
    expect(result.out, contains('1 stories'));
    final bad = await room.run([
      'review-packet',
      '--out',
      folder.path,
      '--since',
      'yesterday',
    ]);
    expect(bad.exitCode, 64);
  });

  test('says when there is nothing to review', () async {
    await room.run(['run', '--intake-only']);
    final result = await room.run(['review-packet', '--out', folder.path]);
    expect(result.exitCode, 1);
    expect(files(), isEmpty);
  });

  test('never writes into the repository', () async {
    for (final path in [
      room.root.path,
      '${room.root.path}/build/review',
      'build/review',
      '${folder.path}/../${room.root.uri.pathSegments.lastWhere((it) => it.isNotEmpty)}/x',
    ]) {
      final result = await room.run(['review-packet', '--out', path]);
      expect(result.exitCode, 1, reason: path);
      expect(result.err, contains('outside the repository'));
    }
    expect(room.services.requests, isEmpty);
  });

  test('never runs where anyone can download the result', () async {
    room.environment['GITHUB_ACTIONS'] = 'true';
    final result = await room.run(['review-packet', '--out', folder.path]);
    expect(result.exitCode, 1);
    expect(result.err, contains('GitHub Actions'));
    expect(room.services.requests, isEmpty);
  });

  test('needs a folder', () async {
    expect((await room.run(['review-packet'])).exitCode, 64);
  });
}
