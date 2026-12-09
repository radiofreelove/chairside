import 'dart:convert';
import 'dart:io';

import 'package:chairside/main.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Dual-platform Retina golden mockup generator (iOS + Android).
///
/// Run with:
/// flutter test --update-goldens test/mockups/generate_ios_mockups_test.dart
///
/// Writes 393x852 iOS renders (1179x2556 px at 3x) and 412x915 Android renders
/// (1236x2745 px at 3x) into docs/mockups/.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<Story> stories;
  const MethodChannel clinicToolsChannel =
      MethodChannel('com.readchairside.app/clinic_tools');

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(clinicToolsChannel, (MethodCall call) async {
      switch (call.method) {
        case 'isTtsAvailable':
        case 'speak':
        case 'stopSpeech':
        case 'shareText':
          return true;
        default:
          return null;
      }
    });
    // Load the real bundled font bytes so goldens render genuine glyphs.
    for (final entry in <String, String>{
      'SourceSerif4': 'assets/fonts/SourceSerif4.ttf',
      'AtkinsonHyperlegibleNext': 'assets/fonts/AtkinsonHyperlegibleNext.ttf',
      'AtkinsonHyperlegibleMono': 'assets/fonts/AtkinsonHyperlegibleMono.ttf',
    }.entries) {
      final bytes = File(entry.value).readAsBytesSync();
      final loader = FontLoader(entry.key)
        ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      await loader.load();
    }

    final raw = File('assets/mock/sample_edition.json').readAsStringSync();
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    stories = EditionPayload.fromJson(decoded).stories;
  });

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(clinicToolsChannel, null);
  });

  Widget iosFrame(Widget child, {Color timeColor = const Color(0xFFEDE6DC)}) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Material(
        color: const Color(0xFF1A1715),
        child: Stack(
          children: <Widget>[
            Positioned.fill(child: child),
            // Status bar pill, Dynamic Island style.
            Positioned(
              top: 11,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  width: 112,
                  height: 34,
                  decoration: BoxDecoration(
                    color: const Color(0xFF000000),
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 18,
              left: 28,
              child: Text(
                '9:41',
                style: TextStyle(
                  fontFamily: 'AtkinsonHyperlegibleNext',
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: timeColor,
                ),
              ),
            ),
            // Home Indicator bar.
            Positioned(
              bottom: 8,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  width: 134,
                  height: 5,
                  decoration: BoxDecoration(
                    color: const Color(0xFFB8AFA3),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget androidFrame(
    Widget child, {
    Color timeColor = const Color(0xFFEDE6DC),
  }) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Material(
        color: const Color(0xFF1A1715),
        child: Stack(
          children: <Widget>[
            Positioned.fill(child: child),
            // Android punch-hole camera dot + status bar time.
            Positioned(
              top: 12,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  width: 16,
                  height: 16,
                  decoration: const BoxDecoration(
                    color: Color(0xFF000000),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 12,
              left: 24,
              child: Text(
                '9:41',
                style: TextStyle(
                  fontFamily: 'AtkinsonHyperlegibleNext',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: timeColor,
                ),
              ),
            ),
            // Android gesture navigation pill.
            Positioned(
              bottom: 8,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  width: 108,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFB8AFA3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> pumpIosPhone(
    WidgetTester tester,
    Widget app, {
    Color timeColor = const Color(0xFFEDE6DC),
  }) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3.0;
    tester.view.viewPadding =
        const FakeViewPadding(top: 177, bottom: 102); // 59pt and 34pt at 3x
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      tester.view.reset();
    });
    await tester.pumpWidget(iosFrame(app, timeColor: timeColor));
    await tester.pumpAndSettle(const Duration(seconds: 2));
  }

  Future<void> pumpAndroidPhone(
    WidgetTester tester,
    Widget app, {
    Color timeColor = const Color(0xFFEDE6DC),
  }) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    // 412x915 logical dp at 3.0 devicePixelRatio = 1236x2745 px.
    tester.view.physicalSize = const Size(1236, 2745);
    tester.view.devicePixelRatio = 3.0;
    tester.view.viewPadding =
        const FakeViewPadding(top: 108, bottom: 72); // 36dp and 24dp at 3x
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
      tester.view.reset();
    });
    await tester.pumpWidget(androidFrame(app, timeColor: timeColor));
    await tester.pumpAndSettle(const Duration(seconds: 2));
  }

  testWidgets('01 warm dark feed', (tester) async {
    await pumpIosPhone(
      tester,
      ChairsideApp(initialStories: stories, platform: TargetPlatform.iOS),
    );
    await expectLater(
      find.byType(Material).first,
      matchesGoldenFile('../../../docs/mockups/01_ios_warm_dark_feed.png'),
    );
  });

  testWidgets('02 layer 2 expanded', (tester) async {
    await pumpIosPhone(
      tester,
      ChairsideApp(
        initialStories: stories,
        expandedStoryId: stories.first.id,
        noddedStoryIds: <String>{stories.first.id},
        platform: TargetPlatform.iOS,
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pumpAndSettle();

    final glossaryToggle = find.byKey(
      ValueKey<String>('glossary-toggle-${stories.first.id}'),
    );
    expect(glossaryToggle, findsOneWidget);
    await tester.ensureVisible(glossaryToggle);
    await tester.pumpAndSettle();
    await tester.tap(glossaryToggle);
    await tester.pumpAndSettle();

    // Scroll Layer 2 study context and the expanded Plain-English glossary
    // cleanly into frame above BottomThumbBar.
    final studyContextFinder = find.text(stories.first.studyContext);
    await Scrollable.ensureVisible(
      studyContextFinder.evaluate().first,
      duration: Duration.zero,
      alignment: 0.0,
    );
    await tester.pumpAndSettle();
    final scrollState = tester.state<ScrollableState>(
      find.byType(Scrollable).first,
    );
    final nudged = (scrollState.position.pixels + 56.0).clamp(
      0.0,
      scrollState.position.maxScrollExtent,
    );
    scrollState.position.jumpTo(nudged);
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(Material).first,
      matchesGoldenFile('../../../docs/mockups/02_ios_layer2_expanded.png'),
    );
  });

  testWidgets('03 warm paper 140 percent left hand', (tester) async {
    await pumpIosPhone(
      tester,
      ChairsideApp(
        initialStories: stories,
        initialPreferences: const ComfortPreferences(
          paperMode: true,
          textScale: 1.4,
          thumbAlignment: ThumbAlignment.left,
        ),
        platform: TargetPlatform.iOS,
      ),
      timeColor: const Color(0xFF231F1C),
    );
    await expectLater(
      find.byType(Material).first,
      matchesGoldenFile(
          '../../../docs/mockups/03_ios_warm_paper_140pct_lefthand.png'),
    );
  });

  testWidgets('04 diagnosis filter sheet', (tester) async {
    await pumpIosPhone(
      tester,
      ChairsideApp(initialStories: stories, platform: TargetPlatform.iOS),
    );
    await tester.tap(find.text('Filter'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(Material).first,
      matchesGoldenFile(
          '../../../docs/mockups/04_ios_diagnosis_filter_sheet.png'),
    );
  });

  testWidgets('05 caught up end card', (tester) async {
    await pumpIosPhone(
      tester,
      ChairsideApp(
        initialStories: stories,
        scrollToEnd: true,
        platform: TargetPlatform.iOS,
      ),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
    await expectLater(
      find.byType(Material).first,
      matchesGoldenFile('../../../docs/mockups/05_ios_caught_up_end_card.png'),
    );
  });

  testWidgets('06 clinic visit prep', (tester) async {
    final savedStory = stories.first;
    await pumpIosPhone(
      tester,
      ChairsideApp(
        initialStories: stories,
        savedStoryIds: <String>{savedStory.id},
        initialSavedSnapshots: <String, SavedStoryEntry>{
          savedStory.id: SavedStoryEntry(
            story: savedStory,
            question:
                'Does this apply to my cancer type and stage? Ask about eye surface monitoring.',
          ),
        },
        initialGeneralVisitQuestion:
            'Which side effects should I call the clinic about right away?',
        initialPreferences: const ComfortPreferences(
          cancerTag: ComfortPreferences.savedFilterTag,
        ),
        platform: TargetPlatform.iOS,
      ),
    );
    final scrollState = tester.state<ScrollableState>(
      find.byType(Scrollable).first,
    );
    final target = 90.0.clamp(0.0, scrollState.position.maxScrollExtent);
    scrollState.position.jumpTo(target);
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(Material).first,
      matchesGoldenFile('../../../docs/mockups/06_ios_clinic_visit_prep.png'),
    );
  });

  testWidgets('07 android comfort sheet', (tester) async {
    await pumpAndroidPhone(
      tester,
      ChairsideApp(
        initialStories: stories,
        platform: TargetPlatform.android,
      ),
    );
    await tester.tap(find.text('Comfort'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(Material).first,
      matchesGoldenFile(
          '../../../docs/mockups/07_android_comfort_sheet.png'),
    );
  });
}
