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

  test('gives primary links and dock tools a transparent border', () {
    for (final selector in const [
      '.skip-link',
      '.main-link',
      '.tool > summary',
    ]) {
      final block = RegExp(
        '${RegExp.escape(selector)}'
        r'\s*\{([^{}]*)\}',
      ).firstMatch(code)?[1];
      expect(
        block,
        contains('border: 1.25px solid transparent;'),
        reason: '$selector should declare a transparent structural border',
      );
    }
  });

  test(
    'keeps controls, focus rings, and drawings legible in forced colors',
    () {
      final forced = RegExp(
        r'@media \(forced-colors: active\) \{((?:[^{}]*\{[^{}]*\})*[^{}]*)\}',
      ).firstMatch(code)?[1];
      expect(
        forced,
        isNotNull,
        reason: 'site.css must include @media (forced-colors: active)',
      );
      final block = forced!;

      // Primary and selected controls use Highlight/HighlightText with forced-color-adjust: none.
      for (final selector in const [
        '.skip-link',
        '.main-link',
        '.on',
        '.tool[open] > summary',
        ':checked + .capsule',
      ]) {
        expect(block, contains(selector));
      }
      expect(block, contains('forced-color-adjust: none;'));
      expect(block, contains('border-color: Highlight;'));
      expect(block, contains('background: Highlight;'));
      expect(block, contains('color: HighlightText;'));

      // Focus outlines map to a system color.
      for (final selector in const [
        ':focus-visible',
        '.device :focus-visible',
        ':focus-visible + .capsule',
        '.device:has([name="studio-page"]:focus-visible) :is(.rail, .rest)',
      ]) {
        expect(block, contains(selector));
      }
      expect(
        block,
        matches(RegExp(r'outline-color:\s*(?:Highlight|CanvasText);')),
      );

      // Inline SVG data graphics map strokes and fills to system colors.
      for (final selector in const [
        '.pane',
        '.step',
        '.bar-outline',
        '.bar-lines',
        '.rail-mark',
        '.pane.is-lit',
        '.bar-light',
        '.step.is-met',
      ]) {
        expect(block, contains(selector));
      }
      expect(block, contains('stroke: CanvasText;'));
      expect(block, contains('fill: Highlight;'));
      expect(block, contains('fill: CanvasText;'));

      // Decorative washes and overlays stay hidden and the dock stays solid.
      for (final selector in const [
        '.light',
        '.wash',
        '.device::after',
        '.tool-sheet::after',
        '.dock',
      ]) {
        expect(block, contains(selector));
      }
      expect(block, contains('display: none;'));
      expect(block, contains('background: Canvas;'));
      expect(block, contains('backdrop-filter: none;'));
    },
  );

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
