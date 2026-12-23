import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/picture_comparator.dart';

void main() {
  late PictureComparator comparator;
  final known = Uri.parse('known.png');

  setUp(() async {
    final folder = Directory.systemTemp.createTempSync('pictures');
    addTearDown(() => folder.deleteSync(recursive: true));
    comparator = PictureComparator(Uri.file('${folder.path}/test.dart'));
    await comparator.update(known, await _picture(10, 10));
  });

  test('the same picture passes', () async {
    expect(await comparator.compare(await _picture(10, 10), known), isTrue);
  });

  test('a difference that nobody can see passes', () async {
    final picture = await _picture(10, 10, spot: 128 + 8);
    expect(await comparator.compare(picture, known), isTrue);
  });

  test('a single pixel that differs more fails', () async {
    final picture = await _picture(10, 10, spot: 128 + 9);
    await expectLater(
      comparator.compare(picture, known),
      throwsA(isA<FlutterError>()),
    );
  });

  test('another size fails', () async {
    await expectLater(
      comparator.compare(await _picture(10, 11), known),
      throwsA(isA<FlutterError>()),
    );
  });
}

/// A gray picture with one pixel of another gray.
Future<Uint8List> _picture(int width, int height, {int spot = 128}) async {
  final pixels = Uint8List(width * height * 4)
    ..fillRange(0, width * height * 4, 128);
  for (var i = 3; i < pixels.length; i += 4) {
    pixels[i] = 255;
  }
  pixels[4 * width] = spot;
  final decoded = Completer<Image>();
  decodeImageFromPixels(
    pixels,
    width,
    height,
    PixelFormat.rgba8888,
    decoded.complete,
  );
  final image = await decoded.future;
  final bytes = await image.toByteData(format: ImageByteFormat.png);
  image.dispose();
  return bytes!.buffer.asUint8List();
}
