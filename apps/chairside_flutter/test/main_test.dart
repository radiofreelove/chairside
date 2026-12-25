import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_flutter/main.dart' as app;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('it opens the signed sample edition', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(393, 852);
    addTearDown(tester.view.reset);
    await tester.runAsync(app.main);
    await tester.pumpAndSettle();
    expect(find.text('Friday, 15 January'), findsOneWidget);
    expect(find.text(AppCopy.storyPosition(1, 6)), findsOneWidget);
  });

  testWidgets('a shared text goes to the clipboard, and the rest to the log', (
    tester,
  ) async {
    final copied = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') copied.add(call.arguments);
        return null;
      },
    );
    final logged = <String?>[];
    final log = debugPrint;
    debugPrint = (message, {wrapWidth}) => logged.add(message);
    var isDone = false;

    app.DeskDevice()
      ..share('My notes')
      ..printPage('<p>Page</p>')
      ..openLink('https://example.org/')
      ..speak(['One.', 'Two.'], whenDone: () => isDone = true)
      ..pauseSpeaking()
      ..resumeSpeaking()
      ..stopSpeaking();
    debugPrint = log;

    expect(copied, [
      {'text': 'My notes'},
    ]);
    expect(logged, [
      'Print: <p>Page</p>',
      'Open: https://example.org/',
      'Say: One.\nTwo.',
      'Pause speaking.',
      'Resume speaking.',
      'Stop speaking.',
    ]);
    // The button keeps saying Stop until it is pressed.
    expect(isDone, isFalse);
  });
}
