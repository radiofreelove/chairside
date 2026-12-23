import 'package:chairside_core/chairside_core.dart';
import 'package:test/test.dart';

void main() {
  test('every line icon is one path that both renderers can draw', () {
    // A move, lines, arcs, and a close. Nothing else, so a small parser can
    // read them.
    final known = RegExp(r'^M[MLHVAZmlhvaz0-9 .,-]+$');
    for (final icon in LineIcon.values) {
      expect(icon.path, matches(known), reason: icon.name);
      expect(icon.path, isNot(contains('  ')), reason: icon.name);
    }
  });

  test('no two icons look the same', () {
    expect({
      for (final icon in LineIcon.values) icon.path,
    }, hasLength(LineIcon.values.length));
  });
}
