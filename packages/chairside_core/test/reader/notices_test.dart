import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import '../support/story_fixtures.dart';

void main() {
  final edition = Edition.fromJson(specificationEdition());
  final soon = edition.publishedAt.add(const Duration(hours: 1));
  final late = edition.publishedAt.add(const Duration(hours: 37));

  group('above the stories', () {
    ReaderNotice? notice(
      EditionRequest request, {
      Edition? edition,
      DateTime? now,
    }) => editionNotice(request: request, edition: edition, now: now ?? soon);

    test('a fresh edition needs no words', () {
      expect(notice(EditionRequest.accepted, edition: edition), isNull);
    });

    test('a late edition says so', () {
      expect(
        notice(EditionRequest.accepted, edition: edition, now: late),
        ReaderNotice.stale,
      );
    });

    test('the first edition is on its way', () {
      expect(notice(EditionRequest.running), ReaderNotice.loading);
    });

    test('a quiet refresh does not interrupt', () {
      expect(
        notice(EditionRequest.running, edition: edition, now: late),
        isNull,
      );
    });

    test('without a connection it tells what there is to read', () {
      expect(notice(EditionRequest.offline), ReaderNotice.offlineEmpty);
      expect(
        notice(EditionRequest.offline, edition: edition, now: late),
        ReaderNotice.offlineCached,
      );
    });

    test('an edition that does not check out is never shown as fine', () {
      expect(notice(EditionRequest.refused), ReaderNotice.verifyFailed);
      expect(
        notice(EditionRequest.refused, edition: edition),
        ReaderNotice.verifyFailed,
      );
    });
  });

  group('in place of the stories', () {
    final machine = ReaderStateMachine(
      trustedKeys: const {},
      state: ReaderState(edition: edition),
    );
    final first = edition.stories.first;

    test('there is nothing to explain while a story shows', () {
      expect(emptyNotice(machine.state), isNull);
    });

    test('no topic matches', () {
      final unused = CancerTag.values.firstWhere(
        (tag) => edition.stories.every((story) => story.cancerTag != tag),
      );
      machine.toggleTopic(unused);
      expect(emptyNotice(machine.state), ReaderNotice.filterEmpty);
    });

    test('nothing is saved yet', () {
      machine.showSavedOnly();
      expect(emptyNotice(machine.state), ReaderNotice.nothingSaved);
      machine.toggleSave(first.id, on: edition.editionDate);
      expect(emptyNotice(machine.state), isNull);
    });

    test('a day without news', () {
      final empty = Edition(
        editionDate: edition.editionDate,
        publishedAt: edition.publishedAt,
        stories: const [],
        retractedIds: const [],
      );
      expect(emptyNotice(ReaderState(edition: empty)), ReaderNotice.noStories);
    });

    test('before the first edition, the edition notice speaks alone', () {
      expect(emptyNotice(const ReaderState()), isNull);
    });
  });

  test('a second try is offered only where it can help', () {
    expect(ReaderNotice.values.where((notice) => notice.canRetry), {
      ReaderNotice.offlineCached,
      ReaderNotice.offlineEmpty,
      ReaderNotice.verifyFailed,
    });
  });
}
