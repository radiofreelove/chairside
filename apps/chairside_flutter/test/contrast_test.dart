import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/contrast.dart';

const _paper = Color(0xFFF1ECEC);
const _ink = Color(0xFF2A2230);
const _pale = Color(0xFF9A8F96);

void main() {
  Future<void> show(WidgetTester tester, Widget child) => tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: _paper,
        child: Center(child: child),
      ),
    ),
  );

  Text words(Color color) =>
      Text('Quiet company', style: TextStyle(color: color, fontSize: 15));

  testWidgets('dark words on light paper pass', (tester) async {
    await show(tester, words(_ink));
    await expectContrast(tester, atLeast: 7);
  });

  testWidgets('pale words on light paper fail', (tester) async {
    await show(tester, words(_pale));
    await expectLater(
      expectContrast(tester, atLeast: 4.5),
      throwsA(isA<TestFailure>()),
    );
  });

  testWidgets('one pale word in a sentence fails', (tester) async {
    await show(
      tester,
      const Text.rich(
        TextSpan(
          style: TextStyle(color: _ink, fontSize: 15),
          children: [
            TextSpan(text: 'Quiet '),
            TextSpan(
              text: 'company',
              style: TextStyle(color: _pale),
            ),
          ],
        ),
      ),
    );
    await expectLater(
      expectContrast(tester, atLeast: 4.5),
      throwsA(isA<TestFailure>()),
    );
  });

  testWidgets('words that are half faded fail', (tester) async {
    await show(tester, Opacity(opacity: 0.5, child: words(_ink)));
    await expectLater(
      expectContrast(tester, atLeast: 4.5),
      throwsA(isA<TestFailure>()),
    );
    await show(
      tester,
      FadeTransition(
        opacity: const AlwaysStoppedAnimation(0.5),
        child: words(_ink),
      ),
    );
    await expectLater(
      expectContrast(tester, atLeast: 4.5),
      throwsA(isA<TestFailure>()),
    );
  });

  testWidgets('words that are half on a dark surface fail', (tester) async {
    await show(
      tester,
      Stack(
        children: [
          const Positioned.fill(
            right: null,
            child: ColoredBox(color: _ink, child: SizedBox(width: 80)),
          ),
          Padding(padding: const EdgeInsets.all(8), child: words(_ink)),
        ],
      ),
    );
    await expectLater(
      expectContrast(tester, atLeast: 4.5),
      throwsA(isA<TestFailure>()),
    );
  });

  testWidgets('words behind a dock are not measured', (tester) async {
    await show(
      tester,
      Stack(
        alignment: Alignment.center,
        children: [
          words(_pale),
          const ColoredBox(
            color: _paper,
            child: SizedBox(width: 400, height: 100),
          ),
          words(_ink),
        ],
      ),
    );
    await expectContrast(tester, atLeast: 7);
  });

  testWidgets('the edge of a dock is not behind the words above it', (
    tester,
  ) async {
    const dock = ValueKey('dock');
    await show(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          words(_ink),
          const ColoredBox(
            key: dock,
            color: _ink,
            child: SizedBox(width: 400, height: 100),
          ),
        ],
      ),
    );
    await expectLater(
      expectContrast(tester, atLeast: 7),
      throwsA(isA<TestFailure>()),
    );
    await expectContrast(tester, atLeast: 7, floating: [dock]);
  });

  testWidgets('a page without words in sight is an error in the test', (
    tester,
  ) async {
    await show(tester, const SizedBox());
    await expectLater(
      expectContrast(tester, atLeast: 7),
      throwsA(isA<TestFailure>()),
    );
  });
}
