import 'dart:async';
import 'dart:convert';

import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_core/samples.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'chairside_flutter.dart';

/// Opens the design twin with the signed sample edition.
///
/// It checks the signature as the iOS app does. Nothing is fetched, and
/// nothing is remembered after the window closes.
Future<void> main() async {
  final trustedKeys = await sampleTrustedKeys();
  final controller = ReaderController(
    trustedKeys: {
      for (final MapEntry(:key, :value) in trustedKeys.entries)
        key: decodeStrictBase64(value)!,
    },
    fetch: () async =>
        utf8.encode(jsonEncode(await signedSample(sampleEdition.toJson()))),
    device: const DeskDevice(),
    now: () => sampleNow,
  );
  runApp(ChairsideTwin(controller: controller));
  await controller.refresh();
}

/// A computer without the share sheet, the print sheet, or the voice of iOS.
///
/// Shared text goes to the clipboard. The rest is written to the log.
final class DeskDevice implements ReaderDevice {
  /// Creates the device.
  const DeskDevice();

  @override
  void share(String text) =>
      unawaited(Clipboard.setData(ClipboardData(text: text)));

  @override
  void printPage(String html) => debugPrint('Print: $html');

  @override
  void openLink(String url) => debugPrint('Open: $url');

  @override
  void speak(List<String> lines, {required void Function() whenDone}) =>
      debugPrint('Say: ${lines.join('\n')}');

  @override
  void pauseSpeaking() => debugPrint('Pause speaking.');

  @override
  void resumeSpeaking() => debugPrint('Resume speaking.');

  @override
  void stopSpeaking() => debugPrint('Stop speaking.');
}
