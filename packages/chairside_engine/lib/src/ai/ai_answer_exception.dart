import '../logging/public_exception.dart';

/// A model gave no answer that can be used.
final class AiAnswerException implements PublicException {
  /// Creates an exception with a [message] that is safe to print.
  const AiAnswerException(this.message, {this.isOutage = false});

  /// What happened, without a word of the model's answer.
  final String message;

  /// Whether the service failed. The same question may work tomorrow.
  final bool isOutage;

  @override
  String toString() => message;
}
