import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

void main() {
  test('keeps plain text as it is', () {
    expect(
      publicText('HTTP 503 from fda_medwatch.'),
      'HTTP 503 from fda_medwatch.',
    );
  });

  test('hides every secret', () {
    expect(
      publicText(
        'key=abc123def456 and again abc123def456',
        secrets: ['abc123def456'],
      ),
      'key=[hidden] and again [hidden]',
    );
  });

  test('ignores an empty secret', () {
    expect(publicText('fine', secrets: ['', '  ']), 'fine');
  });

  test('stays on one line with no control or hidden characters', () {
    expect(
      publicText(
        'one\r\ntwo\t\u001b[31mthree\u202efour\u200bfive\ufe0f\u{e0100}six',
      ),
      'one two [31mthree four fivesix',
    );
  });

  test('cannot give an order to GitHub Actions', () {
    expect(publicText('::error::x'), isNot(contains('::')));
    expect(publicText('a\n::stop-commands::x'), isNot(contains('::')));
    expect(publicText(':::::'), isNot(contains('::')));
    expect(publicText('##[group]x'), isNot(contains('##[')));
  });

  test('cuts long text at the limit', () {
    final text = publicText('a' * 500, maxLength: 20);
    expect(text, '${'a' * 17}...');
    expect(text.runes, hasLength(20));
  });

  test('hides a secret before it cuts', () {
    final text = publicText(
      '${'a' * 15}SECRETSECRET',
      secrets: ['SECRETSECRET'],
      maxLength: 20,
    );
    expect(text, isNot(contains('SEC')));
  });
}
