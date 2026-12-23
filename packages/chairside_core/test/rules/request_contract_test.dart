import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

Map<String, Object?> body() => {
  'model': 'gemini-helium',
  'store': false,
  'system_instruction': 'Write.',
  'input': 'Text.',
  'generation_config': {'thinking_level': 'medium', 'max_output_tokens': 2400},
  'response_format': {
    'type': 'text',
    'mime_type': 'application/json',
    'schema': {'type': 'object'},
  },
};

final endpoint = Uri.parse(
  'https://generativelanguage.googleapis.com/v1/interactions',
);

List<Finding> check({
  Uri? url,
  Map<String, String> headers = const {
    'content-type': 'application/json',
    'x-goog-api-key': 'test-key-never-real',
  },
  Map<String, Object?>? json,
  SpendDecision? decision = SpendDecision.allowed,
}) => checkGeminiRequest(
  url: url ?? endpoint,
  headers: headers,
  body: json ?? body(),
  decision: decision,
);

void main() {
  test('a request that follows the contract passes', () {
    expect(check(), isEmpty);
    expect(
      check(headers: const {'X-Goog-Api-Key': 'test-key-never-real'}),
      isEmpty,
    );
  });

  void violates(List<Finding> findings, String reason) => expect(
    findings.map((finding) => finding.rule),
    contains(RuleId.spendOrPrivacyContractViolated),
    reason: reason,
  );

  test('storage must be switched off explicitly', () {
    violates(check(json: body()..remove('store')), 'missing');
    violates(check(json: body()..['store'] = true), 'true');
    violates(check(json: body()..['store'] = 'false'), 'text');
  });

  test('output and thinking must be bounded', () {
    for (final config in <Object?>[
      null,
      <String, Object?>{},
      {'thinking_level': 'medium'},
      {'max_output_tokens': 2400},
      {'thinking_level': 'medium', 'max_output_tokens': 0},
      {'thinking_level': 'medium', 'max_output_tokens': 2401},
      {'thinking_level': 'high', 'max_output_tokens': 2400},
    ]) {
      violates(check(json: body()..['generation_config'] = config), '$config');
    }
  });

  // Nothing in this repository may look like a key in an address, not even a
  // test, so this one is put together from its parts.
  final keyInAddress = Uri.parse(endpoint)
      .replace(queryParameters: {'key': 'test-key-never-real'});

  test('the key travels only in the header', () {
    violates(check(url: keyInAddress), 'query');
    violates(check(url: Uri.parse('$endpoint?alt=json')), 'any query');
    violates(check(headers: const {}), 'no header');
    violates(check(headers: const {'x-goog-api-key': ''}), 'empty header');
  });

  test('only the stable endpoint is allowed', () {
    violates(
      check(url: Uri.parse('http://generativelanguage.googleapis.com/v1/x')),
      'http',
    );
    violates(
      check(url: Uri.parse('https://example.org/v1/interactions')),
      'host',
    );
    violates(
      check(
        url: Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/interactions',
        ),
      ),
      'beta',
    );
  });

  test('the budget guard must have said yes', () {
    violates(check(decision: null), 'never asked');
    for (final decision in SpendDecision.values) {
      if (decision == SpendDecision.allowed) continue;
      violates(check(decision: decision), decision.name);
    }
  });

  test('a message never repeats the key', () {
    final findings = check(url: keyInAddress, json: body()..['store'] = true);
    expect(findings, hasLength(greaterThan(1)));
    expect('$findings', isNot(contains('test-key-never-real')));
  });
}
