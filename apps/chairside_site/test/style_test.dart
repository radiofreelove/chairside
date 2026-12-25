import 'dart:convert';
import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:html/parser.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import 'support/build.dart';

void main() {
  final css = File(
    p.join(repositoryRoot().path, 'apps/chairside_site/web/styles/site.css'),
  ).readAsStringSync();
  final code = css.replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '');

  test('takes every color from the design tokens', () {
    expect(
      RegExp(r'#[0-9a-fA-F]{3,8}\b(?=[^{]*;)')
          .allMatches(code)
          .map((m) => m[0]),
      isEmpty,
    );
    expect(code, isNot(matches(RegExp(r'\b(?:rgb|hsl|oklch|lab)a?\('))));
    expect(
      code,
      isNot(matches(RegExp(r':\s*(?:white|black|gr[ae]y|red|blue)\b'))),
    );
  });

  test('loads nothing from another place', () {
    expect(code, isNot(contains('@import')));
    expect(code, isNot(contains('http')));
  });

  test('has no shadows', () {
    expect(code, isNot(contains('box-shadow')));
    expect(code, isNot(contains('text-shadow')));
    expect(code, isNot(contains('drop-shadow')));
  });

  test('draws the dock level, with the same corner on every side', () {
    final radii = [
      for (final rule in RegExp(r'([^{}]*)\{([^{}]*)\}').allMatches(code))
        if (rule[1]!.contains(RegExp(r'\.dock(?![a-z-])[^ ]*\s*$')))
          for (final radius in RegExp(
            r'(border-[a-z-]*radius):\s*([^;]*);',
          ).allMatches(rule[2]!))
            '${radius[1]}: ${radius[2]}',
    ];
    expect(radii, ['border-radius: var(--dock-radius)']);
  });

  test('sets the tools two by two before their words run out of room', () {
    final tokens = DesignTokens.parse(
      File(p.join(repositoryRoot().path, 'config/design_tokens.json'))
          .readAsStringSync(),
    );
    DockLayout layout(double width, double scale) => tokens.dock.layoutFor(
      width: width,
      scale: scale,
      target: tokens.target,
    );
    double width(String choice) {
      final rule = RegExp(
        r'@container phone \(width < ([0-9.]+)rem\) \{\s*'
        '${RegExp.escape(choice)}'
        r'\.tools \{',
      ).firstMatch(code)!;
      return double.parse(rule[1]!) * 16;
    }

    for (final (choice, comfort) in const [
      ('', ComfortSize.standard),
      ('.studio:has(#studio-text-larger:checked) ', ComfortSize.larger),
      ('.studio:has(#studio-text-largest:checked) ', ComfortSize.largest),
    ]) {
      final scale = tokens.textScale.effective(1, comfort);
      expect(layout(width(choice), scale), DockLayout.twoRows);
      expect(layout(width(choice) - 1, scale), DockLayout.stacked);
    }
  });

  test('has a solid dock for readers who ask for less transparency', () {
    final solid = RegExp(
      r'@media \(prefers-reduced-transparency: reduce\) \{\s*'
      r'\.dock \{([^{}]*)\}',
    ).firstMatch(code)?[1];
    expect(solid, contains('background: var(--dock);'));
    expect(solid, contains('backdrop-filter: none;'));
  });

  test('keeps focused controls clear of the dock and rail when scrolling', () {
    final sheetPage = RegExp(r'\.sheet-page\s*\{([^{}]*)\}')
        .firstMatch(code)?[1];
    expect(sheetPage, isNotNull);
    expect(sheetPage, matches(RegExp(r'scroll-padding-top:\s*calc\(')));
    expect(
      sheetPage,
      matches(
        RegExp(r'scroll-padding-bottom:\s*calc\([^;]*var\(--dock-room\)'),
      ),
    );

    final sheetBody = RegExp(r'\.sheet-body\s*\{([^{}]*)\}')
        .firstMatch(code)?[1];
    expect(sheetBody, isNotNull);
    expect(sheetBody, contains('position: relative;'));
    expect(
      sheetBody,
      matches(RegExp(r'scroll-padding-bottom:\s*calc\([^;]*var\(--space-xl\)')),
    );
  });

  test('keeps covered story controls out of the tab order while a tool sheet is open', () {
    final hidden = RegExp(
      r'\.device:has\(\.tool\[open\]\)\s*>\s*fieldset,\s*'
      r'\.device:has\(\.tool\[open\]\)\s*\.sheet-page\s*\{([^{}]*)\}',
    ).firstMatch(code)?[1];
    expect(hidden, contains('visibility: hidden;'));

    final visibleHeader = RegExp(
      r'\.device:has\(\.tool\[open\]\)\s*\.sheet-page\s*>\s*'
      r':is\(\.masthead,\s*\.running-head,\s*\.rail\)\s*\{([^{}]*)\}',
    ).firstMatch(code)?[1];
    expect(visibleHeader, contains('visibility: visible;'));
  });

  test('moves only for readers who have not asked for less motion', () {
    final outside = code.replaceAll(
      RegExp(
        r'@media \(prefers-reduced-motion: no-preference\) \{(?:[^{}]*'
        r'\{(?:[^{}]*\{[^{}]*\})*[^{}]*\})*[^{}]*\}',
      ),
      '',
    );
    expect(outside, isNot(contains('animation:')));
    expect(outside, isNot(contains('scroll-behavior')));
    for (final match in RegExp(r'transition:[^;]*;').allMatches(outside)) {
      expect(match[0], contains('var(--motion-'));
    }
  });

  test('uses only tokens that exist', () {
    final tokens = File(
      p.join(
        repositoryRoot().path,
        'apps/chairside_site/web/styles/tokens.g.css',
      ),
    ).readAsStringSync();
    final defined = {
      for (final match in RegExp(
        r'(--[a-z0-9-]+)\s*:',
      ).allMatches('$tokens$code'))
        match[1],
    };
    final used = {
      for (final match in RegExp(r'var\((--[a-z0-9-]+)').allMatches(code))
        match[1],
    };
    expect(used.difference(defined), isEmpty);
  });

  test(
    'styles only classes that a page uses, and every class it uses',
    () async {
      final used = <String>{};
      for (final launch in launchStates.values) {
        final site = await build(
          launch,
          corrections: CorrectionsLog.fromJson({
            'format': 'chairside.corrections',
            'version': 1,
            'entries': [
              {
                'kind': 'retraction',
                'date': '2027-03-01',
                'story_id': '5b0e6c52-7a1f-4d0e-9c1b-2f6a8d3e4b01',
                'headline': 'A trial.',
                'note': 'The journal withdrew the paper.',
                'source_url': 'https://doi.org/10.1000/one',
              },
            ],
          }),
        );
        for (final MapEntry(key: path, value: bytes) in site.entries) {
          if (!path.endsWith('.html')) continue;
          for (final element in parse(
            utf8.decode(bytes),
          ).querySelectorAll('[class]')) {
            used.addAll(element.classes);
          }
        }
      }
      final styled = {
        for (final match in RegExp(r'\.([a-z][a-z0-9-]*)').allMatches(
          // Decimals and file names are not classes.
          code.replaceAll(RegExp(r'\{[^{}]*\}'), '{}'),
        ))
          match[1]!,
      };
      expect(styled.difference(used), isEmpty, reason: 'styled but never used');
      expect(used.difference(styled), isEmpty, reason: 'used but never styled');
    },
  );
}
