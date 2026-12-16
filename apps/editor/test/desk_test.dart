// The Editor's view of the desk's moves and refusals, checked against the
// migration that enforces them.
@TestOn('vm')
library;

import 'dart:io';

import 'package:chairside_editor/src/desk/desk.dart';
import 'package:chairside_model/chairside_model.dart';
import 'package:flutter_test/flutter_test.dart';

/// The statuses public.transition_draft allows each action from, read from
/// the migration.
Map<String, Set<String>> _allowedInMigration() {
  final sql = File(
    '../../supabase/migrations/20261215120000_editor_and_publishing.sql',
  ).readAsStringSync();
  final start = sql.indexOf(
    'create or replace function public.transition_draft',
  );
  final body = sql.substring(start, sql.indexOf(r'$$;', start));
  final pattern = RegExp(
    r"when '([a-z_]+)' then\s+allowed_from := array\[([^\]]*)\]",
  );
  return {
    for (final m in pattern.allMatches(body))
      m[1]!: {for (final s in RegExp(r"'([a-z_]+)'").allMatches(m[2]!)) s[1]!},
  };
}

void main() {
  test('every action the Editor offers is one the desk allows', () {
    final allowed = _allowedInMigration();
    expect(allowed.keys.toSet(), {
      for (final action in DraftAction.values) action.wire,
    });
    for (final status in EditorialStatus.values) {
      for (final retraction in RetractionStatus.values) {
        for (final action in DraftAction.allowedFrom(status, retraction)) {
          expect(
            allowed[action.wire],
            contains(status.wire),
            reason: '${action.wire} from ${status.wire}',
          );
        }
      }
    }
  });

  test('the Editor offers every move the desk allows', () {
    final allowed = _allowedInMigration();
    for (final MapEntry(key: action, value: statuses) in allowed.entries) {
      for (final status in statuses) {
        final offered = DraftAction.allowedFrom(
          EditorialStatus.fromWire(status)!,
          action == 'clear_flag'
              ? RetractionStatus.flagged
              : RetractionStatus.clear,
        ).map((a) => a.wire);
        expect(offered, contains(action), reason: '$action from $status');
      }
    }
  });

  test('approval is offered only before publishing', () {
    expect(
      DraftAction.allowedFrom(
        EditorialStatus.published,
        RetractionStatus.clear,
      ),
      isNot(contains(DraftAction.approve)),
    );
    expect(
      DraftAction.allowedFrom(
        EditorialStatus.published,
        RetractionStatus.retracted,
      ),
      [DraftAction.archive],
    );
  });

  test('reasons are required where the desk requires them', () {
    expect(
      {
        for (final a in DraftAction.values)
          if (a.needsReason) a.wire,
      },
      {'reject', 'retract', 'clear_flag'},
    );
  });

  group('DeskException.fromCode', () {
    test('maps the desk codes', () {
      expect(DeskException.fromCode('CH401', 'm').failure, DeskFailure.signIn);
      expect(
        DeskException.fromCode('42501', 'permission denied').failure,
        DeskFailure.signIn,
      );
      expect(
        DeskException.fromCode('PGRST303', 'JWT expired').failure,
        DeskFailure.signIn,
      );
      expect(DeskException.fromCode('CH409', 'm').failure, DeskFailure.stale);
      expect(
        DeskException.fromCode('CH404', 'm').failure,
        DeskFailure.notFound,
      );
      expect(
        DeskException.fromCode('PGRST116', 'm').failure,
        DeskFailure.notFound,
      );
      final refused = DeskException.fromCode(
        'CH422',
        'This draft has not '
            'passed the gate',
      );
      expect(refused.failure, DeskFailure.refused);
      expect(refused.message, 'This draft has not passed the gate');
      expect(
        DeskException.fromCode(null, 'offline').failure,
        DeskFailure.unavailable,
      );
    });
  });
}
