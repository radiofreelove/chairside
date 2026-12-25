import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';

/// The pixels of a PNG picture with eight bits a channel and no interlacing.
///
/// This reads only what the icon tests need. The layout and the five row
/// filters follow the PNG specification.
final class PngPixels {
  PngPixels._(this.width, this.height, this.hasAlpha, this._rows);

  /// Opens the picture at [path].
  factory PngPixels.open(String path) {
    final bytes = File(path).readAsBytesSync();
    final data = ByteData.sublistView(bytes);
    if (data.getUint32(0) != 0x89504e47) {
      throw FormatException('$path is not a PNG.');
    }
    final packed = BytesBuilder();
    for (var at = 8; at < bytes.length;) {
      final length = data.getUint32(at);
      if (String.fromCharCodes(bytes, at + 4, at + 8) == 'IDAT') {
        packed.add(Uint8List.sublistView(bytes, at + 8, at + 8 + length));
      }
      at += length + 12;
    }
    final channels = switch ((data.getUint8(24), data.getUint8(25))) {
      (8, 2) => 3,
      (8, 6) => 4,
      final other => throw FormatException('$path has pixels of kind $other.'),
    };
    if (data.getUint8(28) != 0) throw FormatException('$path is interlaced.');
    final width = data.getUint32(16);
    final height = data.getUint32(20);
    return PngPixels._(
      width,
      height,
      channels == 4,
      _unfilter(
        zlib.decode(packed.takeBytes()),
        width * channels,
        height,
        channels,
      ),
    );
  }

  /// The number of pixels in a row.
  final int width;

  /// The number of rows.
  final int height;

  /// Whether the picture could have see-through parts.
  final bool hasAlpha;

  final List<Uint8List> _rows;

  /// The color of the pixel at [x], [y], such as `#2F2131`.
  String hexAt(int x, int y) {
    final at = x * (hasAlpha ? 4 : 3);
    final rgb = Uint8List.sublistView(_rows[y], at, at + 3);
    return '#${encodeHex(rgb).toUpperCase()}';
  }
}

List<Uint8List> _unfilter(List<int> data, int length, int height, int step) {
  final rows = <Uint8List>[];
  var above = Uint8List(length);
  for (var y = 0; y < height; y++) {
    final start = y * (length + 1);
    final row = Uint8List(length);
    for (var i = 0; i < length; i++) {
      final left = i < step ? 0 : row[i - step];
      final corner = i < step ? 0 : above[i - step];
      row[i] =
          data[start + 1 + i] +
          switch (data[start]) {
            0 => 0,
            1 => left,
            2 => above[i],
            3 => (left + above[i]) ~/ 2,
            4 => _paeth(left, above[i], corner),
            final other => throw FormatException('Unknown row filter $other.'),
          };
    }
    rows.add(row);
    above = row;
  }
  return rows;
}

int _paeth(int left, int above, int corner) {
  final guess = left + above - corner;
  final (byLeft, byAbove, byCorner) = (
    (guess - left).abs(),
    (guess - above).abs(),
    (guess - corner).abs(),
  );
  if (byLeft <= byAbove && byLeft <= byCorner) return left;
  return byAbove <= byCorner ? above : corner;
}
