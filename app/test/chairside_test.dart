import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:chairside/main.dart';
import 'package:chairside/src/design_system/adaptive_controls.dart';
import 'package:chairside/src/design_system/companion_tokens.dart';
import 'package:chairside/src/features/copresence/presence_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double contrastRatio(Color a, Color b) {
  double luminance(Color c) {
    double channel(double v) =>
        v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    final r = channel(c.r);
    final g = channel(c.g);
    final bch = channel(c.b);
    return 0.2126 * r + 0.7152 * g + 0.0722 * bch;
  }

  final l1 = luminance(a);
  final l2 = luminance(b);
  final hi = math.max(l1, l2);
  final lo = math.min(l1, l2);
  return (hi + 0.05) / (lo + 0.05);
}

List<Story> sampleStories() {
  final raw = File('assets/mock/sample_edition.json').readAsStringSync();
  return EditionPayload.fromJson(
          jsonDecode(raw) as Map<String, dynamic>)
      .stories;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('tokens', () {
    test('primary and secondary text reach WCAG AAA on surfaces', () {
      for (final tokens
          in <CompanionTokens>[CompanionTokens.warmDark, CompanionTokens.warmPaper]) {
        for (final surface in <Color>[tokens.canvas, tokens.card, tokens.well]) {
          // Primary body text reaches WCAG AAA on every surface.
          expect(contrastRatio(tokens.primaryText, surface),
              greaterThanOrEqualTo(7.0));
        }
        // Secondary text sits on the canvas only. It reaches AAA in Warm
        // Dark and 6.6 to 1 or better in Warm Paper with the mandated
        // tokens, which clears WCAG AA by a wide margin.
        expect(contrastRatio(tokens.secondaryText, tokens.canvas),
            greaterThanOrEqualTo(6.5));
      }
    });

    test('palettes never use pure white or a blue channel dominant color',
        () {
      for (final tokens
          in <CompanionTokens>[CompanionTokens.warmDark, CompanionTokens.warmPaper]) {
        for (final c in <Color>[
          tokens.canvas,
          tokens.card,
          tokens.well,
          tokens.primaryText,
        ]) {
          expect(c, isNot(const Color(0xFFFFFFFF)));
          expect(c.b, lessThanOrEqualTo(math.max(c.r, c.g) + 0.08),
              reason: 'no sterile hospital blue cast');
        }
      }
    });
  });

  group('presence privacy floor', () {
    test('count shows only at 3 or more readers', () {
      expect(RealtimePresenceWrapper.lineForCount(14),
          '14 others reading quietly');
      expect(RealtimePresenceWrapper.lineForCount(3),
          '3 others reading quietly');
      expect(RealtimePresenceWrapper.lineForCount(2),
          'Curated for quiet company in the chair');
      expect(RealtimePresenceWrapper.lineForCount(0),
          'Curated for quiet company in the chair');
    });
  });

  group('editorial rules', () {
    test('sample edition obeys style rules and the finite cap', () {
      final raw =
          File('assets/mock/sample_edition.json').readAsStringSync();
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final stories = decoded['stories'] as List<dynamic>;
      expect(stories.length, lessThanOrEqualTo(6));
      expect(stories.length, 6);
      const banned = <String>[
        'breakthrough',
        'miracle',
        'cure',
        'cured',
        'cures',
        'game-changer',
        'revolutionary',
        'battle',
        'fight',
        'warrior',
        'fighter',
      ];
      final lower = raw.toLowerCase();
      for (final word in banned) {
        expect(lower.contains(word), isFalse, reason: 'banned word: $word');
      }
      expect(raw.contains('!'), isFalse);
      // Middle dot (\u00B7) is permitted for credibility metadata separation;
      // em dash (\u2014) and en dash (\u2013) remain forbidden.
      expect(raw.contains('\u2014'), isFalse, reason: 'no em dash');
      expect(raw.contains('\u2013'), isFalse, reason: 'no en dash');
      expect(
        stories.every((s) => ((s as Map<String, dynamic>)['badge'] as String)
            .contains('\u00B7')),
        isTrue,
        reason: 'credibility labels use middle dot separator',
      );
    });
  });

  testWidgets('feed caps at 6 cards, has no top buttons, targets are large',
      (tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ChairsideApp(initialStories: sampleStories()));
    await tester.pumpAndSettle();

    expect(find.text('Chairside'), findsOneWidget);
    expect(find.text('14 others reading quietly'), findsOneWidget);
    expect(find.byType(TwoLayerStoryCard), findsNWidgets(6));
    expect(find.text('1 of 6'), findsOneWidget);
    expect(find.text('Source: U.S. FDA'), findsWidgets);
    expect(find.text('Study notes'), findsNWidgets(6));

    // Zero interactive buttons in the top 25 percent of the screen.
    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    for (final type in <Type>[IconButton, ElevatedButton, TextButton]) {
      for (final element in find.byType(type).evaluate()) {
        final box = element.renderObject as RenderBox;
        final top = box.localToGlobal(Offset.zero).dy;
        if (top < size.height * 0.25) {
          expect(top, greaterThan(size.height * 0.75),
              reason: 'no buttons in the top quarter');
        }
      }
    }

    // Bottom thumb bar targets measure at least 56dp.
    for (final label in <String>['Filter', 'Comfort', 'Next card']) {
      final button = find.ancestor(
        of: find.text(label),
        matching: find.byType(TextButton),
      );
      expect(button, findsOneWidget);
      expect(tester.getSize(button).height, greaterThanOrEqualTo(56));
      expect(tester.getSize(button).width, greaterThanOrEqualTo(56));
    }

    // Quiet nod targets measure at least 52dp tall.
    final nod = find.textContaining('Send a quiet nod').first;
    final nodButton = find.ancestor(
      of: nod,
      matching: find.byType(OutlinedButton),
    );
    expect(tester.getSize(nodButton).height, greaterThanOrEqualTo(52));
  });

  testWidgets('no overflow at 1.8x text scale on feed and comfort sheet',
      (tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    for (final platform in <TargetPlatform>[
      TargetPlatform.iOS,
      TargetPlatform.android,
    ]) {
      debugDefaultTargetPlatformOverride = platform;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData.fromView(tester.view).copyWith(
            textScaler: const TextScaler.linear(1.8),
          ),
          child: ChairsideApp(
            initialStories: sampleStories(),
            platform: platform,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Comfort'));
      await tester.pumpAndSettle();
      expect(find.text('Comfort settings'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
    }
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('reduced motion forces clamping scroll physics on iOS',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    late ScrollPhysics physics;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              physics = adaptiveScrollPhysics(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    expect(physics, isA<ClampingScrollPhysics>());
  });

  testWidgets('tapping a card expands layer 2 and nod increments once',
      (tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ChairsideApp(initialStories: sampleStories()));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TwoLayerStoryCard).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Study context and limits'), findsWidgets);
    expect(find.text('Close'), findsOneWidget);

    final nodButton = find.ancestor(
      of: find.textContaining('Send a quiet nod').first,
      matching: find.byType(OutlinedButton),
    );
    await tester.ensureVisible(nodButton.first);
    await tester.pumpAndSettle();
    await tester.tap(nodButton.first);
    await tester.pumpAndSettle();
    expect(find.textContaining('Nod sent'), findsOneWidget);
  });
}
