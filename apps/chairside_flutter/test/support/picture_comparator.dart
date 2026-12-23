import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

/// Compares a screen with its picture in the repository.
///
/// Two computers can round the edge of a letter a little differently. A
/// difference that nobody can see passes. Anything larger fails, even in a
/// single pixel, and the difference is drawn in a `failures` folder.
final class PictureComparator extends LocalFileComparator {
  /// Creates a comparator for the pictures beside [testFile].
  PictureComparator(super.testFile);

  /// The most that a color channel may differ, out of 255.
  static const _unseen = 8;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final known = Uint8List.fromList(await getGoldenBytes(golden));
    return await _looksTheSame(imageBytes, known) ||
        await super.compare(imageBytes, golden);
  }

  static Future<bool> _looksTheSame(Uint8List first, Uint8List second) async {
    final a = await _decode(first);
    final b = await _decode(second);
    if (a.width != b.width || a.pixels.length != b.pixels.length) return false;
    for (var i = 0; i < a.pixels.length; i++) {
      if ((a.pixels[i] - b.pixels[i]).abs() > _unseen) return false;
    }
    return true;
  }

  static Future<({int width, Uint8List pixels})> _decode(Uint8List png) async {
    final codec = await instantiateImageCodec(png);
    final image = (await codec.getNextFrame()).image;
    final pixels = await image.toByteData();
    final width = image.width;
    image.dispose();
    codec.dispose();
    return (width: width, pixels: pixels!.buffer.asUint8List());
  }
}
