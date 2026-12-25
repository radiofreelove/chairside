import 'dart:convert';
import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

import 'support/repository.dart';

String _tokenFile() =>
    File('${repositoryRoot()}/config/design_tokens.json').readAsStringSync();

Map<String, Object?> _tokenJson() =>
    jsonDecode(_tokenFile()) as Map<String, Object?>;

/// Follows [path] into nested objects and replaces the last value.
void _set(Map<String, Object?> json, String path, Object? value) {
  final steps = path.split('/');
  var here = json;
  for (final step in steps.take(steps.length - 1)) {
    here = here[step]! as Map<String, Object?>;
  }
  if (!here.containsKey(steps.last)) throw StateError('No token at $path.');
  here[steps.last] = value;
}

/// The committed tokens with one value damaged.
DesignTokens _broken(String path, Object? value) {
  final json = _tokenJson();
  _set(json, path, value);
  return DesignTokens.parse(jsonEncode(json));
}

Set<TokenRule> _rulesFor(DesignTokens tokens) => {
  for (final finding in validateDesignTokens(tokens)) finding.rule,
};

void main() {
  group('color math', () {
    test('reads and writes six-digit hex colors', () {
      final color = RgbColor.parse('#2F2131');
      expect([color.red, color.green, color.blue], [0x2F, 0x21, 0x31]);
      expect(color.hex, '#2F2131');
      expect(color, const RgbColor(0x2F, 0x21, 0x31));
    });

    test('refuses anything but six uppercase digits after a hash', () {
      for (final bad in ['2F2131', '#2f2131', '#FFF', '#2F21311', '#GG0000']) {
        expect(() => RgbColor.parse(bad), throwsFormatException, reason: bad);
      }
    });

    test('matches the luminance values that WCAG 2.2 defines', () {
      expect(relativeLuminance(const RgbColor(0, 0, 0)), 0);
      expect(
        relativeLuminance(const RgbColor(255, 255, 255)),
        closeTo(1, 1e-12),
      );
      expect(
        relativeLuminance(const RgbColor(255, 0, 0)),
        closeTo(0.2126, 1e-12),
      );
      expect(
        relativeLuminance(const RgbColor(0, 255, 0)),
        closeTo(0.7152, 1e-12),
      );
      expect(
        relativeLuminance(const RgbColor(0, 0, 255)),
        closeTo(0.0722, 1e-12),
      );
    });

    test('gives the same contrast in either order', () {
      final white = RgbColor.parse('#FFFFFF');
      final gray = RgbColor.parse('#767676');
      expect(contrastRatio(white, gray), closeTo(4.54, 0.005));
      expect(contrastRatio(gray, white), contrastRatio(white, gray));
      expect(
        contrastRatio(white, RgbColor.parse('#000000')),
        closeTo(21, 1e-9),
      );
    });

    test('puts the blue ceiling at 0.08 above the larger of red and green', () {
      expect(passesBlueCeiling(const RgbColor(100, 90, 120)), isTrue);
      expect(passesBlueCeiling(const RgbColor(100, 90, 121)), isFalse);
      expect(passesBlueCeiling(const RgbColor(90, 100, 120)), isTrue);
      expect(passesBlueCeiling(RgbColor.parse('#EAF3FB')), isTrue);
      expect(passesBlueCeiling(RgbColor.parse('#CFE2F9')), isFalse);
    });

    test('mixes a translucent color over what is behind it', () {
      const over = RgbColor(200, 100, 0);
      const under = RgbColor(0, 100, 200);
      expect(blendColors(over, under, 1), over);
      expect(blendColors(over, under, 0), under);
      expect(blendColors(over, under, 0.5), const RgbColor(100, 100, 100));
    });
  });

  group('the committed tokens', () {
    final tokens = DesignTokens.parse(_tokenFile());

    test('break no rule', () {
      expect(validateDesignTokens(tokens), isEmpty);
    });

    test('define four app palettes and four matching web palettes', () {
      expect(tokens.palettes.keys, PaletteId.values);
      expect(tokens.webPalettes.keys, PaletteId.values);
      expect(PaletteId.values.map((id) => id.wire), [
        'daylight',
        'evening',
        'daylight_high_contrast',
        'evening_high_contrast',
      ]);
    });

    test('choose a palette from the look and the contrast setting', () {
      expect(
        PaletteId.of(dark: false, highContrast: false),
        PaletteId.daylight,
      );
      expect(PaletteId.of(dark: true, highContrast: false), PaletteId.evening);
      expect(
        PaletteId.of(dark: false, highContrast: true),
        PaletteId.daylightHighContrast,
      );
      expect(
        PaletteId.of(dark: true, highContrast: true),
        PaletteId.eveningHighContrast,
      );
    });

    test('give the website its own type, growing with the window', () {
      expect(tokens.webType.keys, [
        'hero',
        'title',
        'section',
        'subsection',
        'lead',
        'body',
        'control',
        'note',
        'figure',
      ]);
      for (final style in tokens.webType.values) {
        expect(style.largeSize, greaterThanOrEqualTo(style.smallSize));
      }
      expect(tokens.webType['hero']!.font.id, 'display');
      expect(tokens.webType['body']!.font.id, 'body');
    });

    test('draw the icon as six panes on a folded sheet', () {
      final icon = tokens.icon;
      expect(icon.size, 1024);
      expect(icon.panes, hasLength(6));
      final left = icon.panes.take(3).expand((pane) => pane);
      final right = icon.panes.skip(3).expand((pane) => pane);
      expect(left.every((corner) => corner.x < icon.fold), isTrue);
      expect(right.every((corner) => corner.x > icon.fold), isTrue);
      expect(icon.looks.keys, IconLook.values);
      for (final look in icon.looks.values) {
        expect(contrastRatio(look.leftLight, look.left), greaterThan(7));
        expect(contrastRatio(look.rightLight, look.right), greaterThan(7));
      }
    });

    test('keep the tinted icon free of color', () {
      final tinted = tokens.icon.looks[IconLook.tinted]!;
      for (final color in [
        tinted.left,
        tinted.right,
        tinted.leftLight,
        tinted.rightLight,
      ]) {
        expect({color.red, color.green, color.blue}, hasLength(1));
      }
    });

    test('keep all six dock buttons in sight at full size', () {
      DockLayout layout(double width, double scale) => tokens.dock.layoutFor(
        width: width,
        scale: scale,
        target: tokens.target,
      );

      // Two rows on every phone held upright, one row from there on.
      for (final width in const [320.0, 375.0, 393.0, 440.0]) {
        expect(layout(width, 1), DockLayout.twoRows, reason: '$width');
      }
      for (final width in const [639.0, 667.0, 744.0, 1024.0]) {
        expect(layout(width, 1), DockLayout.oneRow, reason: '$width');
      }

      // Both comfort sizes keep two rows on an ordinary phone.
      expect(layout(320, 1.2), DockLayout.twoRows);
      expect(layout(375, 1.4), DockLayout.twoRows);
      expect(layout(744, 2), DockLayout.twoRows);

      // The words of four tools no longer fit side by side.
      expect(layout(320, 1.4), DockLayout.stacked);
      expect(layout(393, 1.65), DockLayout.stacked);
      expect(layout(1024, 2.01), DockLayout.stacked);
      expect(layout(275, 1), DockLayout.stacked);
      expect(layout(276, 1), DockLayout.twoRows);
    });

    test('keep the dock level, with one corner that follows its button', () {
      expect(
        tokens.dock.radius,
        tokens.target.dockPrimary / 2 + tokens.dock.padding,
      );
      expect(tokens.dock.radius, tokens.dock.height / 2);
    });

    test('keep dock labels readable when the dock is translucent', () {
      for (final palette in tokens.palettes.values) {
        for (final behind in PaletteColor.values) {
          final surface = blendColors(
            palette[PaletteColor.dock],
            palette[behind],
            tokens.dock.opacity,
          );
          expect(
            contrastRatio(palette[PaletteColor.primaryText], surface),
            greaterThanOrEqualTo(7),
            reason: '${palette.id.wire} over ${behind.wire}',
          );
        }
      }
    });
  });

  group('every token rule', () {
    // One damaged copy of the committed tokens per rule.
    final failing = <TokenRule, DesignTokens>{
      TokenRule.pureExtreme: _broken(
        'palettes/daylight_high_contrast/card',
        '#FFFFFF',
      ),
      TokenRule.retiredColor: _broken(
        'palettes/daylight/primary_fill',
        '#172B21',
      ),
      TokenRule.blueSurface: _broken('palettes/evening/dock', '#1C2A44'),
      TokenRule.primaryTextContrast: _broken(
        'palettes/daylight/primary_text',
        '#6B5F6C',
      ),
      TokenRule.secondaryTextContrast: _broken(
        'palettes/evening/secondary_text',
        '#A79BA3',
      ),
      TokenRule.controlBorderContrast: _broken(
        'palettes/daylight/control_border',
        '#B3A8B1',
      ),
      TokenRule.lightContrast: _broken('palettes/daylight/light', '#F6E3B6'),
      TokenRule.accentContrast: _broken(
        'palettes/daylight/accent_attention',
        '#C98A74',
      ),
      TokenRule.primaryLabelContrast: _broken(
        'palettes/evening/primary_label',
        '#6E5A5F',
      ),
      TokenRule.webTextContrast: _broken(
        'web_palettes/daylight/light_on_fold',
        '#8A7A60',
      ),
      TokenRule.touchTarget: _broken('target/dock', 48),
      TokenRule.textScale: _broken('text_scale/max', 2.0),
      TokenRule.layoutFloor: _broken('layout/min_width', 375),
      TokenRule.motion: _broken('motion/reduced', 0.1),
      TokenRule.typeStyle: _broken('type/body/size', 12),
      TokenRule.windowLight: _broken('window_light/masthead', [
        [
          [0.1, 0.1],
          [0.2, 0.1],
          [0.2, 0.2],
          [0.1, 0.2],
        ],
      ]),
      TokenRule.copyBinding: _broken('copy/dock.next', 'noSuchString'),
    };

    // The website prints the same text colors, so weak text fails there too.
    const sharedWithWeb = {
      TokenRule.primaryTextContrast,
      TokenRule.secondaryTextContrast,
    };

    for (final rule in TokenRule.values) {
      test('${rule.name} catches a palette or token that breaks it', () {
        expect(failing, contains(rule), reason: 'needs a failing fixture');
        expect(_rulesFor(failing[rule]!), {
          rule,
          if (sharedWithWeb.contains(rule)) TokenRule.webTextContrast,
        });
      });
    }

    test('high contrast palettes hold secondary text to 7.0 to 1', () {
      // This color passes the standard floor of 6.0 but not the higher one.
      final card = RgbColor.parse('#FAF8F8');
      final gray = RgbColor.parse('#5E535C');
      expect(contrastRatio(card, gray), inInclusiveRange(6, 7.3));
      final tokens = _broken(
        'palettes/daylight_high_contrast/secondary_text',
        '#5E535C',
      );
      expect(_rulesFor(tokens), contains(TokenRule.secondaryTextContrast));
    });

    test('high contrast palettes hold lit panes to 6.0 to 1', () {
      // This color passes the standard floor of 3.0 but not the higher one.
      final inset = RgbColor.parse('#EAE5E8');
      final ochre = RgbColor.parse('#865D1B');
      expect(contrastRatio(inset, ochre), inInclusiveRange(3, 5.9));
      final tokens = _broken(
        'palettes/daylight_high_contrast/light',
        '#865D1B',
      );
      expect(_rulesFor(tokens), contains(TokenRule.lightContrast));
    });

    test('a finding names the palette, the color, and the measured ratio', () {
      final finding = validateDesignTokens(
        failing[TokenRule.controlBorderContrast]!,
      ).first;
      expect(finding.message, contains('daylight'));
      expect(finding.message, contains('control_border'));
      expect(finding.message, matches(RegExp(r'\d+\.\d\d')));
    });

    test('the website type and the icon are checked too', () {
      expect(
        _rulesFor(_broken('web_type/body/small_size', 14)),
        contains(TokenRule.typeStyle),
      );
      expect(
        _rulesFor(_broken('web_type/hero/large_size', 20)),
        contains(TokenRule.typeStyle),
      );
      expect(
        _rulesFor(
          _broken('icon/panes', [
            [
              [186, 226],
              [492, 268],
              [492, 436],
              [186, 394],
            ],
          ]),
        ),
        contains(TokenRule.windowLight),
      );
      expect(
        _rulesFor(_broken('icon/looks/standard/left', '#000000')),
        contains(TokenRule.pureExtreme),
      );
    });
  });

  group('reading the token file', () {
    test('refuses a missing palette', () {
      final json = _tokenJson();
      (json['palettes']! as Map<String, Object?>).remove('evening');
      expect(
        () => DesignTokens.parse(jsonEncode(json)),
        throwsA(isA<EditionFormatException>()),
      );
    });

    test('refuses an unknown palette or color, which would be a typo', () {
      for (final path in ['palettes', 'palettes/daylight', 'web_palettes']) {
        final json = _tokenJson();
        var here = json;
        for (final step in path.split('/')) {
          here = here[step]! as Map<String, Object?>;
        }
        here['twilight'] = '#2F2131';
        expect(
          () => DesignTokens.parse(jsonEncode(json)),
          throwsA(isA<EditionFormatException>()),
          reason: path,
        );
      }
    });

    test('refuses a type style that names no bundled font', () {
      expect(
        () => _broken('type/body/font', 'comic'),
        throwsA(isA<EditionFormatException>()),
      );
    });
  });

  group('text scale', () {
    final scale = DesignTokens.parse(_tokenFile()).textScale;

    test('multiplies the system size by the comfort setting', () {
      expect(scale.effective(1, ComfortSize.standard), 1.0);
      expect(scale.effective(1, ComfortSize.larger), closeTo(1.2, 1e-12));
      expect(scale.effective(1.5, ComfortSize.largest), closeTo(2.1, 1e-12));
    });

    test('never leaves the range from 0.85 to 3.1', () {
      expect(scale.effective(0.5, ComfortSize.standard), 0.85);
      expect(scale.effective(3.1, ComfortSize.largest), 3.1);
      expect(scale.effective(double.infinity, ComfortSize.standard), 3.1);
      expect(scale.effective(double.nan, ComfortSize.standard), 1.0);
    });

    test('lets paragraphs grow in full and stops headlines at 56 points', () {
      final type = DesignTokens.parse(_tokenFile()).type;
      double size(String style) =>
          scale.pointSize(type[style]!.size, scale: 3.1);
      expect(size('body'), closeTo(52.7, 1e-9));
      expect(size('lead'), closeTo(55.8, 1e-9));
      expect(size('headline'), 56);
      expect(size('figure'), 56);
    });

    test('never stops text before it has doubled', () {
      expect(scale.pointSize(34, scale: 2), 68);
      expect(scale.pointSize(34, scale: 3.1), 68);
      expect(scale.pointSize(34, scale: 0.85), closeTo(28.9, 1e-9));
    });

    test('shrinks a headline until its longest word fits', () {
      double fitted(double word) =>
          scale.fittedSize(24, scale: 3.1, word: word, room: 288);
      expect(fitted(200), 56);
      expect(fitted(288), 56);
      // A little less than 50.4, because a drawn word can be a hair wider than
      // its size says.
      expect(fitted(320), closeTo(50.148, 1e-9));
    });

    test('never shrinks text below 1.75 times its size, or enlarges it', () {
      double fitted(double at) =>
          scale.fittedSize(24, scale: at, word: 900, room: 288);
      expect(fitted(3.1), 42);
      expect(fitted(1.5), 36);
      expect(fitted(1), 24);
    });

    test('a token file may not let headlines shrink further', () {
      expect(_rulesFor(_broken('text_scale/fit_floor', 1.7)), {
        TokenRule.textScale,
      });
    });

    test('a token file may not stop paragraphs early', () {
      expect(_rulesFor(_broken('text_scale/stop_growing_at', 55)), {
        TokenRule.textScale,
      });
    });

    test('stacks action rows above 1.5 or on a container under 340', () {
      expect(scale.stacksRows(scale: 1.5, width: 340), isFalse);
      expect(scale.stacksRows(scale: 1.51, width: 340), isTrue);
      expect(scale.stacksRows(scale: 1, width: 339.9), isTrue);
    });

    test('puts a number above its bar when the caption gets narrow', () {
      bool stacks({
        required double value,
        double room = 350,
        double at = 1,
        double width = 390,
      }) => scale.stacksComparison(
        scale: at,
        width: width,
        value: value,
        room: room,
        gap: 12,
      );

      // A caption needs 12 times its own size, which is 13.5 points.
      expect(scale.captionBesideNumber, 12 * 13.5);
      // 350 less 176 and 12 leaves 162 points for the caption.
      expect(stacks(value: 176), isFalse);
      expect(stacks(value: 176.1), isTrue);
      // The caption grows, and the room beside it has to grow as well.
      expect(stacks(value: 176, at: 1.1), isTrue);
      expect(stacks(value: 111, at: 1.4), isFalse);
      expect(stacks(value: 112, at: 1.4), isTrue);
      expect(stacks(value: 200, at: 0.85), isFalse);
      // A row that stacks anyway stacks here too.
      expect(stacks(value: 10, room: 288, width: 320), isTrue);
      expect(stacks(value: 10, room: 680, at: 1.6, width: 1000), isTrue);
    });

    test('a token file may not squeeze a caption', () {
      expect(_rulesFor(_broken('layout/caption_beside_number', 161)), {
        TokenRule.textScale,
      });
    });
  });

  test('a sheet has to have room for the next larger text size', () {
    final layout = DesignTokens.parse(_tokenFile()).layout;
    expect(layout.sheetSpareRoom, 0.125);
    // The first step above the standard size makes text of 17 points 19 high.
    expect(_rulesFor(_broken('layout/sheet_spare_room', 0.11)), {
      TokenRule.layoutFloor,
    });
  });

  test('every animation takes no time when motion is reduced', () {
    final motion = DesignTokens.parse(_tokenFile()).motion;
    for (final part in MotionToken.values) {
      expect(motion.seconds(part, reduceMotion: true), 0);
      expect(motion.seconds(part, reduceMotion: false), greaterThan(0));
    }
  });
}
