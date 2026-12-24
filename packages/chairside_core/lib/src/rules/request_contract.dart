import '../spend/spend_caps.dart';
import 'findings.dart';

/// The only model endpoint that may be called with the Gemini key.
const geminiInteractionsUrl =
    'https://generativelanguage.googleapis.com/v1/interactions';

/// The highest `max_output_tokens` that any stage may ask for.
const maxGeminiOutputTokens = 4000;

/// The thinking levels that any stage may ask for.
const allowedThinkingLevels = {'low', 'medium'};

/// Checks a Gemini request just before it is sent.
///
/// The request must switch off storage, bound its output and thinking, carry
/// the key only in a header, go to the stable endpoint, and have the budget
/// guard's approval in [decision]. Messages never repeat a header or a URL.
List<Finding> checkGeminiRequest({
  required Uri url,
  required Map<String, String> headers,
  required Map<String, Object?> body,
  required SpendDecision? decision,
}) {
  final config = body['generation_config'];
  final settings = config is Map<String, Object?>
      ? config
      : const <String, Object?>{};
  final maxTokens = settings['max_output_tokens'];
  final hasKeyHeader = headers.entries.any(
    (entry) =>
        entry.key.toLowerCase() == 'x-goog-api-key' && entry.value.isNotEmpty,
  );
  final problems = [
    if (url.hasQuery) 'the address has a query string',
    if (url.replace(query: '').toString().replaceFirst(RegExp(r'\?$'), '') !=
        geminiInteractionsUrl)
      'the address is not the stable Interactions endpoint',
    if (!hasKeyHeader) 'the key header is missing',
    if (body['store'] != false) 'storage is not switched off',
    if (maxTokens is! int || maxTokens < 1 || maxTokens > maxGeminiOutputTokens)
      'max_output_tokens is missing or too high',
    if (!allowedThinkingLevels.contains(settings['thinking_level']))
      'thinking_level is missing or too high',
    if (body.containsKey('previous_interaction_id'))
      'the request refers to a stored interaction',
    if (decision != SpendDecision.allowed)
      'the budget guard did not approve the call',
  ];
  return [
    for (final problem in problems)
      Finding(
        RuleId.spendOrPrivacyContractViolated,
        'The request was not sent because $problem.',
      ),
  ];
}
