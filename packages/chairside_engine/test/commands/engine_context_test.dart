import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

void main() {
  test('new story ids are random version 4 UUIDs in lowercase', () {
    final ids = {for (var i = 0; i < 200; i++) randomUuid()};
    expect(ids, hasLength(200));
    for (final id in ids) {
      expect(isLowercaseUuid(id), isTrue, reason: id);
      expect(id[14], '4');
      expect('89ab', contains(id[19]));
    }
  });
}
