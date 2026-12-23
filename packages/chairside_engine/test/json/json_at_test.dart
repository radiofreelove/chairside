import 'package:chairside_engine/chairside_engine.dart';
import 'package:test/test.dart';

void main() {
  const json = {
    'a': {
      'b': [
        {'c-d': 3},
        null,
      ],
    },
    'texts': ['one', 2, 'three'],
  };

  test('finds a value through maps and lists', () {
    expect(jsonAt<int>(json, 'a.b.0.c-d'), 3);
  });

  test('gives null for a missing step, a bad place, or another type', () {
    expect(jsonAt<int>(json, 'a.x.0'), isNull);
    expect(jsonAt<int>(json, 'a.b.2.c-d'), isNull);
    expect(jsonAt<int>(json, 'a.b.-1.c-d'), isNull);
    expect(jsonAt<int>(json, 'a.b.one'), isNull);
    expect(jsonAt<int>(json, 'a.b.0.c-d.e'), isNull);
    expect(jsonAt<String>(json, 'a.b.0.c-d'), isNull);
    expect(jsonAt<int>(null, 'a'), isNull);
  });

  test('gives an empty list when there is none', () {
    expect(jsonListAt(json, 'a.b'), hasLength(2));
    expect(jsonListAt(json, 'a'), isEmpty);
    expect(jsonListAt('text', 'a'), isEmpty);
  });

  test('keeps only the texts of a list', () {
    expect(jsonTextsAt(json, 'texts'), ['one', 'three']);
  });
}
