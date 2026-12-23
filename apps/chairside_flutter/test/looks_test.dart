import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_flutter/chairside_flutter.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/contrast.dart';
import 'support/fit.dart';
import 'support/reader.dart';

/// Every screen in every palette, with and without motion and see-through
/// surfaces. The smallest screen shows the largest text.
void main() {
  for (final screen in Screen.values) {
    for (final look in Look.values) {
      for (final reduceMotion in const [false, true]) {
        for (final reduceTransparency in const [false, true]) {
          final name = [
            screen.name,
            look.name,
            if (reduceMotion) 'still',
            if (reduceTransparency) 'solid',
          ].join(', ');
          testWidgets(name, (tester) async {
            final semantics = tester.ensureSemantics();
            final reader = await Reader.open(
              tester,
              screen: screen,
              look: look,
              textScale: screen == Screen.small ? 3.1 : 1,
              reduceMotion: reduceMotion,
              reduceTransparency: reduceTransparency,
            );

            Future<void> check() async {
              expectEverythingFits(tester, screen);
              await expectContrast(
                tester,
                atLeast: look.highContrast ? 7 : 6,
                floating: [Dock.shapeKey, ReaderSheet.shapeKey],
              );
              for (final guideline in [
                labeledTapTargetGuideline,
                iOSTapTargetGuideline,
                androidTapTargetGuideline,
              ]) {
                await expectLater(tester, meetsGuideline(guideline));
              }
              final dock = tester.widget<DecoratedBox>(
                find.byKey(Dock.shapeKey),
              );
              final color = (dock.decoration as BoxDecoration).color!;
              expect(color.withValues(alpha: 1), look.palette.dock);
              expect(
                find.byType(BackdropFilter),
                reduceTransparency ? findsNothing : findsOneWidget,
              );
            }

            await check();
            await tester.tap(reader.button(AppCopy.dockNext));
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 60));
            expect(tester.hasRunningAnimations, !reduceMotion);
            await tester.pumpAndSettle();
            await reader.turn(5);
            await check();

            await reader.scroll(20000);
            await reader.press(AppCopy.dockComfort);
            await check();
            semantics.dispose();
          });
        }
      }
    }
  }
}
