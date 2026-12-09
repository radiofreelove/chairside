import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:chairside/main.dart';
import 'package:chairside/src/core/config/app_config.dart';
import 'package:chairside/src/core/licenses/font_licenses.dart';
import 'package:chairside/src/core/links/safe_url_launcher.dart';
import 'package:chairside/src/core/platform/clinic_tools_channel.dart';
import 'package:chairside/src/design_system/adaptive_controls.dart';
import 'package:chairside/src/design_system/companion_tokens.dart';
import 'package:chairside/src/design_system/typography_scale.dart';
import 'package:chairside/src/features/feed/edition_cache_store_io.dart';
import 'package:chairside/src/features/feed/feed_notifier.dart';
import 'package:chairside/src/features/feed/feed_repository.dart';
import 'package:chairside/src/features/glossary/clinical_glossary.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart' show LaunchMode;

double contrastRatio(Color a, Color b) {
  double luminance(Color c) {
    double channel(double v) => v <= 0.03928
        ? v / 12.92
        : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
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
  return EditionPayload.fromJson(jsonDecode(raw) as Map<String, dynamic>)
      .stories;
}

Story makeTestStory({
  required String id,
  String cancerTag = 'Breast',
  String badge = 'FDA Approval \u00B7 Breast Cancer',
  String headline = 'Test headline',
  String? sourceName = 'U.S. FDA',
  DateTime? publishedAt,
  DateTime? sourcePublishedAt,
  String? jurisdiction = 'US_FDA',
  String? approvalPathway = 'regular',
  bool isSupportiveCare = false,
  String? correctionNote,
}) {
  return Story(
    id: id,
    badge: badge,
    cancerTag: cancerTag,
    headline: headline,
    whyItMatters: 'Plain-language takeaway for readers in the chair.',
    layerTwoBody: 'Detailed explanation of how the medicine works.',
    studyContext: 'Study context and limits: Randomized Phase III trial.',
    primarySourceLabel: 'Read the FDA approval summary',
    primarySourceUrl: 'https://www.fda.gov/drugs/example',
    sourceName: sourceName,
    publishedAt: publishedAt ?? DateTime.utc(2026, 12, 6, 12),
    sourcePublishedAt: sourcePublishedAt,
    jurisdiction: jurisdiction,
    approvalPathway: approvalPathway,
    isSupportiveCare: isSupportiveCare,
    correctionNote: correctionNote,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await CachedRestFeedRepository.clearDefaultCache();
  });

  group('tokens & WCAG 1.4.11 contrast', () {
    test('primary/secondary text and controlBorder meet contrast targets', () {
      for (final tokens in <CompanionTokens>[
        CompanionTokens.warmDark,
        CompanionTokens.warmPaper,
      ]) {
        for (final surface in <Color>[
          tokens.canvas,
          tokens.card,
          tokens.well,
        ]) {
          expect(
            contrastRatio(tokens.primaryText, surface),
            greaterThanOrEqualTo(7.0),
          );
          expect(
            contrastRatio(tokens.controlBorder, surface),
            greaterThanOrEqualTo(3.0),
            reason: 'WCAG 1.4.11 non-text contrast on interactive borders',
          );
        }
        expect(
          contrastRatio(tokens.secondaryText, tokens.canvas),
          greaterThanOrEqualTo(6.5),
        );
      }
    });

    test('palettes never use pure white or sterile blue', () {
      for (final tokens in <CompanionTokens>[
        CompanionTokens.warmDark,
        CompanionTokens.warmPaper,
      ]) {
        for (final c in <Color>[
          tokens.canvas,
          tokens.card,
          tokens.well,
          tokens.primaryText,
          tokens.controlBorder,
        ]) {
          expect(c, isNot(const Color(0xFFFFFFFF)));
          expect(
            c.b,
            lessThanOrEqualTo(math.max(c.r, c.g) + 0.08),
            reason: 'no sterile hospital blue cast',
          );
        }
      }
    });
  });

  group('editorial rules', () {
    test('sample edition obeys style rules and the finite cap', () {
      final raw = File('assets/mock/sample_edition.json').readAsStringSync();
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
      expect(raw.contains('\u2014'), isFalse, reason: 'no em dash');
      expect(raw.contains('\u2013'), isFalse, reason: 'no en dash');
      expect(
        stories.every((s) => ((s as Map<String, dynamic>)['badge'] as String)
            .contains('\u00B7')),
        isTrue,
        reason: 'credibility labels use middle dot separator',
      );
    });

    test('all 13 cancer_tag options match database enum', () {
      expect(ComfortPreferences.diagnosisTags, <String>[
        'Breast',
        'Lung',
        'Colorectal & GI',
        'Blood & Marrow',
        'Prostate',
        'Gynecologic',
        'Melanoma',
        'Kidney & Bladder',
        'Brain & CNS',
        'Head & Neck',
        'Sarcoma',
        'Other & Multi-Cancer',
        'Supportive Care',
      ]);
      expect(ComfortPreferences.diagnosisTags.length, 13);
    });
  });

  group('privacy-safe repository & release safety', () {
    test('issues single unparameterized GET without cancer_tag and normalizes slash',
        () async {
      late Uri capturedUri;
      late Map<String, String> capturedHeaders;
      final client = MockClient((http.Request request) async {
        capturedUri = request.url;
        capturedHeaders = request.headers;
        return http.Response(
          jsonEncode(sampleStories().map((s) => s.toJson()).toList()),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      });

      final repo = CachedRestFeedRepository(
        client: client,
        baseUrl: 'https://example.supabase.co///',
        anonKey: 'anon-key-123',
        isReleaseMode: true,
      );

      final payload = await repo.loadEdition();
      expect(payload.fromCache, isFalse);
      expect(payload.stories.length, 6);
      expect(
        capturedUri.toString(),
        'https://example.supabase.co/rest/v1/published_stories'
        '?order=edition_date.desc,published_at.desc&limit=360',
      );
      expect(capturedUri.toString().contains('cancer_tag'), isFalse);
      expect(capturedHeaders['apikey'], 'anon-key-123');
    });

    test('fails fast in release mode when Supabase config is missing', () {
      expect(
        () => defaultFeedRepository(
          isReleaseMode: true,
          supabaseUrl: '',
          supabaseAnonKey: '',
        ),
        throwsStateError,
      );
      expect(
        defaultFeedRepository(
          isReleaseMode: false,
          supabaseUrl: '',
          supabaseAnonKey: '',
        ),
        isA<MockFeedRepository>(),
      );
    });

    test('release mode never falls back to sample_edition on offline first launch',
        () async {
      final client = MockClient((http.Request _) async {
        throw const SocketException('offline');
      });
      final repo = CachedRestFeedRepository(
        client: client,
        baseUrl: 'https://example.supabase.co',
        anonKey: 'anon-key',
        isReleaseMode: true,
      );

      await expectLater(
        repo.loadEdition(),
        throwsA(isA<FeedUnavailableException>()),
      );
    });

    test('enforces HTTP timeout and falls back cleanly to valid cache', () async {
      final slowClient = MockClient((http.Request _) async {
        await Future<void>.delayed(const Duration(milliseconds: 80));
        return http.Response('[]', 200);
      });
      final repo = CachedRestFeedRepository(
        client: slowClient,
        baseUrl: 'https://example.supabase.co',
        anonKey: 'anon-key',
        timeout: const Duration(milliseconds: 15),
        isReleaseMode: true,
      );

      await expectLater(
        repo.loadEdition(),
        throwsA(isA<FeedUnavailableException>()),
      );
    });

    test('recovers from corrupt cache and serves valid cache as offline',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        CachedRestFeedRepository.cacheKey: '{not valid json',
      });
      final failingClient = MockClient((http.Request _) async {
        return http.Response('error', 503);
      });
      final repo = CachedRestFeedRepository(
        client: failingClient,
        baseUrl: 'https://example.supabase.co',
        anonKey: 'anon-key',
        isReleaseMode: true,
      );

      await expectLater(
        repo.loadEdition(),
        throwsA(isA<FeedUnavailableException>()),
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(CachedRestFeedRepository.cacheKey), isNull);

      final cachedPayload = EditionPayload(
        editionDate: '2026-12-06',
        stories: sampleStories(),
      );
      await prefs.setString(
        CachedRestFeedRepository.cacheKey,
        jsonEncode(cachedPayload.toJson()),
      );

      final offlineResult = await repo.loadEdition();
      expect(offlineResult.fromCache, isTrue);
      expect(offlineResult.stories.length, 6);
      expect(prefs.getString(CachedRestFeedRepository.cacheKey), isNull);
    });
  });

  group('JSON comfort preferences', () {
    test('persists valid JSON and safely recovers from corrupt or legacy values',
        () async {
      final notifier = ComfortPreferencesNotifier(const ComfortPreferences());
      notifier.setPaperMode(true);
      notifier.setTextScale(1.4);
      notifier.setThumbAlignment(ThumbAlignment.left);
      notifier.setCancerTag('Colorectal & GI');
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(ComfortPreferencesNotifier.storageKey)!;
      expect(raw.contains('|'), isFalse);
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      expect(decoded['paperMode'], isTrue);
      expect(decoded['textScale'], 1.4);
      expect(decoded['thumbAlignment'], 'left');
      expect(decoded['cancerTag'], 'Colorectal & GI');

      final restored = ComfortPreferencesNotifier();
      await restored.restore();
      expect(restored.state.paperMode, isTrue);
      expect(restored.state.textScale, 1.4);
      expect(restored.state.thumbAlignment, ThumbAlignment.left);
      expect(restored.state.cancerTag, 'Colorectal & GI');

      // Corrupt JSON falls back cleanly to safe defaults.
      await prefs.setString(
        ComfortPreferencesNotifier.storageKey,
        '{"paperMode":"bad","textScale":9.9,"cancerTag":"InvalidTag"}',
      );
      final fallback = ComfortPreferencesNotifier();
      await fallback.restore();
      expect(fallback.state.paperMode, isFalse);
      expect(fallback.state.textScale, 1.0);
      expect(fallback.state.thumbAlignment, ThumbAlignment.right);
      expect(fallback.state.cancerTag, ComfortPreferences.allCancerAdvancesTag);

      // Legacy pipe-delimited GI value migrates cleanly to JSON.
      await prefs.setString(
        ComfortPreferencesNotifier.storageKey,
        'paper|1.2|left|GI',
      );
      final migrated = ComfortPreferencesNotifier();
      await migrated.restore();
      expect(migrated.state.paperMode, isTrue);
      expect(migrated.state.textScale, 1.2);
      expect(migrated.state.cancerTag, 'Colorectal & GI');
    });
  });

  group('safe url launcher', () {
    test('validates https/mailto only and builds encoded issue report mailto',
        () {
      expect(
        SafeUrlLauncher.isAllowedUri(
            Uri.parse('https://readchairside.com/privacy')),
        isTrue,
      );
      expect(
        SafeUrlLauncher.isAllowedUri(
          Uri.parse('mailto:editorial@readchairside.com?subject=Hi'),
        ),
        isTrue,
      );
      expect(
        SafeUrlLauncher.isAllowedUri(
            Uri.parse('http://readchairside.com/privacy')),
        isFalse,
      );
      expect(
        SafeUrlLauncher.isAllowedUri(Uri.parse('javascript:alert(1)')),
        isFalse,
      );
      expect(
        SafeUrlLauncher.isAllowedUri(Uri.parse('file:///etc/passwd')),
        isFalse,
      );

      final story = makeTestStory(
        id: 'story-42',
        headline: 'FDA approves treatment A',
      );
      final uri = SafeUrlLauncher.buildIssueReportUri(story);
      expect(uri.scheme, 'mailto');
      expect(uri.path, AppConfig.editorialEmail);
      expect(uri.query.contains('+'), isFalse);
      expect(uri.toString(), contains('Chairside%20summary%20issue'));
    });

    testWidgets('shows modal fallback dialog with 1-tap copy when launch fails or throws',
        (tester) async {
      final copied = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<dynamic, dynamic>;
          copied.add(args['text'] as String);
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  await SafeUrlLauncher.open(
                    context,
                    'mailto:${AppConfig.editorialEmail}',
                    launcher: (uri, mode) async => false,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('safe-url-fallback-dialog')),
        findsOneWidget,
      );
      expect(find.textContaining('No mail app found.'), findsOneWidget);
      expect(find.text(AppConfig.editorialEmail), findsOneWidget);
      await tester.tap(find.text('Copy email'));
      await tester.pumpAndSettle();
      expect(copied, <String>[AppConfig.editorialEmail]);
      expect(find.text('Email copied'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('safe-url-fallback-dialog')),
        findsNothing,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  await SafeUrlLauncher.open(
                    context,
                    'https://readchairside.com/privacy',
                    launcher: (uri, mode) async => throw StateError('boom'),
                  );
                },
                child: const Text('Open HTTPS'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open HTTPS'));
      await tester.pumpAndSettle();
      expect(find.text('Unable to open this link right now.'), findsOneWidget);
      expect(find.text('https://readchairside.com/privacy'), findsOneWidget);
      await tester.tap(find.text('Copy link'));
      await tester.pumpAndSettle();
      expect(copied.last, 'https://readchairside.com/privacy');
      expect(find.text('Link copied'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('safe-url-fallback-dialog')),
        findsNothing,
      );
    });
  });

  testWidgets('honest masthead, metadata, local nod/save, and finite cap',
      (tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final stories = <Story>[
      ...sampleStories(),
      makeTestStory(
        id: 'extra-accelerated',
        cancerTag: 'Sarcoma',
        badge: 'FDA Approval \u00B7 Sarcoma',
        headline: 'Accelerated approval example',
        approvalPathway: 'accelerated',
        sourcePublishedAt: DateTime.utc(2025, 3, 2, 0, 0),
        correctionNote: 'Updated dosing interval wording.',
      ),
    ];

    await tester.pumpWidget(ChairsideApp(initialStories: stories));
    await tester.pumpAndSettle();

    expect(find.text('Chairside'), findsOneWidget);
    expect(find.text(AppConfig.quietCompanyLine), findsOneWidget);
    expect(find.textContaining('others reading quietly'), findsNothing);
    expect(find.byType(TwoLayerStoryCard), findsNWidgets(6));
    expect(find.text('1 of 6'), findsOneWidget);
    expect(find.text('U.S. FDA'), findsWidgets);
    expect(find.text('Source: U.S. FDA'), findsWidgets);
    expect(find.text('\u00B7 Jan 17, 2025'), findsOneWidget);
    expect(find.text('Study notes'), findsNWidgets(6));

    // Badge uses AtkinsonHyperlegibleMono.
    final dateText = tester.widget<Text>(find.text('\u00B7 Jan 17, 2025'));
    expect(dateText.style?.fontFamily, TypographyScale.monoFamily);

    // Zero interactive buttons may appear in the top 25% of the screen.
    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(
      find.byKey(const ValueKey<String>('about-safety-header-button')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey<String>('edition-refresh-button')),
      findsNothing,
    );
    for (final type in <Type>[
      IconButton,
      ElevatedButton,
      TextButton,
      OutlinedButton,
    ]) {
      for (final element in find.byType(type).evaluate()) {
        final box = element.renderObject as RenderBox;
        final top = box.localToGlobal(Offset.zero).dy;
        expect(
          top,
          greaterThanOrEqualTo(size.height * 0.25),
          reason: 'zero interactive $type allowed in the top 25% zone',
        );
      }
    }

    // Bottom thumb bar targets (including About) measure at least 56x56dp.
    expect(
      find.byKey(const ValueKey<String>('about-safety-thumb-button')),
      findsOneWidget,
    );
    for (final label in <String>['Filter', 'Comfort', 'About', 'Next card']) {
      final button = find.ancestor(
        of: find.text(label),
        matching: find.byType(TextButton),
      );
      expect(button, findsOneWidget);
      expect(tester.getSize(button).height, greaterThanOrEqualTo(56));
      expect(tester.getSize(button).width, greaterThanOrEqualTo(56));
    }

    // Quiet nod and Save buttons measure at least 52dp tall with zero nod count.
    final nodButton = find.ancestor(
      of: find.text('Leave a quiet nod').first,
      matching: find.byType(OutlinedButton),
    );
    expect(tester.getSize(nodButton).height, greaterThanOrEqualTo(52));

    final saveButton = find.ancestor(
      of: find.text('Save for my oncologist').first,
      matching: find.byType(OutlinedButton),
    );
    expect(tester.getSize(saveButton).height, greaterThanOrEqualTo(52));

    // Toggle Quiet Nod and Save locally -> persisted in SharedPreferences.
    await tester.ensureVisible(nodButton.first);
    await tester.pumpAndSettle();
    await tester.tap(nodButton.first);
    await tester.pumpAndSettle();
    expect(find.text('Noted quietly'), findsOneWidget);

    await tester.ensureVisible(saveButton.first);
    await tester.pumpAndSettle();
    await tester.tap(saveButton.first);
    await tester.pumpAndSettle();
    expect(find.text('Saved for my oncologist'), findsOneWidget);

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getStringList(FeedNotifier.noddedIdsKey),
      contains(stories.first.id),
    );
    expect(
      prefs.getStringList(FeedNotifier.savedIdsKey),
      contains(stories.first.id),
    );

    // Filter to Saved -> shows Saved (1) and filters in memory.
    await tester.tap(find.text('Filter'));
    await tester.pumpAndSettle();
    expect(find.text('Saved (1)'), findsOneWidget);
    await tester.tap(find.text('Saved (1)'));
    await tester.pumpAndSettle();
    expect(find.byType(TwoLayerStoryCard), findsOneWidget);
    // Single card hides Next card.
    expect(find.text('Next card'), findsNothing);

    // Filter to Sarcoma -> verifies accelerated approval + correction note!
    await tester.tap(find.text('Filter'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Sarcoma'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sarcoma'));
    await tester.pumpAndSettle();
    expect(
      find.text('Accelerated approval - confirmatory trial ongoing'),
      findsOneWidget,
    );
    expect(
      find.text('Correction: Updated dosing interval wording.'),
      findsOneWidget,
    );
    expect(find.text('\u00B7 Mar 2, 2025'), findsOneWidget);
  });

  testWidgets('empty-filter card shows 52dp reset button instead of caught-up',
      (tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ChairsideApp(
        initialStories: sampleStories(),
        initialPreferences: const ComfortPreferences(cancerTag: 'Melanoma'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(AppConfig.caughtUpMessage), findsNothing);
    expect(find.byKey(const ValueKey<String>('empty-filter-card')),
        findsOneWidget);
    expect(find.text('Next card'), findsNothing);

    final resetButton = find.ancestor(
      of: find.text('Show all cancer advances'),
      matching: find.byType(OutlinedButton),
    );
    expect(resetButton, findsOneWidget);
    expect(tester.getSize(resetButton).height, greaterThanOrEqualTo(52));

    await tester.tap(resetButton);
    await tester.pumpAndSettle();
    expect(find.byType(TwoLayerStoryCard), findsNWidgets(6));
    expect(find.text('Next card'), findsOneWidget);
  });

  testWidgets('legal, medical & transparency UI and Layer 2 report link',
      (tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ChairsideApp(
        initialStories: sampleStories(),
        scrollToEnd: true,
      ),
    );
    await tester.pumpAndSettle();

    // EndOfFeedCard shows concise 2-line medical-disclaimer footer.
    expect(find.text(AppConfig.endOfFeedDisclaimer), findsOneWidget);

    // Layer 2 shows "Report an issue with this summary".
    await tester.tap(find.text('Back to top'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Study notes').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Study notes').first);
    await tester.pumpAndSettle();
    expect(find.text('Report an issue with this summary'), findsOneWidget);

    // Open Comfort -> About, safety & editorial standards.
    await tester.tap(find.text('Comfort'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('About, safety & editorial standards'));
    await tester.pumpAndSettle();

    expect(
      find.text(AppConfig.medicalDisclaimerVerbatim),
      findsOneWidget,
    );
    expect(find.text(AppConfig.clinicianGuidance), findsOneWidget);
    expect(
      find.textContaining('human science editor'),
      findsOneWidget,
    );
    expect(
      find.textContaining('zero user data to AI'),
      findsOneWidget,
    );
    expect(
      find.textContaining(AppConfig.editorialMasthead),
      findsOneWidget,
    );
    expect(find.text('Privacy policy'), findsOneWidget);
    expect(find.text('Editorial standards'), findsOneWidget);
    expect(
      find.text('Contact ${AppConfig.editorialEmail}'),
      findsOneWidget,
    );
    expect(find.text('Open-source & font licenses'), findsOneWidget);
  });

  testWidgets('offline banner, pull-to-refresh, and fatal error retry UX',
      (tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    var failMode = true;
    SharedPreferences.setMockInitialValues(<String, Object>{
      CachedRestFeedRepository.cacheKey: jsonEncode(
        EditionPayload(
          editionDate: '2026-12-06',
          stories: sampleStories(),
        ).toJson(),
      ),
    });

    final client = MockClient((http.Request _) async {
      if (failMode) return http.Response('offline', 503);
      return http.Response(
        jsonEncode(sampleStories().map((s) => s.toJson()).toList()),
        200,
      );
    });
    final repo = CachedRestFeedRepository(
      client: client,
      baseUrl: 'https://example.supabase.co',
      anonKey: 'anon-key',
      isReleaseMode: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          feedRepositoryProvider.overrideWithValue(repo),
        ],
        child: const ChairsideApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(AppConfig.offlineCacheBannerText), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    failMode = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text(AppConfig.offlineCacheBannerText), findsNothing);

    // Offline on first launch with no cache shows calm error card + Try again.
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    await CachedRestFeedRepository.clearDefaultCache();
    failMode = true;
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          feedRepositoryProvider.overrideWithValue(repo),
        ],
        child: const ChairsideApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey<String>('feed-error-card')),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Next card'), findsNothing);

    failMode = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byType(TwoLayerStoryCard), findsNWidgets(6));
  });

  testWidgets('semantics flags: headers, toggled, selected, expanded, filter',
      (tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final handle = tester.ensureSemantics();
    try {
      final stories = sampleStories();
      await tester.pumpWidget(
        ChairsideApp(
          initialStories: stories,
          noddedStoryIds: <String>{stories.first.id},
          savedStoryIds: <String>{stories.first.id},
          initialPreferences: const ComfortPreferences(cancerTag: 'Breast'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(find.text('Chairside')),
        matchesSemantics(label: 'Chairside', isHeader: true),
      );

      expect(
        tester.getSemantics(find.text(stories.first.headline)),
        isSemantics(isHeader: true),
      );

      final nodFinder = find.ancestor(
        of: find.text('Noted quietly').first,
        matching: find.byType(OutlinedButton),
      );
      expect(
        tester.getSemantics(nodFinder),
        isSemantics(
          isButton: true,
          hasToggledState: true,
          isToggled: true,
        ),
      );

      final saveFinder = find.ancestor(
        of: find.text('Saved for my oncologist').first,
        matching: find.byType(OutlinedButton),
      );
      expect(
        tester.getSemantics(saveFinder),
        isSemantics(
          isButton: true,
          hasToggledState: true,
          isToggled: true,
        ),
      );

      // Filter button announces active filter.
      expect(
        tester.getSemantics(
          find.ancestor(
            of: find.text('Filter'),
            matching: find.byType(TextButton),
          ),
        ),
        isSemantics(
          label: 'Filter, currently Breast',
          isButton: true,
        ),
      );

      // Layer 1 header exposes collapsed semantics without merging action buttons.
      final headerNode = tester.getSemantics(find.text(stories.first.headline));
      final nodNode = tester.getSemantics(nodFinder);
      final saveNode = tester.getSemantics(saveFinder);
      final notesNode = tester.getSemantics(
        find.ancestor(
          of: find.text('Study notes').first,
          matching: find.byType(TextButton),
        ),
      );
      expect(headerNode.id, isNot(nodNode.id));
      expect(nodNode.id, isNot(saveNode.id));
      expect(notesNode.id, isNot(nodNode.id));
      expect(
        notesNode,
        isSemantics(
          isButton: true,
          hasExpandedState: true,
          isExpanded: false,
        ),
      );

      // Expanding card toggles expanded semantics to true.
      await tester.ensureVisible(find.text('Study notes').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Study notes').first);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(
          find.ancestor(
            of: find.text('Close').first,
            matching: find.byType(TextButton),
          ),
        ),
        isSemantics(
          isButton: true,
          hasExpandedState: true,
          isExpanded: true,
        ),
      );

      // Open diagnosis sheet and verify header + selected flags.
      await tester.tap(find.text('Filter'));
      await tester.pumpAndSettle();

      expect(
        tester.getSemantics(find.text('Diagnosis filter')),
        isSemantics(isHeader: true),
      );
      expect(
        tester.getSemantics(find.text('Breast').last),
        isSemantics(isButton: true, isSelected: true),
      );
      expect(
        tester.getSemantics(find.text('Lung').last),
        isSemantics(isButton: true, isSelected: false),
      );
    } finally {
      handle.dispose();
    }
  });

  testWidgets('QuietNodButton triggers haptic only when toggling un-nodded to nodded',
      (tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final haptics = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        haptics.add('${call.arguments}');
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final stories = sampleStories();
    await tester.pumpWidget(ChairsideApp(initialStories: stories));
    await tester.pumpAndSettle();

    final nodFinder = find.ancestor(
      of: find.text('Leave a quiet nod').first,
      matching: find.byType(OutlinedButton),
    );
    await tester.ensureVisible(nodFinder);
    await tester.pumpAndSettle();
    await tester.tap(nodFinder);
    await tester.pumpAndSettle();
    expect(haptics.length, 1);

    // Un-nodding produces zero haptic calls.
    final sentFinder = find.ancestor(
      of: find.text('Noted quietly').first,
      matching: find.byType(OutlinedButton),
    );
    await tester.tap(sentFinder);
    await tester.pumpAndSettle();
    expect(haptics.length, 1);
  });

  testWidgets('no overflow at 3.1x scale on 320x568 for iOS and Android',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    final stories = <Story>[
      makeTestStory(
        id: 's1',
        approvalPathway: 'accelerated',
        correctionNote: 'Clarified endpoint dates.',
        sourcePublishedAt: DateTime.utc(2025, 1, 17),
      ),
      ...sampleStories().skip(1),
    ];

    for (final platform in <TargetPlatform>[
      TargetPlatform.iOS,
      TargetPlatform.android,
    ]) {
      debugDefaultTargetPlatformOverride = platform;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData.fromView(tester.view).copyWith(
            textScaler: const TextScaler.linear(3.1),
          ),
          child: ChairsideApp(
            initialStories: stories,
            expandedStoryId: 's1',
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

      await tester.ensureVisible(
        find.text('About, safety & editorial standards'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('About, safety & editorial standards'));
      await tester.pumpAndSettle();
      expect(find.text(AppConfig.medicalDisclaimerVerbatim), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Done').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done').last);
      await tester.pumpAndSettle();
      expect(find.text('Done'), findsNothing);

      await tester.ensureVisible(find.text('Filter'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Filter'));
      await tester.pumpAndSettle();
      expect(find.text('Diagnosis filter'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.text('Melanoma'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Melanoma'));
      await tester.pumpAndSettle();
      expect(find.text('Show all cancer advances'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('next card uses Scrollable.ensureVisible and syncs overlay style',
      (tester) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final stories = sampleStories();
    await tester.pumpWidget(
      ChairsideApp(
        initialStories: stories,
        expandedStoryId: stories.first.id,
        initialPreferences: const ComfortPreferences(paperMode: true),
      ),
    );
    await tester.pumpAndSettle();

    final annotated = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
      find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
    );
    expect(annotated.value.statusBarIconBrightness, Brightness.dark);

    final card2Finder = find.text(stories[1].headline);
    final initialDy = tester.getTopLeft(card2Finder).dy;
    await tester.tap(find.text('Next card'));
    await tester.pumpAndSettle();
    final scrolledDy = tester.getTopLeft(card2Finder).dy;
    expect(scrolledDy, lessThan(initialDy));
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

  group('Pass 2 Prompt 6 hardening', () {
    test('AppConfig rejects cleartext HTTP and invalid Supabase URLs', () {
      expect(
        AppConfig.normalizeBaseUrl('https://example.supabase.co///'),
        'https://example.supabase.co',
      );
      expect(
        AppConfig.normalizeBaseUrl('http://example.supabase.co'),
        isEmpty,
      );
      expect(
        AppConfig.normalizeBaseUrl('https://user:pass@example.supabase.co'),
        isEmpty,
      );
      expect(
        AppConfig.normalizeBaseUrl('https://example.supabase.co?foo=bar'),
        isEmpty,
      );
      expect(
        () => CachedRestFeedRepository(
          baseUrl: 'http://example.supabase.co',
          anonKey: 'anon-key',
        ),
        throwsStateError,
      );
      expect(
        () => defaultFeedRepository(
          isReleaseMode: true,
          supabaseUrl: 'http://example.supabase.co',
          supabaseAnonKey: 'anon-key',
        ),
        throwsStateError,
      );
      expect(
        defaultFeedRepository(
          isReleaseMode: false,
          supabaseUrl: 'http://example.supabase.co',
          supabaseAnonKey: 'anon-key',
        ),
        isA<MockFeedRepository>(),
      );
    });

    test(
        'Story resolves hostnames for empty or Primary Source, compares all fields, and EditionPayload skips malformed rows',
        () {
      const hostExpectations = <String, String>{
        'https://www.fda.gov/drugs/news': 'U.S. FDA',
        'https://www.nejm.org/doi/full/10.1056/example': 'NEJM',
        'https://www.thelancet.com/journals/lanonc/article': 'The Lancet',
        'https://jamanetwork.com/journals/jamaoncology/article':
            'JAMA Oncology',
        'https://pubmed.ncbi.nlm.nih.gov/31838011/': 'PubMed',
        'https://www.ema.europa.eu/en/medicines': 'European Medicines Agency',
        'https://www.gov.uk/government/organisations/mhra': 'UK MHRA',
        'https://www.canada.ca/en/health-canada.html': 'Health Canada',
      };

      for (final entry in hostExpectations.entries) {
        for (final rawSource in <String?>[
          null,
          '   ',
          'Primary Source',
          'primary source',
        ]) {
          final story = Story(
            id: 'id-1',
            badge: 'Phase III Trial \u00B7 Breast',
            cancerTag: 'Breast',
            headline: 'Headline',
            whyItMatters: 'Why it matters.',
            layerTwoBody: 'Layer two.',
            studyContext: 'Study context.',
            primarySourceLabel: 'Read source',
            primarySourceUrl: entry.key,
            sourceName: rawSource,
          );
          expect(story.resolvedSourceName, entry.value);
        }
      }

      final base = makeTestStory(id: 'eq-1');
      final editedHeadline = Story(
        id: base.id,
        badge: base.badge,
        cancerTag: base.cancerTag,
        headline: 'Updated headline after editorial correction',
        whyItMatters: base.whyItMatters,
        layerTwoBody: base.layerTwoBody,
        studyContext: base.studyContext,
        primarySourceLabel: base.primarySourceLabel,
        primarySourceUrl: base.primarySourceUrl,
        sourceName: base.sourceName,
        publishedAt: base.publishedAt,
        jurisdiction: base.jurisdiction,
        approvalPathway: base.approvalPathway,
        isSupportiveCare: base.isSupportiveCare,
      );
      expect(base == editedHeadline, isFalse);
      expect(base.hashCode, isNot(editedHeadline.hashCode));

      final sampleJson = sampleStories().map((s) => s.toJson()).toList();
      final payload = EditionPayload.fromJson(<String, dynamic>{
        'edition_date': '2026-12-06',
        'stories': <dynamic>[
          sampleJson[0],
          'not-a-map',
          const <String, dynamic>{'id': 'broken-missing-fields'},
          sampleJson[1],
        ],
      });
      expect(payload.stories.length, 2);
      expect(payload.stories[0].id, sampleStories()[0].id);
      expect(payload.stories[1].id, sampleStories()[1].id);
    });

    test(
        'file-backed cache writes cached_at JSON, purges legacy SharedPreferences key, detects >7d staleness, and refuses empty [] overwrite',
        () async {
      final tempDir = Directory.systemTemp.createTempSync('chairside_cache_test_');
      addTearDown(() => tempDir.deleteSync(recursive: true));
      final cachePath =
          '${tempDir.path}${Platform.pathSeparator}edition_cache.json';
      final store = FileEditionCacheStore(filePath: cachePath);

      final fixedNow = DateTime.utc(2026, 12, 8, 12, 0);
      SharedPreferences.setMockInitialValues(<String, Object>{
        CachedRestFeedRepository.cacheKey: '{"legacy": true}',
      });

      var mode = 'success';
      final client = MockClient((http.Request _) async {
        if (mode == 'success') {
          return http.Response(
            jsonEncode(sampleStories().map((s) => s.toJson()).toList()),
            200,
          );
        }
        if (mode == 'empty') {
          return http.Response('[]', 200);
        }
        return http.Response('offline', 503);
      });

      final repo = CachedRestFeedRepository(
        client: client,
        baseUrl: 'https://example.supabase.co',
        anonKey: 'anon-key',
        isReleaseMode: true,
        cacheStore: store,
        clock: () => fixedNow,
      );

      final fresh = await repo.loadEdition();
      expect(fresh.fromCache, isFalse);
      expect(fresh.stories.length, 6);
      expect(fresh.cachedAt, fixedNow);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(CachedRestFeedRepository.cacheKey), isNull);
      final rawFile = File(cachePath).readAsStringSync();
      final decodedFile = jsonDecode(rawFile) as Map<String, dynamic>;
      expect(decodedFile['cached_at'], fixedNow.toUtc().toIso8601String());

      // Empty [] server response never overwrites the valid non-empty cache.
      mode = 'empty';
      final preserved = await repo.loadEdition();
      expect(preserved.fromCache, isTrue);
      expect(preserved.stories.length, 6);
      expect(preserved.cachedAt, fixedNow);

      // Stale threshold (> 7 days) reports true via isStaleAt.
      mode = 'offline';
      final offline = await repo.loadEdition();
      expect(offline.isStaleAt(fixedNow.add(const Duration(days: 7))), isFalse);
      expect(
        offline.isStaleAt(fixedNow.add(const Duration(days: 7, minutes: 1))),
        isTrue,
      );
    });

    test('FeedNotifier coalesces concurrent loads', () async {
      var networkCalls = 0;
      final stories = sampleStories();
      final completer = Completer<EditionPayload>();
      final firstFetchRepo = _DeferredTestRepository(() {
        networkCalls++;
        return completer.future;
      });

      final notifier = FeedNotifier(
        firstFetchRepo,
        restoreLocalMarks: false,
      );
      expect(networkCalls, 1);

      final second = notifier.load();
      final third = notifier.load();
      expect(networkCalls, 1);

      completer.complete(
        EditionPayload(
          editionDate: '2026-12-06',
          stories: stories,
          fromCache: true,
          cachedAt: DateTime.now().toUtc().subtract(const Duration(days: 9)),
        ),
      );
      await Future.wait<void>(<Future<void>>[second, third]);
      expect(networkCalls, 1);
      expect(notifier.state.isOfflineCache, isTrue);
      expect(notifier.state.isStaleCache, isTrue);
      notifier.dispose();
    });

    testWidgets('Retry while offline shows Checking... and stale notice',
        (tester) async {
      final stories = sampleStories();
      final offlineRepo = _DeferredTestRepository(
        () async => EditionPayload(
          editionDate: '2026-12-06',
          stories: stories,
          fromCache: true,
          cachedAt: DateTime.now().toUtc().subtract(const Duration(days: 9)),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            feedRepositoryProvider.overrideWithValue(offlineRepo),
          ],
          child: const ChairsideApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);
      expect(
        find.text('Saved edition is more than 7 days old.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Retry'));
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.text('Checking...'), findsOneWidget);

      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);
    });

    testWidgets(
        'SafeUrlLauncher shows modal fallback above AboutSafetySheet and stays quiet on iOS in-app browser false return',
        (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      showAdaptiveSheet<void>(
                        context: context,
                        builder: (_) => AboutSafetySheet(
                          urlLauncher: (uri, mode) async => false,
                        ),
                      );
                    },
                    child: const Text('Open About'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open About'));
      await tester.pumpAndSettle();

      final contactButton = find.text('Contact ${AppConfig.editorialEmail}');
      await tester.ensureVisible(contactButton);
      await tester.pumpAndSettle();
      await tester.tap(contactButton);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey<String>('safe-url-fallback-dialog')),
        findsOneWidget,
      );
      expect(find.text('Copy email'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('safe-url-fallback-dialog')),
        findsNothing,
      );
      expect(find.text('About, safety & editorial standards'), findsOneWidget);

      // iOS SFSafariViewController returning false on early dismissal does not flash modal.
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      LaunchMode? capturedMode;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.iOS),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  await SafeUrlLauncher.open(
                    context,
                    'https://readchairside.com/privacy',
                    launcher: (uri, mode) async {
                      capturedMode = mode;
                      return false;
                    },
                  );
                },
                child: const Text('Open iOS Link'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open iOS Link'));
      await tester.pumpAndSettle();
      expect(capturedMode, LaunchMode.inAppBrowserView);
      expect(
        find.byKey(const ValueKey<String>('safe-url-fallback-dialog')),
        findsNothing,
      );
    });

    testWidgets(
        'pre-warmed ComfortPreferences avoids cold-start theme flash and guards against async restore race',
        (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        ComfortPreferencesNotifier.storageKey: jsonEncode(
          const ComfortPreferences(paperMode: true, textScale: 1.2).toJson(),
        ),
      });

      final prewarmed = await ComfortPreferencesNotifier.loadInitial();
      expect(prewarmed.paperMode, isTrue);
      expect(prewarmed.textScale, 1.2);

      await tester.pumpWidget(
        ChairsideApp(
          initialStories: sampleStories(),
          initialPreferences: prewarmed,
        ),
      );
      // Verify on the very first frame (before pumpAndSettle) that Warm Paper is active.
      final firstFrameScaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(firstFrameScaffold.backgroundColor, CompanionTokens.warmPaper.canvas);
      await tester.pumpAndSettle();

      // Mutation during in-flight async restore is never overwritten.
      SharedPreferences.setMockInitialValues(<String, Object>{
        ComfortPreferencesNotifier.storageKey: jsonEncode(
          const ComfortPreferences(paperMode: false).toJson(),
        ),
      });
      final raceNotifier = ComfortPreferencesNotifier();
      raceNotifier.setPaperMode(true);
      await tester.pump(const Duration(milliseconds: 40));
      expect(raceNotifier.state.paperMode, isTrue);
      raceNotifier.dispose();
    });

    test('ComfortTextScaler preserves non-linear system curve and enforces 3.1x cap',
        () {
      const nonLinear = _NonLinearTestScaler();
      const scaler = ComfortTextScaler(
        systemScaler: nonLinear,
        multiplier: 1.2,
      );
      // Body size 14 * 2.0 (non-linear) * 1.2 = 33.6 (< 14 * 3.1 = 43.4).
      expect(scaler.scale(14), closeTo(33.6, 0.001));
      // Display size 32 * 1.4 (non-linear) * 1.2 = 53.76 (preserves gentler curve).
      expect(scaler.scale(32), closeTo(53.76, 0.001));

      // Extreme curve + Comfort 1.4x still clamps to 3.1x ceiling.
      const highLinear = ComfortTextScaler(
        systemScaler: TextScaler.linear(2.8),
        multiplier: 1.4,
      );
      expect(highLinear.scale(16), closeTo(16 * 3.1, 0.001));
    });

    testWidgets(
        'in-app Open-source & font licenses reader shows OFL notices with zero overflow at 3.1x on 320x568',
        (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      registerBundledFontLicenses();

      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData.fromView(tester.view).copyWith(
            textScaler: const TextScaler.linear(3.1),
          ),
          child: ChairsideApp(initialStories: sampleStories()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Comfort'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.text('About, safety & editorial standards'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('About, safety & editorial standards'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Open-source & font licenses'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open-source & font licenses'));
      await tester.pump();
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await tester.pumpAndSettle();

      expect(find.byType(LicensesSheet), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text(
          'Atkinson Hyperlegible Mono, Atkinson Hyperlegible Next, Source Serif 4',
        ),
        150,
        scrollable: find.descendant(
          of: find.byType(LicensesSheet),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Source Serif 4'), findsAtLeastNWidgets(1));
      expect(
        find.textContaining('Atkinson Hyperlegible Next'),
        findsAtLeastNWidgets(1),
      );
      expect(
        find.textContaining('Atkinson Hyperlegible Mono'),
        findsAtLeastNWidgets(1),
      );
      await tester.scrollUntilVisible(
        find.textContaining('SIL OPEN FONT LICENSE'),
        200,
        scrollable: find.descendant(
          of: find.byType(LicensesSheet),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('SIL OPEN FONT LICENSE'),
        findsAtLeastNWidgets(1),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Pass 2 Prompt 7 a11y, typography, layout & disclaimer', () {
    testWidgets(
        'LayerOne headline semantics are unmerged, touch tap expands, Layer 2 close & link semantics and EndOfFeedCard header work cleanly',
        (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final handle = tester.ensureSemantics();
      try {
        final stories = sampleStories();
        await tester.pumpWidget(ChairsideApp(initialStories: stories));
        await tester.pumpAndSettle();

        final headlineNode =
            tester.getSemantics(find.text(stories.first.headline));
        final whyNode =
            tester.getSemantics(find.text(stories.first.whyItMatters));
        expect(
          headlineNode,
          isSemantics(
            isHeader: true,
            label: stories.first.headline,
            hasTapAction: false,
          ),
        );
        expect(headlineNode.id, isNot(whyNode.id));
        expect(whyNode.label, stories.first.whyItMatters);

        // Spoken metadata avoids middot punctuation and stays isolated from body.
        final badgeNode =
            tester.getSemantics(find.text(stories.first.formattedBadge));
        expect(badgeNode.label, isNot(contains('\u00B7')));
        expect(badgeNode.label, contains(', '));
        expect(badgeNode.label, isNot(contains(stories.first.whyItMatters)));

        final dateNode = tester.getSemantics(find.text('\u00B7 Jan 17, 2025'));
        expect(dateNode.label, isNot(contains('\u00B7')));
        expect(dateNode.label, contains('Jan 17, 2025'));
        expect(dateNode.label, isNot(contains(stories.first.whyItMatters)));

        // Sighted touch-tap on Layer 1 headline still expands Layer 2.
        await tester.tap(find.text(stories.first.headline));
        await tester.pumpAndSettle();
        expect(find.text(stories.first.layerTwoBody), findsOneWidget);

        final closeButtonNode = tester.getSemantics(
          find.ancestor(
            of: find.text('Close').first,
            matching: find.byType(TextButton),
          ),
        );
        expect(
          closeButtonNode,
          isSemantics(
            label: 'Close study notes',
            isButton: true,
            hasExpandedState: true,
            isExpanded: true,
          ),
        );

        final sourceLinkNode =
            tester.getSemantics(find.text(stories.first.primarySourceLabel));
        expect(sourceLinkNode, isSemantics(isLink: true));

        // Comfort text size segments expose natural percentage spoken labels.
        await tester.tap(find.text('Comfort'));
        await tester.pumpAndSettle();
        expect(
          tester.getSemantics(find.text('1.0x')),
          isSemantics(
            label: '100 percent',
            isButton: true,
            isSelected: true,
            isInMutuallyExclusiveGroup: true,
          ),
        );
        expect(
          tester.getSemantics(find.text('1.2x')),
          isSemantics(
            label: '120 percent',
            isButton: true,
            isSelected: false,
            isInMutuallyExclusiveGroup: true,
          ),
        );
        expect(
          tester.getSemantics(find.text('1.4x')),
          isSemantics(
            label: '140 percent',
            isButton: true,
            isSelected: false,
            isInMutuallyExclusiveGroup: true,
          ),
        );
        await tester.tap(find.text('Done').last);
        await tester.pumpAndSettle();

        // EndOfFeedCard exposes header semantics and Saved-specific ending copy.
        await tester.pumpWidget(
          ChairsideApp(
            key: UniqueKey(),
            initialStories: stories,
            savedStoryIds: <String>{stories.first.id},
            initialPreferences: const ComfortPreferences(
              cancerTag: ComfortPreferences.savedFilterTag,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(AppConfig.savedEndOfFeedMessage), findsOneWidget);
        expect(
          tester.getSemantics(find.text(AppConfig.savedEndOfFeedMessage)),
          isSemantics(
            label: AppConfig.savedEndOfFeedMessage,
            isHeader: true,
          ),
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets(
        'TypographyScale exposes explicit fontVariations and high-contrast + reduced-motion themes apply cleanly',
        (tester) async {
      for (final t in <CompanionTokens>[
        CompanionTokens.warmDark,
        CompanionTokens.warmPaper,
        CompanionTokens.warmDarkHighContrast,
        CompanionTokens.warmPaperHighContrast,
      ]) {
        for (final style in <TextStyle>[
          TypographyScale.headline(t),
          TypographyScale.bodyLayerOne(t),
          TypographyScale.bodyLayerTwo(t),
          TypographyScale.secondary(t),
          TypographyScale.uiLabel(t),
          TypographyScale.badge(t),
          TypographyScale.nodLabel(t, nodded: false),
          TypographyScale.nodLabel(t, nodded: true),
        ]) {
          expect(style.fontVariations, isNotNull);
          expect(style.fontVariations, isNotEmpty);
          final wght =
              style.fontVariations!.firstWhere((v) => v.axis == 'wght').value;
          expect(wght, style.fontWeight!.value.toDouble());
          expect(wght, greaterThanOrEqualTo(400));
        }
      }

      // High-contrast palettes satisfy >= 7.0:1 AAA across canvas, card, and well.
      for (final hc in <CompanionTokens>[
        CompanionTokens.warmDarkHighContrast,
        CompanionTokens.warmPaperHighContrast,
      ]) {
        for (final surface in <Color>[hc.canvas, hc.card, hc.well]) {
          expect(contrastRatio(hc.primaryText, surface),
              greaterThanOrEqualTo(7.0));
          expect(contrastRatio(hc.secondaryText, surface),
              greaterThanOrEqualTo(7.0));
          expect(contrastRatio(hc.sage, surface), greaterThanOrEqualTo(7.0));
          expect(contrastRatio(hc.amber, surface), greaterThanOrEqualTo(7.0));
          expect(contrastRatio(hc.controlBorder, surface),
              greaterThanOrEqualTo(4.5));
        }
        for (final c in <Color>[
          hc.canvas,
          hc.card,
          hc.well,
          hc.primaryText,
          hc.secondaryText,
          hc.sage,
          hc.amber,
        ]) {
          expect(c, isNot(const Color(0xFFFFFFFF)));
          expect(c.b, lessThanOrEqualTo(math.max(c.r, c.g) + 0.08));
        }
      }

      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData.fromView(tester.view).copyWith(
            highContrast: true,
            disableAnimations: true,
          ),
          child: ChairsideApp(
            initialStories: sampleStories(),
            initialPreferences: const ComfortPreferences(paperMode: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(materialApp.themeAnimationDuration, Duration.zero);

      final scaffoldCtx = tester.element(find.byType(Scaffold));
      expect(scaffoldCtx.tokens.isHighContrast, isTrue);
      expect(scaffoldCtx.tokens.isPaper, isTrue);
      expect(
        scaffoldCtx.tokens.sage,
        CompanionTokens.warmPaperHighContrast.sage,
      );

      final dateWidget =
          tester.widget<Text>(find.text('\u00B7 Jan 17, 2025'));
      expect(dateWidget.style?.fontFamily, TypographyScale.monoFamily);
      expect(
        dateWidget.style?.fontVariations?.first.value,
        greaterThanOrEqualTo(400),
      );
    });

    testWidgets(
        'BottomThumbBar does not truncate at 1.4x on 320dp/375dp and sets systemNavigationBarContrastEnforced false',
        (tester) async {
      addTearDown(tester.view.reset);

      for (final screenSize in <Size>[
        const Size(320, 568),
        const Size(375, 667),
      ]) {
        tester.view.physicalSize = screenSize;
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(
          ChairsideApp(
            key: ValueKey<Size>(screenSize),
            initialStories: sampleStories(),
            initialPreferences: const ComfortPreferences(textScale: 1.4),
          ),
        );
        await tester.pumpAndSettle();

        final err = tester.takeException();
        expect(err, isNull, reason: 'overflow at $screenSize: $err');
        final nextCardText = tester.widget<Text>(find.text('Next card'));
        expect(nextCardText.overflow, TextOverflow.visible);
        expect(nextCardText.maxLines, isNull);

        for (final label in <String>['Filter', 'Comfort', 'Next card']) {
          final button = find.ancestor(
            of: find.text(label),
            matching: find.byType(TextButton),
          );
          expect(tester.getSize(button).height, greaterThanOrEqualTo(56));
        }

        final annotated = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
          find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
        );
        expect(annotated.value.systemNavigationBarContrastEnforced, isFalse);
      }
    });

    testWidgets(
        'QuietPresenceHeader keeps top 25% free of buttons and thumb-zone About opens AboutSafetySheet',
        (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(ChairsideApp(initialStories: sampleStories()));
        await tester.pumpAndSettle();

        expect(find.text(AppConfig.headerDisclaimerLine), findsOneWidget);
        expect(
          find.byKey(const ValueKey<String>('about-safety-header-button')),
          findsNothing,
        );

        final size = tester.view.physicalSize / tester.view.devicePixelRatio;
        for (final type in <Type>[
          IconButton,
          ElevatedButton,
          TextButton,
          OutlinedButton,
        ]) {
          for (final element in find.byType(type).evaluate()) {
            final box = element.renderObject as RenderBox;
            expect(
              box.localToGlobal(Offset.zero).dy,
              greaterThanOrEqualTo(size.height * 0.25),
              reason: 'top 25% calm zone must contain zero $type widgets',
            );
          }
        }

        final aboutBtn =
            find.byKey(const ValueKey<String>('about-safety-thumb-button'));
        expect(aboutBtn, findsOneWidget);
        expect(tester.getSize(aboutBtn).width, greaterThanOrEqualTo(56));
        expect(tester.getSize(aboutBtn).height, greaterThanOrEqualTo(56));
        expect(
          tester.getSemantics(aboutBtn),
          isSemantics(
            label: 'About, safety and editorial standards',
            isButton: true,
          ),
        );

        await tester.tap(aboutBtn);
        await tester.pumpAndSettle();
        expect(find.byType(AboutSafetySheet), findsOneWidget);
        expect(find.text(AppConfig.medicalDisclaimerVerbatim), findsOneWidget);
      } finally {
        handle.dispose();
      }
    });

    testWidgets(
        'filter switch resets scroll and expansion, Next card/Back to top move focus, and non-scrollable feed hides Next card',
        (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final stories = sampleStories();
      await tester.pumpWidget(ChairsideApp(initialStories: stories));
      await tester.pumpAndSettle();

      // Next card moves scroll down and places focus on card 2 headline.
      await tester.tap(find.text('Next card'));
      await tester.pumpAndSettle();
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'story-headline-${stories[1].id}',
      );
      final scrollableState = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      expect(scrollableState.position.pixels, greaterThan(0));

      // Expand card 2, then switch filter -> resets scroll, expansion, and atEnd.
      await tester.ensureVisible(find.text('Study notes').at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Study notes').at(1));
      await tester.pumpAndSettle();
      expect(find.text(stories[1].layerTwoBody), findsOneWidget);

      await tester.tap(find.text('Filter'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Breast').last);
      await tester.pumpAndSettle();
      expect(scrollableState.position.pixels, 0);
      expect(find.text(stories[1].layerTwoBody), findsNothing);

      // Jump to end and tap Back to top -> returns to top and focuses card 1 headline.
      await tester.pumpWidget(
        ChairsideApp(
          key: UniqueKey(),
          initialStories: stories,
          initialPreferences: const ComfortPreferences(),
          scrollToEnd: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Back to top'), findsOneWidget);
      await tester.tap(find.text('Back to top'));
      await tester.pumpAndSettle();
      final resetScrollState = tester.state<ScrollableState>(
        find.byType(Scrollable).first,
      );
      expect(resetScrollState.position.pixels, 0);
      expect(
        FocusManager.instance.primaryFocus?.debugLabel,
        'story-headline-${stories.first.id}',
      );

      // When 2 short stories fit inside a tall viewport, Next card is hidden.
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(
        ChairsideApp(
          key: UniqueKey(),
          initialStories: <Story>[
            makeTestStory(id: 'short-1', headline: 'Short 1'),
            makeTestStory(id: 'short-2', headline: 'Short 2'),
          ],
          initialPreferences: const ComfortPreferences(),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .maxScrollExtent,
        0.0,
      );
      expect(find.text('Next card'), findsNothing);

      // Compact landscape viewport (< 430dp height) keeps BottomThumbBar < 50% height.
      tester.view.physicalSize = const Size(844, 390);
      tester.view.devicePixelRatio = 1.0;
      await tester.pumpWidget(
        ChairsideApp(
          key: UniqueKey(),
          initialStories: stories,
          initialPreferences: const ComfortPreferences(),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(BottomThumbBar)).height,
        lessThan(390 * 0.5),
      );
    });

    testWidgets(
        'distinguishes server-empty vs filter-empty vs saved-empty copy and attaches liveRegion semantics',
        (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final handle = tester.ensureSemantics();
      try {
        // Server-wide 0 stories shows Refresh edition instead of filter reset copy.
        await tester.pumpWidget(
          const ChairsideApp(initialStories: <Story>[]),
        );
        await tester.pumpAndSettle();
        expect(find.text('No stories available right now'), findsOneWidget);
        expect(find.text('Refresh edition'), findsOneWidget);
        expect(find.text('Show all cancer advances'), findsNothing);
        expect(
          tester.getSemantics(
            find.byKey(const ValueKey<String>('empty-filter-card')),
          ),
          isSemantics(isLiveRegion: true),
        );

        // Diagnosis filter empty shows Show all cancer advances.
        await tester.pumpWidget(
          ChairsideApp(
            key: UniqueKey(),
            initialStories: sampleStories(),
            initialPreferences: const ComfortPreferences(cancerTag: 'Melanoma'),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('No Melanoma stories in this edition yet'),
          findsOneWidget,
        );
        expect(find.text('Show all cancer advances'), findsOneWidget);

        // Saved empty shows No saved stories yet.
        await tester.pumpWidget(
          ChairsideApp(
            key: UniqueKey(),
            initialStories: sampleStories(),
            initialPreferences: const ComfortPreferences(
              cancerTag: ComfortPreferences.savedFilterTag,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('No saved stories yet'), findsOneWidget);
        expect(find.text('Show all cancer advances'), findsOneWidget);

        // Loading indicator & error card expose liveRegion semantics.
        final completer = Completer<EditionPayload>();
        final deferredRepo = _DeferredTestRepository(() => completer.future);
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [feedRepositoryProvider.overrideWithValue(deferredRepo)],
            child: const ChairsideApp(),
          ),
        );
        await tester.pump();
        expect(
          tester.getSemantics(find.byType(AdaptiveLoadingIndicator)),
          isSemantics(isLiveRegion: true),
        );
        completer.completeError(
          const FeedUnavailableException('Offline test'),
        );
        await tester.pumpAndSettle();
        expect(
          tester.getSemantics(
            find.byKey(const ValueKey<String>('feed-error-card')),
          ),
          isSemantics(isLiveRegion: true),
        );
      } finally {
        handle.dispose();
      }
    });
  });

  group('Pass 2 Prompt 8 utilities, glossary, TTS & a11y guidelines', () {
    testWidgets(
        'meetsGuideline (Android/iOS tap targets, labels, text contrast) passes across Warm Dark and Warm Paper feed screens',
        (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ClinicToolsChannel.channel, (call) async {
        if (call.method == 'isTtsAvailable' ||
            call.method == 'speak' ||
            call.method == 'stopSpeech' ||
            call.method == 'shareText') {
          return true;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ClinicToolsChannel.channel, null);
      });

      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final stories = sampleStories();
      final handle = tester.ensureSemantics();
      try {
        for (final paperMode in <bool>[false, true]) {
          // Default feed screen.
          await tester.pumpWidget(
            ChairsideApp(
              key: ValueKey<String>('guideline-default-$paperMode'),
              initialStories: stories,
              initialPreferences: ComfortPreferences(paperMode: paperMode),
            ),
          );
          await tester.pumpAndSettle();

          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));

          // Active filter + expanded Layer 2 + expanded Plain-English glossary.
          await tester.pumpWidget(
            ChairsideApp(
              key: ValueKey<String>('guideline-expanded-$paperMode'),
              initialStories: stories,
              expandedStoryId: stories.first.id,
              savedStoryIds: <String>{stories.first.id},
              initialPreferences: ComfortPreferences(
                paperMode: paperMode,
                cancerTag: 'Breast',
              ),
            ),
          );
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pumpAndSettle();

          final glossaryToggle = find.byKey(
            ValueKey<String>('glossary-toggle-${stories.first.id}'),
          );
          await tester.ensureVisible(glossaryToggle);
          await tester.pumpAndSettle();
          await tester.tap(glossaryToggle);
          await tester.pumpAndSettle();

          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        }
      } finally {
        handle.dispose();
      }
    });

    testWidgets(
        'renders with zero overflow at 1.4x text scale on 568x320 landscape across Warm Dark and Warm Paper',
        (tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ClinicToolsChannel.channel, (call) async {
        if (call.method == 'isTtsAvailable') return true;
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ClinicToolsChannel.channel, null);
      });

      tester.view.physicalSize = const Size(568, 320);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final stories = sampleStories();

      for (final paperMode in <bool>[false, true]) {
        await tester.pumpWidget(
          ChairsideApp(
            key: ValueKey<String>('landscape-140-$paperMode'),
            initialStories: stories,
            expandedStoryId: stories.first.id,
            savedStoryIds: <String>{stories.first.id},
            initialPreferences: ComfortPreferences(
              paperMode: paperMode,
              textScale: 1.4,
              cancerTag: ComfortPreferences.savedFilterTag,
            ),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final addQuestionBtn = find.byKey(
          ValueKey<String>('add-question-${stories.first.id}'),
        );
        await tester.ensureVisible(addQuestionBtn);
        await tester.pumpAndSettle();
        await tester.tap(addQuestionBtn);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets(
        'Clinic Visit Prep persists private 280-char question + JSON snapshot, retains removed story with care-team warning, and supports native share + clipboard fallback',
        (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      var shareResult = true;
      final sharedCalls = <Map<String, Object?>>[];
      final copiedTexts = <String>[];

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ClinicToolsChannel.channel, (call) async {
        if (call.method == 'isTtsAvailable') return true;
        if (call.method == 'shareText') {
          final args = Map<String, Object?>.from(
            call.arguments as Map<dynamic, dynamic>,
          );
          sharedCalls.add(args);
          return shareResult;
        }
        return null;
      });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          final args = call.arguments as Map<dynamic, dynamic>;
          copiedTexts.add(args['text'] as String);
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ClinicToolsChannel.channel, null);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      final stories = sampleStories();
      var liveStories = stories;
      final repo = _DeferredTestRepository(() async {
        return EditionPayload(
          editionDate: '2026-12-07',
          stories: liveStories,
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [feedRepositoryProvider.overrideWithValue(repo)],
          child: const ChairsideApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Save first story and attach an inline private question (>280 chars clamped).
      final saveButton = find.ancestor(
        of: find.text('Save for my oncologist').first,
        matching: find.byType(OutlinedButton),
      );
      await tester.ensureVisible(saveButton);
      await tester.pumpAndSettle();
      await tester.tap(saveButton);
      await tester.pumpAndSettle();

      final addStoryQuestionBtn = find.byKey(
        ValueKey<String>('add-question-${stories.first.id}'),
      );
      await tester.ensureVisible(addStoryQuestionBtn);
      await tester.pumpAndSettle();
      await tester.tap(addStoryQuestionBtn);
      await tester.pumpAndSettle();

      // Verify 3 accessible 1-tap starter question chips (>= 48dp tall).
      for (int i = 0;
          i < InlineClinicQuestionEditor.starterQuestions.length;
          i++) {
        final chip = find.byKey(ValueKey<String>('starter-question-chip-$i'));
        expect(chip, findsOneWidget);
        expect(tester.getSize(chip).height, greaterThanOrEqualTo(48));
        expect(
          find.text(InlineClinicQuestionEditor.starterQuestions[i]),
          findsOneWidget,
        );
      }

      // Tapping chip 0 populates an empty field; tapping chip 2 appends with a space.
      final chip0 = find.byKey(const ValueKey<String>('starter-question-chip-0'));
      await tester.ensureVisible(chip0);
      await tester.pumpAndSettle();
      await tester.tap(chip0);
      await tester.pumpAndSettle();
      final questionInputFinder =
          find.byKey(ValueKey<String>('question-input-${stories.first.id}'));
      expect(
        tester.widget<TextField>(questionInputFinder).controller?.text,
        InlineClinicQuestionEditor.starterQuestions[0],
      );

      final chip2 = find.byKey(const ValueKey<String>('starter-question-chip-2'));
      await tester.ensureVisible(chip2);
      await tester.pumpAndSettle();
      await tester.tap(chip2);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(questionInputFinder).controller?.text,
        '${InlineClinicQuestionEditor.starterQuestions[0]} ${InlineClinicQuestionEditor.starterQuestions[2]}',
      );

      final longQuestion =
          'Ask Dr. Patel about corneal monitoring schedule. ${'x' * 280}';
      await tester.enterText(
        questionInputFinder,
        longQuestion,
      );
      await tester.pumpAndSettle();
      final saveNoteBtn = find.text('Save note');
      await tester.ensureVisible(saveNoteBtn);
      await tester.pumpAndSettle();
      await tester.tap(saveNoteBtn);
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      final rawSnapshots = prefs.getString(FeedNotifier.savedSnapshotsKey)!;
      final decodedSnapshots =
          jsonDecode(rawSnapshots) as Map<String, dynamic>;
      final savedEntry = SavedStoryEntry.fromJson(
        decodedSnapshots[stories.first.id] as Map<String, dynamic>,
      );
      expect(
        savedEntry.question.characters.length,
        lessThanOrEqualTo(AppConfig.maxClinicQuestionLength),
      );
      expect(
        savedEntry.question,
        startsWith('Ask Dr. Patel about corneal monitoring schedule.'),
      );
      expect(savedEntry.story.headline, stories.first.headline);

      // Refresh feed where story 1 is no longer present in the live feed.
      liveStories = stories.skip(1).toList();
      final endRefreshBtn = find.byKey(
        const ValueKey<String>('end-of-feed-refresh-button'),
      );
      await tester.ensureVisible(endRefreshBtn);
      await tester.pumpAndSettle();
      await tester.tap(endRefreshBtn);
      await tester.pumpAndSettle();

      // Switch to Saved view -> story 1 snapshot is retained with warning banner.
      await tester.tap(find.text('Filter'));
      await tester.pumpAndSettle();
      expect(find.text('Saved (1)'), findsOneWidget);
      await tester.tap(find.text('Saved (1)'));
      await tester.pumpAndSettle();

      expect(find.text(stories.first.headline), findsOneWidget);
      expect(
        find.text(AppConfig.inactiveSavedStoryBannerText),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('clinic-visit-prep-header')),
        findsOneWidget,
      );

      // Add general appointment question at the top of the Saved view.
      final generalAddBtn = find.byKey(
        const ValueKey<String>('clinic-visit-header-add-question'),
      );
      await tester.ensureVisible(generalAddBtn);
      await tester.pumpAndSettle();
      await tester.tap(generalAddBtn);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey<String>('clinic-visit-header-input')),
        'Bring list of current medications',
      );
      await tester.pumpAndSettle();
      final saveGeneralBtn = find.text('Save note');
      await tester.ensureVisible(saveGeneralBtn);
      await tester.pumpAndSettle();
      await tester.tap(saveGeneralBtn);
      await tester.pumpAndSettle();

      // Share / Print visit list via native MethodChannel.
      final shareBtn = find.byKey(
        const ValueKey<String>('share-visit-list-button'),
      );
      await tester.ensureVisible(shareBtn);
      await tester.pumpAndSettle();
      await tester.tap(shareBtn);
      await tester.pumpAndSettle();

      expect(sharedCalls.length, 1);
      final sharedText = sharedCalls.single['text'] as String;
      expect(sharedText, contains(stories.first.headline));
      expect(
        sharedText,
        contains('Ask Dr. Patel about corneal monitoring schedule.'),
      );
      expect(sharedText, contains('Bring list of current medications'));
      expect(sharedText, contains(stories.first.whyItMatters));
      expect(sharedText, contains(stories.first.studyContext));
      expect(sharedText, contains(stories.first.primarySourceUrl));
      expect(sharedText, contains(AppConfig.inactiveSavedStoryBannerText));
      expect(sharedText, contains(AppConfig.medicalDisclaimerVerbatim));

      // When native share is unavailable, falls back to clipboard + calm dialog.
      shareResult = false;
      await tester.tap(shareBtn);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('visit-list-copy-dialog')),
        findsOneWidget,
      );
      expect(copiedTexts.last, sharedText);
      await tester.tap(find.text('Copy visit list'));
      await tester.pumpAndSettle();
      expect(find.text('Visit list copied'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    });

    testWidgets(
        'offline clinical glossary prioritizes oncology terms, caps Layer 2 drawer at 4 terms, and toggles Show all N terms',
        (tester) async {
      final raw = File('assets/glossary/clinical_terms.json').readAsStringSync();
      final glossary = ClinicalGlossary.fromJsonString(raw);
      expect(glossary.terms.length, greaterThanOrEqualTo(28));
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
      expect(raw.contains('\u2014'), isFalse);
      expect(raw.contains('\u2013'), isFalse);

      // Verify priority assignment for general statistical/trial terms vs oncology terms.
      final byName = <String, GlossaryTerm>{
        for (final t in glossary.terms) t.term: t,
      };
      expect(byName['Antibody-drug conjugate (ADC)']?.priority, 1);
      expect(byName['Progression-free survival (PFS)']?.priority, 1);
      expect(byName['Neuropathy']?.priority, 1);
      expect(byName['Median']?.priority, 2);
      expect(byName['Randomized controlled trial (RCT)']?.priority, 2);
      expect(byName['Confidence interval (CI)']?.priority, 2);
      expect(byName['Statistically significant']?.priority, 2);
      expect(byName['Phase III trial']?.priority, 2);

      const detailedStory = Story(
        id: 'glossary-story-2',
        badge: 'Phase III Trial \u00B7 Breast Cancer',
        cancerTag: 'Breast',
        headline: 'RANDOMIZED trial evaluates ANTIBODY-DRUG CONJUGATE',
        whyItMatters:
            'Median PROGRESSION-FREE SURVIVAL reached 8.2 months (HR 0.65).',
        layerTwoBody:
            'Patients were followed for OVERALL SURVIVAL and peripheral neuropathy.',
        studyContext: 'Study context and limits: DOUBLE-BLIND trial (p = 0.001).',
        primarySourceLabel: 'Read study',
        primarySourceUrl: 'https://pubmed.ncbi.nlm.nih.gov/123456/',
      );
      final matched = glossary.matchStory(detailedStory);
      expect(matched.length, greaterThan(4));
      // Priority 1 terms sort ahead of priority 2 terms, then by first appearance.
      expect(
        matched.take(5).map((t) => t.term).toList(),
        <String>[
          'Antibody-drug conjugate (ADC)',
          'Progression-free survival (PFS)',
          'Hazard ratio (HR)',
          'Overall survival (OS)',
          'Neuropathy',
        ],
      );
      final matchedNames = matched.map((t) => t.term).toSet();
      expect(matchedNames, contains('Double-blind'));
      expect(matchedNames, isNot(contains('Biosimilar')));

      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ChairsideApp(
          initialStories: const <Story>[detailedStory],
          expandedStoryId: detailedStory.id,
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();

      final toggleFinder = find.byKey(
        ValueKey<String>('glossary-toggle-${detailedStory.id}'),
      );
      expect(toggleFinder, findsOneWidget);
      expect(
        find.text('Plain-English terms in this study (${matched.length})'),
        findsOneWidget,
      );
      await tester.ensureVisible(toggleFinder);
      await tester.pumpAndSettle();
      await tester.tap(toggleFinder);
      await tester.pumpAndSettle();

      // Initially capped at top 4 prioritized terms.
      expect(find.text('Antibody-drug conjugate (ADC)'), findsOneWidget);
      expect(find.text('Progression-free survival (PFS)'), findsOneWidget);
      expect(find.text('Hazard ratio (HR)'), findsOneWidget);
      expect(find.text('Overall survival (OS)'), findsOneWidget);
      expect(find.text('Neuropathy'), findsNothing);
      expect(find.text('Double-blind'), findsNothing);
      expect(find.text('Biosimilar'), findsNothing);

      final showAllBtn = find.byKey(
        ValueKey<String>('glossary-show-all-${detailedStory.id}'),
      );
      expect(showAllBtn, findsOneWidget);
      expect(find.text('Show all ${matched.length} terms'), findsOneWidget);
      expect(tester.getSize(showAllBtn).height, greaterThanOrEqualTo(52));

      await tester.ensureVisible(showAllBtn);
      await tester.pumpAndSettle();
      await tester.tap(showAllBtn);
      await tester.pumpAndSettle();

      expect(find.text('Neuropathy'), findsOneWidget);
      expect(find.text('Double-blind'), findsOneWidget);
      expect(find.text('Show fewer terms'), findsOneWidget);

      await tester.ensureVisible(showAllBtn);
      await tester.pumpAndSettle();
      await tester.tap(showAllBtn);
      await tester.pumpAndSettle();

      expect(find.text('Neuropathy'), findsNothing);
      expect(find.text('Show all ${matched.length} terms'), findsOneWidget);
    });

    testWidgets(
        'on-device Listen / Stop listening TTS reads Layer 1 or expanded Layer 2 and hides gracefully when unsupported',
        (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final stories = sampleStories();

      // Headless / unsupported runner: hides Listen pill with zero errors.
      await tester.pumpWidget(
        ChairsideApp(
          key: const ValueKey<String>('tts-unsupported'),
          initialStories: <Story>[stories.first],
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey<String>('listen-button-${stories.first.id}')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);

      // Supported native bridge: Listen -> speaks Layer 1, then expanded Layer 2.
      final spokenTexts = <String>[];
      var stopCalls = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ClinicToolsChannel.channel, (call) async {
        switch (call.method) {
          case 'isTtsAvailable':
            return true;
          case 'speak':
            final args = call.arguments as Map<dynamic, dynamic>;
            spokenTexts.add(args['text'] as String);
            return true;
          case 'stopSpeech':
            stopCalls++;
            return true;
          default:
            return null;
        }
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ClinicToolsChannel.channel, null);
      });

      await tester.pumpWidget(
        ChairsideApp(
          key: const ValueKey<String>('tts-supported'),
          initialStories: <Story>[stories.first],
        ),
      );
      await tester.pumpAndSettle();

      final listenFinder = find.byKey(
        ValueKey<String>('listen-button-${stories.first.id}'),
      );
      expect(listenFinder, findsOneWidget);
      expect(tester.getSize(listenFinder).height, greaterThanOrEqualTo(52));

      await tester.ensureVisible(listenFinder);
      await tester.pumpAndSettle();
      await tester.tap(listenFinder);
      await tester.pumpAndSettle();

      expect(find.text('Stop listening'), findsOneWidget);
      expect(spokenTexts.single, contains(stories.first.headline));
      expect(spokenTexts.single, contains(stories.first.whyItMatters));
      expect(spokenTexts.single, isNot(contains(stories.first.layerTwoBody)));

      // Simulate native completion callback -> resets to Listen.
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        ClinicToolsChannel.channel.name,
        ClinicToolsChannel.channel.codec.encodeMethodCall(
          const MethodCall('onSpeechFinished'),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(find.text('Listen'), findsOneWidget);

      // Expand Layer 2 and tap Listen -> includes Layer 2 study notes.
      await tester.ensureVisible(find.text('Study notes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Study notes'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(listenFinder);
      await tester.pumpAndSettle();
      await tester.tap(listenFinder);
      await tester.pumpAndSettle();

      expect(spokenTexts.last, contains(stories.first.layerTwoBody));
      expect(spokenTexts.last, contains(stories.first.studyContext));

      await tester.tap(listenFinder);
      await tester.pumpAndSettle();
      expect(stopCalls, greaterThanOrEqualTo(1));
      expect(find.text('Listen'), findsOneWidget);
    });

    testWidgets(
        'active-filter strip, compact non-button freshness stamp, and EndOfFeedCard Refresh work in both live and offline modes',
        (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);

      final stories = sampleStories();
      var loadCount = 0;
      var returnCache = false;
      final repo = _DeferredTestRepository(() async {
        loadCount++;
        return EditionPayload(
          editionDate: '2026-12-06',
          stories: stories,
          fromCache: returnCache,
          cachedAt: returnCache ? DateTime.utc(2026, 12, 6, 15, 0) : null,
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [feedRepositoryProvider.overrideWithValue(repo)],
          child: const ChairsideApp(
            initialPreferences: ComfortPreferences(cancerTag: 'Breast'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Showing: Breast'), findsOneWidget);
      expect(find.text('Edition: Dec 6, 2026 \u00B7 Breast'), findsOneWidget);
      expect(
        find.byKey(const ValueKey<String>('edition-refresh-button')),
        findsNothing,
      );

      final clearFilterBtn = find.byKey(
        const ValueKey<String>('clear-filter-button'),
      );
      expect(clearFilterBtn, findsOneWidget);
      expect(tester.getSize(clearFilterBtn).height, greaterThanOrEqualTo(48));

      // EndOfFeedCard exposes a 52dp single-tap Refresh button.
      final endRefreshBtn = find.byKey(
        const ValueKey<String>('end-of-feed-refresh-button'),
      );
      await tester.ensureVisible(endRefreshBtn);
      await tester.pumpAndSettle();
      expect(tester.getSize(endRefreshBtn).height, greaterThanOrEqualTo(52));

      returnCache = true;
      await tester.tap(endRefreshBtn);
      await tester.pumpAndSettle();
      expect(loadCount, 2);
      expect(
        find.text('Offline edition \u00B7 saved Dec 6, 2026 \u00B7 Breast'),
        findsOneWidget,
      );

      returnCache = false;
      await tester.ensureVisible(endRefreshBtn);
      await tester.pumpAndSettle();
      await tester.tap(endRefreshBtn);
      await tester.pumpAndSettle();
      expect(loadCount, 3);
      expect(find.text('Edition: Dec 6, 2026 \u00B7 Breast'), findsOneWidget);

      // Tap Show all clear pill -> resets filter to All Cancer Advances.
      await tester.ensureVisible(clearFilterBtn);
      await tester.pumpAndSettle();
      await tester.tap(clearFilterBtn);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey<String>('active-filter-strip')),
        findsNothing,
      );
      expect(find.text('Edition: Dec 6, 2026'), findsOneWidget);
      expect(find.byType(TwoLayerStoryCard), findsNWidgets(6));
    });

    testWidgets(
        'Android AdaptiveSegmentedControl isolates sage border and well fill to the selected segment only',
        (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      tester.view.physicalSize = const Size(1236, 2745);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        tester.view.reset();
      });

      await tester.pumpWidget(
        ChairsideApp(
          initialStories: sampleStories(),
          platform: TargetPlatform.android,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Comfort'));
      await tester.pumpAndSettle();

      expect(find.byType(SegmentedButton<double>), findsNothing);

      final selectedMaterial = tester.widget<Material>(
        find
            .ancestor(
              of: find.text('1.0x'),
              matching: find.byType(Material),
            )
            .first,
      );
      final unselectedMaterial = tester.widget<Material>(
        find
            .ancestor(
              of: find.text('1.2x'),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(selectedMaterial.color, CompanionTokens.warmDark.well);
      expect(unselectedMaterial.color, CompanionTokens.warmDark.card);

      final selectedShape = selectedMaterial.shape as RoundedRectangleBorder;
      final unselectedShape =
          unselectedMaterial.shape as RoundedRectangleBorder;
      expect(selectedShape.side.color, CompanionTokens.warmDark.sage);
      expect(selectedShape.side.width, 1.5);
      expect(
        unselectedShape.side.color,
        CompanionTokens.warmDark.controlBorder,
      );
      expect(unselectedShape.side.width, 1.0);
    });

    testWidgets(
        'ComfortSettingsSheet Check for updated edition refreshes feed, closes sheet, disables while loading, and stays overflow-free at 3.1x',
        (tester) async {
      tester.view.physicalSize = const Size(1179, 2556);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        tester.view.reset();
      });

      final stories = sampleStories();
      var loadCount = 0;
      Completer<EditionPayload>? pendingRefresh;
      final repo = _DeferredTestRepository(() async {
        loadCount++;
        if (pendingRefresh != null) {
          return pendingRefresh.future;
        }
        return EditionPayload(
          editionDate: '2026-12-06',
          stories: stories,
        );
      });

      await tester.pumpWidget(
        ProviderScope(
          overrides: [feedRepositoryProvider.overrideWithValue(repo)],
          child: const ChairsideApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(loadCount, 1);

      // Open Comfort sheet and verify 52dp refresh control.
      await tester.tap(find.text('Comfort'));
      await tester.pumpAndSettle();
      expect(find.text('Comfort settings'), findsOneWidget);

      final refreshBtn = find.byKey(
        const ValueKey<String>('comfort-refresh-edition-button'),
      );
      expect(refreshBtn, findsOneWidget);
      expect(find.text('Check for updated edition'), findsOneWidget);
      expect(tester.getSize(refreshBtn).height, greaterThanOrEqualTo(52));

      // Tapping refreshes the feed and closes ComfortSettingsSheet.
      await tester.tap(refreshBtn);
      await tester.pumpAndSettle();
      expect(find.text('Comfort settings'), findsNothing);
      expect(loadCount, 2);

      // While a refresh is in flight, button shows Checking for updates... and is disabled.
      pendingRefresh = Completer<EditionPayload>();
      await tester.tap(find.text('Comfort'));
      await tester.pumpAndSettle();
      await tester.tap(refreshBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(loadCount, 3);
      expect(find.text('Comfort settings'), findsNothing);

      await tester.tap(find.text('Comfort'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Checking for updates...'), findsOneWidget);
      final disabledButton = tester.widget<OutlinedButton>(refreshBtn);
      expect(disabledButton.onPressed, isNull);

      pendingRefresh.complete(
        EditionPayload(editionDate: '2026-12-06', stories: stories),
      );
      pendingRefresh = null;
      await tester.pumpAndSettle();

      // Verify 3.1x Dynamic Type on 320x568 remains overflow-free on iOS and Android.
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1.0;

      for (final platform in <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData.fromView(tester.view).copyWith(
              textScaler: const TextScaler.linear(3.1),
            ),
            child: ChairsideApp(
              key: ValueKey<String>('comfort-refresh-31x-${platform.name}'),
              initialStories: stories,
              platform: platform,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Comfort'));
        await tester.pumpAndSettle();
        expect(find.text('Comfort settings'), findsOneWidget);
        await tester.ensureVisible(refreshBtn);
        await tester.pumpAndSettle();
        expect(find.text('Check for updated edition'), findsOneWidget);
        expect(tester.getSize(refreshBtn).height, greaterThanOrEqualTo(52));
        expect(tester.takeException(), isNull);
      }
      debugDefaultTargetPlatformOverride = null;
    });
  });
}

class _DeferredTestRepository implements FeedRepository {
  const _DeferredTestRepository(this._loader);

  final Future<EditionPayload> Function() _loader;

  @override
  Future<EditionPayload> loadEdition() => _loader();
}

class _NonLinearTestScaler extends TextScaler {
  const _NonLinearTestScaler();

  @override
  double scale(double fontSize) {
    if (fontSize <= 16) return fontSize * 2.0;
    return fontSize * 1.4;
  }

  @override
  double get textScaleFactor => scale(1.0);
}
