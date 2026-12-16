// Checks the staged App Store listing in config/app_store_listing.json
// against Apple's field limits and the house language rules, so the copy is
// ready the day the App Store Connect record exists. It lives with the site
// tests because both are public copy. See docs/app-store.md.
import 'dart:convert';
import 'dart:io';

import 'package:chairside_rules/chairside_rules.dart';
import 'package:test/test.dart';

late Map<String, Object?> _listing;

String _text(String key) => _listing[key]! as String;

int _length(String text) => text.runes.length;

void main() {
  setUpAll(() {
    _listing = jsonDecode(
      File('../config/app_store_listing.json').readAsStringSync(),
    ) as Map<String, Object?>;
  });

  test('every text field follows the house language rules', () {
    final texts = <String, String>{
      for (final key in [
        'name',
        'name_fallback',
        'subtitle',
        'keywords',
        'promotional_text',
        'description',
        'whats_new',
        'review_notes',
      ])
        key: _text(key),
      for (final (i, shot) in (_listing['screenshots']! as List).indexed)
        'screenshots[$i]': (shot as Map)['caption'] as String,
    };
    for (final MapEntry(:key, :value) in texts.entries) {
      expect(checkLanguage(key, value), isEmpty, reason: key);
    }
  });

  test('fields fit App Store Connect limits', () {
    // Name and subtitle: 30 characters. Promotional text: 170. Description
    // and What's New: 4,000. Keywords: 100 bytes. Screenshots: up to 10.
    expect(_length(_text('name')), lessThanOrEqualTo(30));
    expect(_length(_text('name_fallback')), lessThanOrEqualTo(30));
    expect(_length(_text('subtitle')), lessThanOrEqualTo(30));
    expect(_length(_text('promotional_text')), lessThanOrEqualTo(170));
    expect(_length(_text('description')), lessThanOrEqualTo(4000));
    expect(_length(_text('whats_new')), lessThanOrEqualTo(4000));
    expect(utf8.encode(_text('keywords')).length, lessThanOrEqualTo(100));
    final shots = _listing['screenshots']! as List;
    expect(shots.length, inInclusiveRange(1, 10));
    for (final shot in shots.cast<Map<String, Object?>>()) {
      expect(_length(shot['caption']! as String), lessThanOrEqualTo(40));
      expect(shot['screen'], isA<String>());
    }
  });

  test('keywords follow Apple advice and do not repeat the name', () {
    final keywords = _text('keywords');
    expect(keywords, isNot(contains(', ')), reason: 'no spaces after commas');
    final terms = keywords.split(',');
    expect(terms.toSet().length, terms.length, reason: 'duplicate terms');
    final shown = '${_text('name')} ${_text('subtitle')}'
        .toLowerCase()
        .split(RegExp('[^a-z]+'))
        .toSet();
    for (final term in terms) {
      expect(term, isNotEmpty);
      expect(term, term.toLowerCase());
      expect(shown, isNot(contains(term)), reason: '$term is already indexed');
      expect(term, isNot(anyOf('app', 'news', 'medical')), reason: term);
      expect(
        terms,
        isNot(contains('${term}s')),
        reason: 'plural of $term is redundant',
      );
    }
  });

  test('no competitor names, prices or unverifiable superlatives', () {
    final all = [
      _text('name'),
      _text('subtitle'),
      _text('keywords'),
      _text('promotional_text'),
      _text('description'),
    ].join('\n').toLowerCase();
    for (final word in [
      'outcomes4me',
      'belong',
      'cancer.net',
      'curia',
      'careology',
      r'$',
      'free',
      'best',
      'only app',
      'number one',
      '#1',
      'gemini',
      'google',
    ]) {
      expect(all, isNot(contains(word)), reason: word);
    }
  });

  test('the description carries the care-team reminder and the method', () {
    final description = _text('description');
    expect(description, contains('not medical advice'));
    expect(description, contains('care team'));
    expect(description, contains('readchairside.com/editorial-standards'));
    expect(description, contains('for iPhone and iPad'));
    expect(description, isNot(contains('iPhone app')));
    expect(description, isNot(contains('iPad app')));
  });

  test('links point at readchairside.com pages that exist', () {
    final pages = {
      'support_url': 'https://readchairside.com/support',
      'marketing_url': 'https://readchairside.com/',
      'privacy_policy_url': 'https://readchairside.com/privacy',
      'accessibility_url': 'https://readchairside.com/accessibility',
    };
    for (final MapEntry(:key, :value) in pages.entries) {
      expect(_listing[key], value, reason: key);
    }
  });

  test(
    'the review notes explain the finite edition and the lack of sign-in',
    () {
      final notes = _text('review_notes');
      expect(notes, contains('six'));
      expect(notes, contains('no sign-in'));
      expect(notes, contains('1.4.1'));
      expect(notes, contains('AI assistance'));
    },
  );
}
