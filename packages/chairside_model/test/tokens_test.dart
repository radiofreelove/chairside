import 'package:chairside_model/chairside_model.dart';
import 'package:test/test.dart';

void main() {
  test('type roles match the design system table', () {
    expect(
      {
        for (final role in TypeRole.values)
          role.name: (role.family, role.size, role.weight, role.lineHeight),
      },
      {
        'masthead': (FontFamily.sourceSerif4, 24, 600, 1.25),
        'headline': (FontFamily.sourceSerif4, 21, 600, 1.25),
        'layerOne': (FontFamily.atkinsonHyperlegibleNext, 18, 400, 1.45),
        'layerTwo': (FontFamily.atkinsonHyperlegibleNext, 17, 400, 1.45),
        'label': (FontFamily.atkinsonHyperlegibleNext, 15, 600, 1.45),
        'badge': (FontFamily.atkinsonHyperlegibleMono, 13.5, 400, 1.45),
      },
    );
    expect(TypeRole.layerOne.scaledSize(1.4), closeTo(25.2, 1e-9));
  });

  test('font family names match the bundled fonts', () {
    expect(
      [for (final f in FontFamily.values) f.familyName],
      [
        'Source Serif 4',
        'Atkinson Hyperlegible Next',
        'Atkinson Hyperlegible Mono',
      ],
    );
    expect(FontFamily.packageName, 'chairside_fonts');
    expect(
      FontFamily.atkinsonHyperlegibleNext.packageFamilyName,
      'packages/chairside_fonts/Atkinson Hyperlegible Next',
    );
  });

  group('text scaling', () {
    test('multiplies Dynamic Type by the comfort scale', () {
      expect(TextScaling.effective(1, ComfortScale.standard), 1);
      expect(
        TextScaling.effective(1.5, ComfortScale.larger),
        closeTo(1.8, 1e-9),
      );
    });

    test('clamps to 0.85 and 3.1', () {
      expect(TextScaling.effective(0.8, ComfortScale.standard), 0.85);
      expect(TextScaling.effective(3.1, ComfortScale.largest), 3.1);
      expect(TextScaling.effective(double.infinity, ComfortScale.largest), 3.1);
      expect(TextScaling.effective(double.nan, ComfortScale.standard), 1);
    });

    test('stacks button rows above 1.5', () {
      expect(TextScaling.stacksButtons(1.5), isFalse);
      expect(TextScaling.stacksButtons(1.51), isTrue);
    });

    test('comfort scales have labels and storage values', () {
      expect(
        [for (final s in ComfortScale.values) (s.factor, s.label)],
        [(1, 'Standard'), (1.2, 'Larger'), (1.4, 'Largest')],
      );
      for (final scale in ComfortScale.values) {
        expect(ComfortScale.fromStorage(scale.name), scale);
      }
      expect(ComfortScale.fromStorage('huge'), isNull);
    });

    test('thumb hands have labels and storage values', () {
      expect(
        [for (final h in ThumbHand.values) h.label],
        ['Right hand', 'Left hand'],
      );
      for (final hand in ThumbHand.values) {
        expect(ThumbHand.fromStorage(hand.name), hand);
      }
      expect(ThumbHand.fromStorage('both'), isNull);
    });
  });

  test('layout tokens match the design system', () {
    expect(Layout.contentMaxWidth, 680);
    expect(Layout.quietZoneFraction, 0.25);
    expect(Layout.actionPillMinHeight, greaterThanOrEqualTo(52));
    expect(Layout.thumbBarHeight, 72);
    expect(Layout.thumbTargetMinSize, greaterThanOrEqualTo(56));
    expect(Layout.thumbBarHeight, greaterThanOrEqualTo(56));
    expect(Layout.minTargetGap, 8);
    expect(Layout.maxSheetHeightFraction, 0.75);
    expect((Layout.minScreenWidth, Layout.minScreenHeight), (320, 568));
    expect(Layout.spacing, [4, 8, 12, 16, 24, 32]);
    expect(
      (Layout.pillRadius, Layout.fieldRadius, Layout.cardRadius),
      (12, 12, 18),
    );
    expect(Layout.sheetRadius, 24);
  });
}
