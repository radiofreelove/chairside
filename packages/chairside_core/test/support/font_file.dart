import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Reads the few TrueType tables that the font tests need.
///
/// Layouts follow the OpenType specification: `head`, `hhea`, `name`, `fvar`,
/// and `cmap` subtable formats 4 and 12.
final class FontFile {
  FontFile._(this._data, this._tables);

  /// Opens the TrueType file at [path].
  factory FontFile.open(String path) {
    final data = ByteData.sublistView(File(path).readAsBytesSync());
    final tables = <String, int>{
      for (var i = 0; i < data.getUint16(4); i++)
        String.fromCharCodes([
          for (var j = 0; j < 4; j++) data.getUint8(12 + i * 16 + j),
        ]): data.getUint32(
          12 + i * 16 + 8,
        ),
    };
    return FontFile._(data, tables);
  }

  final ByteData _data;
  final Map<String, int> _tables;

  /// The Windows English names by name id.
  late final Map<int, String> names = _readNames();

  /// The least and greatest value of each variation axis.
  late final Map<String, (double, double)> axes = _readAxes();

  /// The height that the font itself asks for one line, as a multiple of its
  /// size.
  double get lineHeight {
    final table = _tables['hhea']!;
    final ascent = _data.getInt16(table + 4);
    final descent = _data.getInt16(table + 6);
    final gap = _data.getInt16(table + 8);
    return (ascent - descent + gap) / _data.getUint16(_tables['head']! + 18);
  }

  /// Every character that has its own glyph.
  late final Set<int> characters = _readCharacters();

  Map<int, String> _readNames() {
    final table = _tables['name']!;
    final strings = table + _data.getUint16(table + 4);
    final result = <int, String>{};
    for (var i = 0; i < _data.getUint16(table + 2); i++) {
      final record = table + 6 + i * 12;
      if (_data.getUint16(record) != 3) continue;
      final length = _data.getUint16(record + 8);
      final start = strings + _data.getUint16(record + 10);
      result[_data.getUint16(record + 6)] = String.fromCharCodes([
        for (var j = 0; j < length; j += 2) _data.getUint16(start + j),
      ]);
    }
    return result;
  }

  Map<String, (double, double)> _readAxes() {
    final table = _tables['fvar']!;
    final first = table + _data.getUint16(table + 4);
    final size = _data.getUint16(table + 10);
    return {
      for (var i = 0; i < _data.getUint16(table + 8); i++)
        ascii.decode([
          for (var j = 0; j < 4; j++) _data.getUint8(first + i * size + j),
        ]): (
          _data.getInt32(first + i * size + 4) / 65536,
          _data.getInt32(first + i * size + 12) / 65536,
        ),
    };
  }

  Set<int> _readCharacters() {
    final table = _tables['cmap']!;
    final result = <int>{};
    for (var i = 0; i < _data.getUint16(table + 2); i++) {
      final subtable = table + _data.getUint32(table + 4 + i * 8 + 4);
      switch (_data.getUint16(subtable)) {
        case 4:
          _readFormat4(subtable, result);
        case 12:
          for (var g = 0; g < _data.getUint32(subtable + 12); g++) {
            final group = subtable + 16 + g * 12;
            final last = _data.getUint32(group + 4);
            for (var c = _data.getUint32(group); c <= last; c++) {
              result.add(c);
            }
          }
      }
    }
    return result;
  }

  void _readFormat4(int subtable, Set<int> result) {
    final doubled = _data.getUint16(subtable + 6);
    final ends = subtable + 14;
    final starts = ends + doubled + 2;
    final deltas = starts + doubled;
    final offsets = deltas + doubled;
    for (var s = 0; s < doubled; s += 2) {
      final start = _data.getUint16(starts + s);
      final end = _data.getUint16(ends + s);
      final offset = _data.getUint16(offsets + s);
      for (var c = start; c <= end && c != 0xFFFF; c++) {
        final glyph = offset == 0
            ? (c + _data.getUint16(deltas + s)) & 0xFFFF
            : _data.getUint16(offsets + s + offset + (c - start) * 2);
        if (glyph != 0) result.add(c);
      }
    }
  }
}
