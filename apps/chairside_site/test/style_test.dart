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

      for (final selector in const [
        ':focus-visible',
        '.device :focus-visible',
        ':focus-visible + .capsule',
        '.turn:focus-visible',
      ]) {
        expect(block, contains(selector));
      }
      expect(
        block,
        matches(RegExp(r'outline-color:\s*(?:Highlight|CanvasText);')),
      );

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

  test('yields the background story cleanly while a tool sheet is open', () {
    final hidden = RegExp(
      r'\.device:has\(\.tool\[open\]\)\s*\.sheet-page\s*\{([^{}]*)\}',
    ).firstMatch(code)?[1];
    expect(hidden, contains('visibility: hidden;'));
    expect(hidden, contains('pointer-events: none;'));

    expect(
      code,
      isNot(
        matches(
          RegExp(r'\.device:has\(\.tool\[open\]\)\s*\.sheet-page\s*>\s*\*'),
        ),
      ),
    );
    expect(
      code,
      isNot(
        matches(
          RegExp(r'\.device:has\(\.tool\[open\]\)\s*\.sheet-page\s*:is\('),
        ),
      ),
    );
    expect(
      code,
      isNot(matches(RegExp(r'\.device:has\(\.tool\[open\]\)::before'))),
    );
  });

  test(
    'styles active Filter and Visit prep dock cues and filtered end card',
    () {
      final activeDock = RegExp(
        r'\.device:has\(#studio-topic-1:checked,\s*#studio-topic-2:checked\)\s*'
        r'\.tool-filter:not\(\[open\]\)\s*>\s*summary,\s*'
        r'\.device:has\(\[name="studio-save"\]:checked\)\s*'
        r'\.tool-visit:not\(\[open\]\)\s*>\s*summary\s*\{([^{}]*)\}',
      ).firstMatch(code)?[1];
      expect(activeDock, isNotNull);
      expect(activeDock, contains('border-color: var(--control-border);'));
      expect(activeDock, contains('background: var(--wash);'));

      expect(code, contains('.filter-one'));
      expect(code, contains('.filter-two'));
      expect(code, contains('.visit-one'));
      expect(code, contains('.visit-two'));
      expect(code, contains('.rest-all'));
      expect(code, contains('.rest-filtered'));

      final forced = RegExp(
        r'@media \(forced-colors: active\) \{((?:[^{}]*\{[^{}]*\})*[^{}]*)\}',
      ).firstMatch(code)?[1];
      expect(forced, isNotNull);
      expect(forced, contains('.tool-filter:not([open])'));
      expect(forced, contains('.tool-visit:not([open])'));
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
    expect(outside, isNot(matches(RegExp(r'(?<![a-z-])scroll-behavior\b'))));
    for (final match in RegExp(r'transition:[^;]*;').allMatches(outside)) {
      expect(match[0], contains('var(--motion-'));
    }
  });

  test('lets readers resize text and scroll the phone and end card', () {
    expect(
      code,
      isNot(matches(RegExp(r'(?:-webkit-)?text-size-adjust\s*:\s*none\b'))),
    );

    String ruleBody(RegExp selector) {
      final matches = [
        for (final rule in RegExp(r'([^{}]*)\{([^{}]*)\}').allMatches(code))
          if (selector.hasMatch(rule[1]!.trim())) rule[2]!,
      ];
      expect(matches, isNotEmpty, reason: 'missing rule for $selector');
      return matches.join('\n');
    }

    final device = ruleBody(RegExp(r'^\.device$'));
    expect(device, contains('container: phone / size;'));
    expect(
      device,
      matches(RegExp(r'height:\s*clamp\(28rem,\s*88vh,\s*47rem\);')),
    );
    expect(
      device,
      matches(RegExp(r'height:\s*clamp\(28rem,\s*88svh,\s*47rem\);')),
    );
    expect(device, isNot(matches(RegExp(r'overflow-wrap:\s*normal\b'))));
    expect(device, matches(RegExp(r'overflow-wrap:\s*anywhere;')));
    for (final minHeight in RegExp(
      r'min-height\s*:\s*([^;]+);',
    ).allMatches(device)) {
      expect(minHeight[1]!.trim(), matches(RegExp(r'^min\(.*\bs?vh\b')));
    }

    final pageEnd = ruleBody(RegExp(r'^\.page-end$'));
    expect(pageEnd, contains('flex-direction: column;'));

    final activePageEnd = ruleBody(RegExp(r'^\.page-end:target$'));
    expect(activePageEnd, contains('display: flex;'));

    final activeStory = ruleBody(
      RegExp(r'\.sheet-page:not\(\.page-end\):target$'),
    );
    expect(activeStory, contains('display: block;'));

    final rest = ruleBody(RegExp(r'^\.rest$'));
    expect(rest, isNot(matches(RegExp(r'position\s*:\s*absolute\b'))));
    expect(rest, isNot(matches(RegExp(r'\b(?:inset|bottom)\s*:'))));
    expect(rest, contains('position: relative;'));
    expect(rest, contains('margin-top: auto;'));
  });

  test('uses only tokens that exist, and uses every property it defines', () {
    final tokens = File(
      p.join(
        repositoryRoot().path,
        'apps/chairside_site/web/styles/tokens.g.css',
      ),
    ).readAsStringSync();
    final localDefined = {
      for (final match in RegExp(r'(--[a-z0-9-]+)\s*:').allMatches(code))
        match[1],
    };
    final defined = {
      for (final match in RegExp(r'(--[a-z0-9-]+)\s*:').allMatches(tokens))
        match[1],
      ...localDefined,
    };
    final used = {
      for (final match in RegExp(r'var\((--[a-z0-9-]+)').allMatches(code))
        match[1],
    };
    expect(used.difference(defined), isEmpty, reason: 'used but never defined');
    expect(
      localDefined.difference(used),
      isEmpty,
      reason: 'defined in site.css but never used',
    );
  });

  test('keeps native table display and scrolls in a wrapper', () {
    final tableRules = [
      for (final rule in RegExp(r'([^{}]*)\{([^{}]*)\}').allMatches(code))
        if (rule[1]!.trim() == 'table') rule[2]!,
    ];
    expect(tableRules, isNotEmpty);
    for (final body in tableRules) {
      expect(body, isNot(contains('display: block')));
      expect(body, isNot(contains('overflow-x:')));
    }
    final wrapperRule = RegExp(r'\.table-scroll\s*\{([^{}]*)\}')
        .firstMatch(code)?[1];
    expect(wrapperRule, contains('overflow-x: auto;'));
  });

  test('keeps the first story readable inside short phone frames', () {
    final compact = RegExp(
      r'@container phone \(height < 36rem\) \{((?:[^{}]*\{[^{}]*\})*[^{}]*)\}',
    ).firstMatch(code)?[1];
    expect(
      compact,
      isNotNull,
      reason: 'site.css must include @container phone (height < 36rem)',
    );
    final block = compact!;

    final rail = RegExp(r'\.rail\s*\{([^{}]*)\}').firstMatch(block)?[1];
    expect(rail, contains('position: static;'));
    expect(rail, contains('var(--space-m)'));
    expect(rail, contains('var(--space-s)'));

    final masthead = RegExp(r'\.masthead\s*\{([^{}]*)\}').firstMatch(block)?[1];
    expect(masthead, contains('var(--space-m)'));

    final story = RegExp(r'\.story\s*\{([^{}]*)\}').firstMatch(block)?[1];
    expect(story, contains('var(--gutter-compact)'));

    final largestMasthead = RegExp(
      r'\.studio:has\(#studio-text-largest:checked\)\s+\.masthead-name\s*'
      r'\{([^{}]*)\}',
    ).firstMatch(block)?[1];
    expect(largestMasthead, isNotNull);
    expect(largestMasthead, contains('font-size:'));

    final fade = RegExp(r'\.device::after\s*\{([^{}]*)\}')
        .firstMatch(block)?[1];
    expect(fade, isNotNull);
    expect(fade, contains('height:'));
    expect(fade, isNot(contains('7rem')));
  });

  test('keeps tool sheets usable and wraps masthead and figures in narrow or short frames', () {
    final shortSheet = RegExp(
      r'@container phone \(height < 32rem\) \{((?:[^{}]*\{[^{}]*\})*[^{}]*)\}',
    ).firstMatch(code)?[1];
    expect(
      shortSheet,
      isNotNull,
      reason: 'site.css must include @container phone (height < 32rem)',
    );
    final toolSheet = RegExp(r'\.tool-sheet\s*\{([^{}]*)\}')
        .firstMatch(shortSheet!)?[1];
    expect(toolSheet, contains('max-height: calc(100cqh - 2.5rem);'));

    final sheetBody = RegExp(r'\.sheet-body\s*\{([^{}]*)\}')
        .firstMatch(shortSheet)?[1];
    expect(sheetBody, contains('padding-block: var(--space-l);'));

    final mastheadChildren = RegExp(r'\.masthead\s*>\s*\*\s*\{([^{}]*)\}')
        .firstMatch(code)?[1];
    expect(mastheadChildren, contains('min-width: 0;'));

    final figureChildren = RegExp(r'\.figure\s*>\s*\*\s*\{([^{}]*)\}')
        .firstMatch(code)?[1];
    expect(figureChildren, contains('min-width: 0;'));

    final narrow = RegExp(
      r'@container phone \(width < 20rem\) \{((?:[^{}]*\{[^{}]*\})*[^{}]*)\}',
    ).firstMatch(code)?[1];
    expect(
      narrow,
      isNotNull,
      reason: 'site.css must include @container phone (width < 20rem)',
    );
    final narrowMasthead = RegExp(r'\.masthead\s*\{([^{}]*)\}')
        .firstMatch(narrow!)?[1];
    expect(narrowMasthead, contains('grid-template-columns: minmax(0, 1fr);'));

    final narrowFigures = RegExp(r'\.figures\s*\{([^{}]*)\}')
        .firstMatch(narrow)?[1];
    expect(narrowFigures, contains('grid-template-columns: minmax(0, 1fr);'));

    final narrowCaption = RegExp(r'\.figure-caption\s*\{([^{}]*)\}')
        .firstMatch(narrow)?[1];
    expect(narrowCaption, contains('grid-column: 1;'));
  });

  test(
    'keeps the inner-page sidebar sticky and scrollable on wide screens',
    () {
      expect(
        code,
        isNot(matches(RegExp(r'@media[^{]*min-height:\s*54rem'))),
        reason: 'sticky .flap-text must not be gated behind min-height: 54rem',
      );

      expect(
        code,
        isNot(matches(RegExp(r'@media\s*\(min-width:\s*60rem\)'))),
        reason: 'wide-viewport rules must be scoped to screen',
      );

      final wide = RegExp(
        r'@media screen and \(min-width: 60rem\) \{((?:[^{}]*\{[^{}]*\})*[^{}]*)\}',
      ).firstMatch(code)?[1];
      expect(
        wide,
        isNotNull,
        reason: 'site.css must include @media screen and (min-width: 60rem)',
      );

      final flapText = RegExp(r'\.flap-text\s*\{([^{}]*)\}')
          .firstMatch(wide!)?[1];
      expect(
        flapText,
        isNotNull,
        reason: '.flap-text must be styled inside @media screen and (min-width: 60rem)',
      );

      expect(flapText, contains('position: sticky;'));
      expect(flapText, contains('top: var(--space-xxl);'));
      expect(
        flapText,
        contains('max-height: calc(100vh - var(--space-xxl) * 2);'),
      );
      expect(
        flapText,
        contains('max-height: calc(100svh - var(--space-xxl) * 2);'),
      );
      expect(flapText, contains('overflow-y: auto;'));
      expect(flapText, contains('overscroll-behavior-y: contain;'));
      expect(flapText, contains('align-content: start;'));
      expect(flapText, contains('padding: var(--space-s);'));
      expect(flapText, contains('margin: calc(-1 * var(--space-s));'));
    },
  );

  test(
    'clears root tint, hides disclosure chevrons, and prints FAQ answers',
    () {
      final printBlock = RegExp(
        r'@media print \{((?:[^{}]*\{[^{}]*\})*[^{}]*)\}',
      ).firstMatch(code)?[1];
      expect(
        printBlock,
        isNotNull,
        reason: 'site.css must include @media print',
      );

      expect(
        printBlock,
        matches(RegExp(r'\bhtml\b[^{]*\{[^}]*background:\s*none;')),
        reason: '@media print must reset html background to none',
      );
      expect(
        printBlock,
        matches(RegExp(r'\.unfold\b[^{]*\{[^}]*display:\s*none;')),
        reason: '@media print must hide .unfold disclosure chevrons',
      );

      final detailsRule = RegExp(r'\.text details\s*\{([^{}]*)\}')
          .firstMatch(printBlock!)?[1];
      expect(
        detailsRule,
        contains('break-inside: avoid;'),
        reason: '@media print must avoid page breaks inside .text details',
      );

      final summaryRule = RegExp(r'\.text summary\s*\{([^{}]*)\}')
          .firstMatch(printBlock)?[1];
      expect(
        summaryRule,
        contains('break-after: avoid;'),
        reason: '@media print must keep .text summary paired with its answer',
      );

      final detailsContentRule = RegExp(
        r'\.text details::details-content\s*\{([^{}]*)\}',
      ).firstMatch(printBlock)?[1];
      expect(
        detailsContentRule,
        contains('display: block;'),
        reason: '@media print must expand .text details::details-content',
      );
      expect(
        detailsContentRule,
        contains('content-visibility: visible;'),
        reason: '@media print must make .text details::details-content visible',
      );
    },
  );

  test(
    'constrains desktop grid tracks and gutters so 200% text does not overflow',
    () {
      final wide = RegExp(
        r'@media screen and \(min-width: 60rem\) '
        r'\{((?:[^{}]*\{[^{}]*\})*[^{}]*)\}',
      ).firstMatch(code)?[1];
      expect(
        wide,
        isNotNull,
        reason: 'site.css must include @media screen and (min-width: 60rem)',
      );
      final block = wide!;

      String wideRule(RegExp selector) {
        final matches = [
          for (final rule in RegExp(r'([^{}]*)\{([^{}]*)\}').allMatches(block))
            if (selector.hasMatch(rule[1]!.trim())) rule[2]!,
        ];
        expect(matches, isNotEmpty, reason: 'missing wide rule for $selector');
        return matches.join('\n');
      }

      final body = wideRule(RegExp(r'^body$'));
      expect(
        body,
        contains('--edge: max(min(4.5rem, 7vw), calc(50vw - 35rem));'),
      );

      final spread = wideRule(RegExp(r'^\.spread$'));
      expect(
        spread,
        contains('grid-template-columns: minmax(0, 1fr) minmax(0, 1fr);'),
      );

      final spreadLit = wideRule(RegExp(r'^\.spread \.lit$'));
      expect(spreadLit, contains('padding-right: min(2.5rem, 4vw);'));

      final spreadShade = wideRule(RegExp(r'^\.spread \.shade$'));
      expect(spreadShade, contains('padding-left: min(4.5rem, 7vw);'));

      final inner = wideRule(RegExp(r'^\.inner$'));
      expect(
        inner,
        contains('grid-template-columns: var(--flap) minmax(0, 1fr);'),
      );

      final bodyInner = wideRule(RegExp(r'^body:has\(\.inner\)$'));
      expect(
        bodyInner,
        contains('--edge: clamp(min(2.5rem, 4vw), 5vw, 5.5rem);'),
      );
      expect(
        bodyInner,
        contains('--flap: clamp(min(21rem, 36vw), 36vw, 36rem);'),
      );
      expect(bodyInner, contains('var(--fold) var(--flap),'));
      expect(bodyInner, contains('var(--page) var(--flap)'));
      expect(
        bodyInner,
        isNot(contains('var(--fold) clamp(')),
        reason: 'body:has(.inner) gradient should reuse var(--flap)',
      );

      final flap = wideRule(RegExp(r'^\.flap$'));
      expect(flap, contains('padding-right: min(3rem, 5vw);'));

      final text = wideRule(RegExp(r'^\.text$'));
      expect(text, contains('padding-left: min(5rem, 8vw);'));

      for (final selector in const ['.spread', '.flap', '.text']) {
        final combined = [
          for (final rule in RegExp(r'([^{}]*)\{([^{}]*)\}').allMatches(code))
            if (rule[1]!.split(',').map((s) => s.trim()).contains(selector))
              rule[2]!,
        ].join('\n');
        expect(
          combined,
          matches(RegExp(r'overflow-wrap:\s*(?:anywhere|break-word);')),
          reason: '$selector must wrap long words inside shrunk grid tracks',
        );
      }
    },
  );

  test('keeps the desktop hero pinned during sample phone page turns', () {
    final desktopTall = RegExp(
      r'@media screen and \(min-width: 60rem\) and \(min-height: 46rem\) '
      r'\{((?:[^{}]*\{[^{}]*\})*[^{}]*)\}',
    ).firstMatch(code)?[1];
    expect(
      desktopTall,
      isNotNull,
      reason:
          'site.css must include '
          '@media screen and (min-width: 60rem) and (min-height: 46rem)',
    );

    final heroSheetPage = RegExp(r'\.hero \.sheet-page\s*\{([^{}]*)\}')
        .firstMatch(desktopTall!)?[1];
    expect(
      heroSheetPage,
      isNotNull,
      reason:
          '.hero .sheet-page must be styled inside '
          '@media screen and (min-width: 60rem) and (min-height: 46rem)',
    );
    expect(heroSheetPage, contains('scroll-margin-top: 100vh;'));
    expect(heroSheetPage, contains('scroll-margin-top: 100svh;'));

    final baseSheetPage = RegExp(r'(?:^|\n)\.sheet-page\s*\{([^{}]*)\}')
        .firstMatch(code)?[1];
    expect(
      baseSheetPage,
      isNotNull,
      reason: 'site.css must keep the base .sheet-page rule',
    );
    expect(baseSheetPage, contains('scroll-margin-top: var(--space-xxl);'));
  });

  test('contains footer grids and guards two-column phone masthead by width', () {
    String rulesFor(String selector) {
      final matches = [
        for (final rule in RegExp(r'([^{}]*)\{([^{}]*)\}').allMatches(code))
          if (rule[1]!.split(',').map((s) => s.trim()).contains(selector))
            rule[2]!,
      ];
      expect(matches, isNotEmpty, reason: 'missing rule for $selector');
      return matches.join('\n');
    }

    for (final selector in const ['.site-footer > *', '.publisher > *']) {
      expect(
        rulesFor(selector),
        contains('min-width: 0;'),
        reason: '$selector must allow grid tracks to shrink',
      );
    }

    for (final selector in const ['.publisher p', '.publisher a']) {
      expect(
        rulesFor(selector),
        contains('overflow-wrap: anywhere;'),
        reason: '$selector must wrap long contact addresses at 200% zoom',
      );
    }

    for (final selector in const ['.masthead', '.masthead > p']) {
      final body = rulesFor(selector);
      expect(
        body,
        contains('min-width: 0;'),
        reason: '$selector must allow grid items to shrink inside .device',
      );
      expect(
        body,
        matches(RegExp(r'overflow-wrap:\s*(?:break-word|anywhere);')),
        reason: '$selector must wrap enlarged text inside .device',
      );
    }

    final shortOnly = RegExp(
      r'@container phone \(height < 36rem\) \{((?:[^{}]*\{[^{}]*\})*[^{}]*)\}',
    ).firstMatch(code)?[1];
    expect(shortOnly, isNotNull);
    expect(
      shortOnly,
      isNot(contains('grid-template-columns: 1fr auto;')),
      reason:
          'short-only phone query must not force two masthead columns '
          'without a container width guard',
    );

    final shortAndWide = RegExp(
      r'@container phone \(height < 36rem\) and \(width >= 20rem\) '
      r'\{((?:[^{}]*\{[^{}]*\})*[^{}]*)\}',
    ).firstMatch(code)?[1];
    expect(
      shortAndWide,
      isNotNull,
      reason:
          'site.css must guard two-column .masthead behind '
          '@container phone (height < 36rem) and (width >= 20rem)',
    );

    final guardedMasthead = RegExp(r'\.masthead\s*\{([^{}]*)\}')
        .firstMatch(shortAndWide!)?[1];
    expect(guardedMasthead, contains('grid-template-columns: 1fr auto;'));

    final guardedFullWidth = RegExp(
      r'\.masthead-line,\s*\.masthead-notice\s*\{([^{}]*)\}',
    ).firstMatch(shortAndWide)?[1];
    expect(guardedFullWidth, contains('grid-column: 1 / -1;'));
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
