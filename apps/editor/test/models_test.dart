// The Editor's reading of the desk's rows, and the JSON it sends back,
// checked against the migration that reads it.
@TestOn('vm')
library;

import 'dart:io';

import 'package:chairside_editor/src/desk/models.dart';
import 'package:chairside_model/chairside_model.dart';
import 'package:chairside_rules/chairside_rules.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fixtures.dart';

String _migration() =>
    File('../../supabase/migrations/20261215120000_editor_and_publishing.sql')
        .readAsStringSync();

void main() {
  group('DraftDetail.fromJson', () {
    test('reads a whole row with its source', () {
      final d = draftDetail(
        factCheck: [
          {
            'field': 'why_it_matters',
            'claim': 'Median 14.2 months',
            'source_quote': 'Median progression-free survival was 14.2 months',
            'model_supported': true,
            'quote_found': false,
            'flagged': true,
          },
        ],
      );
      expect(d.id, uuid(1));
      expect(d.status, EditorialStatus.needsReview);
      expect(d.summary.cancerTag, CancerTag.lung);
      expect(d.summary.evidenceStage, EvidenceStage.phase3Trial);
      expect(d.jurisdiction, Jurisdiction.international);
      expect(d.approvalPathway, ApprovalPathway.none);
      expect(d.glossary.single.term, 'Median');
      expect(d.primarySourceUrl, lungUrl);
      expect(d.finalScores.composite, 84);
      expect(d.modelScores?.composite, 100);
      expect(d.factCheck!.single.flagged, isTrue);
      expect(d.summary.factCheckFlags, 1);
      expect(d.candidate.sourceName, 'Example Journal');
      expect(d.candidate.doi, '10.5555/example.1');
      expect(d.candidate.publishedOn, CalendarDate(2026, 12, 1));
    });

    test('keeps updated_at exactly as sent, microseconds and all', () {
      expect(draftDetail().updatedAt.value, lungUpdatedAt);
    });

    test('refuses a row missing a field or holding an unknown value', () {
      final row = draftRow()..remove('headline');
      expect(() => DraftDetail.fromJson(row), throwsFormatException);
      expect(
        () => DraftDetail.fromJson(draftRow()..['status'] = 'pending'),
        throwsFormatException,
      );
      expect(
        () => DraftDetail.fromJson(draftRow()..['code_scores'] = {}),
        throwsFormatException,
      );
    });

    test('builds the same source record as the pipeline and publish job', () {
      final record = draftDetail().candidate.sourceRecord!;
      final expected = sourceRecordFor(
        url: lungUrl,
        title: lungTitle,
        publicText: lungSource,
      );
      expect(record.url, expected.url);
      expect(record.groundingText, expected.groundingText);
      expect(draftDetail(publicText: null).candidate.sourceRecord, isNull);
    });
  });

  group('DraftEdit', () {
    test('sends exactly the fields public.edit_draft reads', () {
      final sql = _migration();
      final start = sql.indexOf('create function private.draft_text_from_json');
      final body = sql.substring(start, sql.indexOf(r'$$;', start));
      final textKeys = RegExp(r"'([a-z_]+)'")
          .allMatches(
            body.substring(
              body.indexOf('foreach key in array array['),
              body.indexOf('loop'),
            ),
          )
          .map((m) => m[1]!)
          .toSet();
      expect(textKeys, hasLength(9));
      final sent = draftDetail().stored.toTextJson();
      expect(sent.keys.toSet(), {
        ...textKeys,
        'is_supportive_care',
        'glossary',
      });
      for (final key in textKeys) {
        expect(sent[key], isA<String>(), reason: key);
      }
      expect(sent['is_supportive_care'], isA<bool>());
      expect(sent['glossary'], isA<List<Object?>>());
      expect(sent['cancer_tag'], 'Lung');
    });

    test('tells changed text from unchanged', () {
      final stored = draftDetail().stored;
      expect(stored.sameTextAs(stored), isTrue);
      expect(stored.copyWith(headline: 'Other.').sameTextAs(stored), isFalse);
      expect(
        stored.copyWith(isSupportiveCare: true).sameTextAs(stored),
        isFalse,
      );
      expect(
        stored
            .copyWith(
              glossary: [GlossaryEntry(term: 'Median', definition: 'Other.')],
            )
            .sameTextAs(stored),
        isFalse,
      );
    });

    test('check results carry what public.edit_draft requires', () {
      final sql = _migration();
      final start = sql.indexOf(
        'create function private.draft_check_from_json',
      );
      final body = sql.substring(start, sql.indexOf(r'$$;', start));
      final required = RegExp(r"p_check -> '([a-z_]+)'")
          .allMatches(body)
          .map((m) => m[1]!)
          .toSet();
      final d = draftDetail();
      final check = assessStory(
        draft: d.stored.toDraft(d.primarySourceUrl),
        source: d.candidate.sourceRecord!,
        stage: d.summary.evidenceStage,
        pathway: d.approvalPathway,
        jurisdiction: d.jurisdiction,
        isSupportiveCare: false,
      ).toCheckJson();
      expect(check.keys.toSet(), required);
    });
  });

  group('other rows', () {
    test('EditionRow, RunRow and SourceRow read the desk shapes', () {
      final edition = EditionRow.fromJson({
        'edition_date': '2026-12-15',
        'status': 'published',
        'story_ids': [uuid(1)],
        'requested_story_ids': [uuid(1)],
        'retracted_ids': <Object?>[],
        'key_id': '2026-12',
        'published_at': '2026-12-15T14:09:00+00:00',
        'requested_at': '2026-12-15T13:00:00+00:00',
        'publish_started_at': null,
        'last_error': null,
      });
      expect(edition.date, CalendarDate(2026, 12, 15));
      expect(edition.storyIds, [uuid(1)]);
      final run = RunRow.fromJson({
        'id': 7,
        'job': 'nightly',
        'status': 'succeeded',
        'started_at': '2026-12-15T06:00:00+00:00',
        'finished_at': '2026-12-15T06:20:00+00:00',
        'stop_reason': null,
        'counts': {'drafted': 3},
        'spend_micros': 12345,
        'github_run_id': '99',
      });
      expect(run.counts['drafted'], 3);
      final source = SourceRow.fromJson({
        'id': 'example_journal',
        'name': 'Example Journal',
        'lane': 'journal',
        'enabled': true,
        'consecutive_failures': 2,
        'last_attempt_at': null,
        'last_success_at': null,
        'last_error': 'HTTP 503',
        'last_item_count': null,
      });
      expect(source.consecutiveFailures, 2);
    });
  });
}
