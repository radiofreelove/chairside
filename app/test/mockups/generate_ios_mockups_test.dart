import 'dart:convert';
import 'dart:io';

import 'package:chairside/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// iPhone Retina golden mockup generator.
///
/// Run with:
/// flutter test --update-goldens test/mockups/generate_ios_mockups_test.dart
///
/// It writes 393 by 852 point renders at devicePixelRatio 3.0, which
/// produce 1179 by 2556 pixel PNG files, into docs/mockups/.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<Story> stories;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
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

  Widget frame(Widget child, {Color timeColor = const Color(0xFFEDE6DC)}) {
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

  Future<void> pumpPhone(WidgetTester tester, Widget app,
      {Color timeColor = const Color(0xFFEDE6DC)}) async {
    tester.view.physicalSize = const Size(1179, 2556);
    tester.view.devicePixelRatio = 3.0;
    tester.view.viewPadding = const FakeViewPadding(top: 177, bottom: 102); // 59pt and 34pt at 3x
    addTearDown(tester.view.reset);
    await tester.pumpWidget(frame(app, timeColor: timeColor));
    await tester.pumpAndSettle(const Duration(seconds: 2));
  }

  testWidgets('01 warm dark feed', (tester) async {
    await pumpPhone(
      tester,
      ChairsideApp(initialStories: stories),
    );
    await expectLater(
      find.byType(Material).first,
      matchesGoldenFile('../../../docs/mockups/01_ios_warm_dark_feed.png'),
    );
  });

  testWidgets('02 layer 2 expanded', (tester) async {
    await pumpPhone(
      tester,
      ChairsideApp(
        initialStories: stories,
        expandedStoryId: stories.first.id,
        noddedStoryIds: <String>{stories.first.id},
      ),
    );
    await expectLater(
      find.byType(Material).first,
      matchesGoldenFile('../../../docs/mockups/02_ios_layer2_expanded.png'),
    );
  });

  testWidgets('03 warm paper 140 percent left hand', (tester) async {
    await pumpPhone(
      tester,
      ChairsideApp(
        initialStories: stories,
        initialPreferences: const ComfortPreferences(
          paperMode: true,
          textScale: 1.4,
          thumbAlignment: ThumbAlignment.left,
        ),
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
    await pumpPhone(
      tester,
      ChairsideApp(initialStories: stories),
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
    await pumpPhone(
      tester,
      ChairsideApp(initialStories: stories, scrollToEnd: true),
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
    await expectLater(
      find.byType(Material).first,
      matchesGoldenFile('../../../docs/mockups/05_ios_caught_up_end_card.png'),
    );
  });
}
