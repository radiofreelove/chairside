import '../ai/ai_answer_exception.dart';
import '../alerts/alert.dart';

/// Stops a stage of paid or counted calls after two failures in a row.
///
/// A changed model or a revoked key makes every call fail. Without a stop, a
/// run would go through all its calls for nothing.
final class StageBreaker {
  /// Creates a breaker that reports [problem] when it trips.
  StageBreaker(this.problem);

  /// What the owner is told.
  final PipelineProblem problem;

  static const _maxFailuresInARow = 2;

  int _failures = 0;

  /// Whether the stage is over for this run.
  bool get isBroken => _failures >= _maxFailuresInARow;

  /// Runs [ask] and counts whether it gave a usable answer.
  Future<T> watch<T>(Future<T> Function() ask) async {
    try {
      final answer = await ask();
      if (!isBroken) _failures = 0;
      return answer;
    } on AiAnswerException {
      _failures++;
      rethrow;
    }
  }
}
