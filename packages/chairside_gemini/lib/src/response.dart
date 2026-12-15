import 'usage.dart';

/// The text and usage returned by one `generateContent` call.
final class GenerateResult {
  const GenerateResult({
    required this.text,
    required this.usage,
    this.finishReason,
    this.modelVersion,
    this.blockReason,
  });

  /// Text of the first candidate, with its parts joined. Thought parts are
  /// left out.
  final String text;

  final TokenUsage usage;

  /// For example `STOP` or `MAX_TOKENS`.
  final String? finishReason;

  /// The exact model version that served the call, as reported by the API.
  final String? modelVersion;

  /// Set when the prompt itself was blocked and no candidate was returned.
  final String? blockReason;

  /// Whether the model finished normally with some text.
  bool get completed =>
      blockReason == null && finishReason == 'STOP' && text.isNotEmpty;
}

/// Reads a `GenerateContentResponse` object.
GenerateResult parseGenerateResponse(Map<String, Object?> json) {
  final usageJson = json['usageMetadata'];
  final usage = usageJson is Map<String, Object?>
      ? TokenUsage.fromUsageMetadata(usageJson)
      : TokenUsage.zero;
  final candidates = json['candidates'];
  var text = '';
  String? finishReason;
  if (candidates is List<Object?> && candidates.isNotEmpty) {
    final first = candidates.first;
    if (first is Map<String, Object?>) {
      final reason = first['finishReason'];
      finishReason = reason is String ? reason : null;
      final content = first['content'];
      if (content is Map<String, Object?>) {
        final parts = content['parts'];
        if (parts is List<Object?>) {
          text = parts
              .whereType<Map<String, Object?>>()
              .where((part) => part['thought'] != true)
              .map((part) => part['text'])
              .whereType<String>()
              .join();
        }
      }
    }
  }
  final feedback = json['promptFeedback'];
  final block = feedback is Map<String, Object?>
      ? feedback['blockReason']
      : null;
  final version = json['modelVersion'];
  return GenerateResult(
    text: text,
    usage: usage,
    finishReason: finishReason,
    modelVersion: version is String ? version : null,
    blockReason: block is String ? block : null,
  );
}
