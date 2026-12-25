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
      bool isManualRefresh = false,
    }) => editionNotice(
      request: request,
      edition: edition,
      now: now ?? soon,
      isManualRefresh: isManualRefresh,
    );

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

    test('a manual refresh keeps a calm checking notice on screen', () {
      expect(
        notice(
          EditionRequest.running,
          edition: edition,
          now: late,
          isManualRefresh: true,
        ),
        ReaderNotice.checking,
      );
      expect(
        notice(EditionRequest.running, isManualRefresh: true),
        ReaderNotice.checking,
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
    ReaderNotice? notice(
      ReaderState state, {
      EditionRequest request = EditionRequest.accepted,
      DateTime? now,
    }) => emptyNotice(state, request: request, now: now ?? soon);

    final machine = ReaderStateMachine(
      trustedKeys: const {},
      state: ReaderState(edition: edition),
    );
    final first = edition.stories.first;

    test('there is nothing to explain while a story shows', () {
      expect(notice(machine.state), isNull);
    });

    test('no topic matches', () {
      final unused = CancerTag.values.firstWhere(
        (tag) => edition.stories.every((story) => story.cancerTag != tag),
      );
      machine.toggleTopic(unused);
      expect(notice(machine.state), ReaderNotice.filterEmpty);
    });

    test('nothing is saved yet', () {
      machine.showSavedOnly();
      expect(notice(machine.state), ReaderNotice.nothingSaved);
      machine.toggleSave(first.id, on: edition.editionDate);
      expect(notice(machine.state), isNull);
    });

    test('before the first edition, the edition notice speaks alone', () {
      expect(notice(const ReaderState()), isNull);
    });

    group('a day without news', () {
      final empty = ReaderState(
        edition: Edition(
          editionDate: edition.editionDate,
          publishedAt: edition.publishedAt,
          stories: const [],
          retractedIds: const [],
        ),
      );

      test('is over at once', () {
        for (final request in [
          EditionRequest.accepted,
          EditionRequest.running,
        ]) {
          expect(notice(empty, request: request), ReaderNotice.noStories);
        }
      });

      test('is not today once its edition is late', () {
        for (final request in EditionRequest.values) {
          expect(
            notice(empty, request: request, now: late),
            ReaderNotice.latestIsEmpty,
            reason: request.name,
          );
        }
      });

      test('may not be today when no newer edition could be read', () {
        for (final request in [
          EditionRequest.offline,
          EditionRequest.refused,
        ]) {
          expect(
            notice(empty, request: request),
            ReaderNotice.latestIsEmpty,
            reason: request.name,
          );
        }
      });
    });
  });

  group('retracted saved stories', () {
    test('returns null and zero when no saved story is retracted', () {
      expect(retractedSavedCount(const ReaderState()), 0);
      expect(retractedSavedNotice(const ReaderState()), isNull);
      final activeOnly = ReaderState(
        saved: [
          SavedStory(
            story: edition.stories.first,
            savedOn: edition.editionDate,
          ),
        ],
      );
      expect(retractedSavedCount(activeOnly), 0);
      expect(retractedSavedNotice(activeOnly), isNull);
    });

    test('returns retractedSaved and counts retracted saved stories', () {
      final first = edition.stories.first;
      final second = Story.fromJson({
        ...first.toJson(),
        'id': '7d3f6f0e-0000-4000-8000-0000000000aa',
      });
      final third = Story.fromJson({
        ...first.toJson(),
        'id': '7d3f6f0e-0000-4000-8000-0000000000bb',
      });
      final state = ReaderState(
        saved: [
          SavedStory(
            story: first,
            savedOn: edition.editionDate,
            isRetracted: true,
          ),
          SavedStory(story: second, savedOn: edition.editionDate),
          SavedStory(
            story: third,
            savedOn: edition.editionDate,
            isRetracted: true,
          ),
        ],
      );
      final notice = retractedSavedNotice(state);
      expect(retractedSavedCount(state), 2);
      expect(notice, ReaderNotice.retractedSaved);
      expect(notice!.text, AppCopy.retractedSavedNotice);
      expect(notice.canRetry, isFalse);
    });
  });

  test('a second try is offered only where it can help', () {
    expect(ReaderNotice.values.where((notice) => notice.canRetry), {
      ReaderNotice.offlineCached,
      ReaderNotice.offlineEmpty,
      ReaderNotice.verifyFailed,
      ReaderNotice.stale,
    });
  });
}
