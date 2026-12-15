import 'package:chairside_gemini/chairside_gemini.dart';
import 'package:test/test.dart';

void main() {
  final guard = SpendGuard();
  final dollar = dollarsToMicros(1);

  test(r'defaults to $25 pause, $30 stop and $40 cap', () {
    expect(guard.pauseScheduledAtMicros, 25 * dollar);
    expect(guard.stopAllAtMicros, 30 * dollar);
    expect(guard.monthlyCapMicros, 40 * dollar);
  });

  test('allows everything well under the limits', () {
    for (final kind in CallKind.values) {
      final decision = guard.check(
        monthToDateMicros: 5 * dollar,
        estimatedMicros: dollar,
        kind: kind,
      );
      expect(decision.allowed, isTrue, reason: kind.name);
      expect(decision.reason, contains(r'$6.00'));
    }
  });

  test(r'pauses scheduled work past $25 but lets the editor through', () {
    final scheduled = guard.check(
      monthToDateMicros: 24 * dollar,
      estimatedMicros: 2 * dollar,
      kind: CallKind.scheduled,
    );
    expect(scheduled.allowed, isFalse);
    expect(scheduled.reason, startsWith('Scheduled work paused'));

    final editor = guard.check(
      monthToDateMicros: 24 * dollar,
      estimatedMicros: 2 * dollar,
      kind: CallKind.editorRequest,
    );
    expect(editor.allowed, isTrue);
  });

  test('a call that lands exactly on a limit is allowed', () {
    expect(
      guard
          .check(
            monthToDateMicros: 24 * dollar,
            estimatedMicros: dollar,
            kind: CallKind.scheduled,
          )
          .allowed,
      isTrue,
    );
  });

  test(r'stops every kind of call past $30', () {
    for (final kind in CallKind.values) {
      final decision = guard.check(
        monthToDateMicros: 30 * dollar,
        estimatedMicros: 1,
        kind: kind,
      );
      expect(decision.allowed, isFalse, reason: kind.name);
      expect(decision.reason, startsWith('Hard stop'));
    }
  });

  test('rejects impossible limits and negative inputs', () {
    expect(
      () => SpendGuard(pauseScheduledAtMicros: 31 * dollar),
      throwsArgumentError,
    );
    expect(() => SpendGuard(stopAllAtMicros: 40 * dollar), throwsArgumentError);
    expect(
      () => guard.check(
        monthToDateMicros: -1,
        estimatedMicros: 0,
        kind: CallKind.scheduled,
      ),
      throwsArgumentError,
    );
  });
}
