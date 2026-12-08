import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:chairside/main.dart';
import 'package:chairside/src/core/config/app_config.dart';
import 'package:chairside/src/core/links/safe_url_launcher.dart';
import 'package:chairside/src/design_system/adaptive_controls.dart';
import 'package:chairside/src/design_system/companion_tokens.dart';
import 'package:chairside/src/design_system/typography_scale.dart';
import 'package:chairside/src/features/feed/feed_notifier.dart';
import 'package:chairside/src/features/feed/feed_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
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
        'https://example.supabase.co/rest/v1/stories'
        '?select=*&status=eq.published&retraction_status=eq.clear'
        '&order=published_at.desc&limit=360',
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

    testWidgets('shows calm fallback snackbar when launch fails or throws',
        (tester) async {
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
        find.textContaining('No mail app found.'),
        findsOneWidget,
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

    // Zero interactive buttons in top 25% of screen.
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

    // Quiet nod and Save buttons measure at least 52dp tall with zero nod count.
    final nodButton = find.ancestor(
      of: find.text('Send a quiet nod').first,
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
    expect(find.text('Nod sent'), findsOneWidget);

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
        of: find.text('Nod sent').first,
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
      of: find.text('Send a quiet nod').first,
      matching: find.byType(OutlinedButton),
    );
    await tester.ensureVisible(nodFinder);
    await tester.pumpAndSettle();
    await tester.tap(nodFinder);
    await tester.pumpAndSettle();
    expect(haptics.length, 1);

    // Un-nodding produces zero haptic calls.
    final sentFinder = find.ancestor(
      of: find.text('Nod sent').first,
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
      await tester.ensureVisible(find.text('Done').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done').last);
      await tester.pumpAndSettle();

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
}
