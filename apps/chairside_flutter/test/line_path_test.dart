import 'package:chairside_core/chairside_core.dart';
import 'package:chairside_flutter/chairside_flutter.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads moves and lines, from a point or from the last one', () {
    final bounds = linePath('M2 3H10V8l-4 4h-2v1').getBounds();
    expect(bounds, const Rect.fromLTRB(2, 3, 10, 13));
  });

  test('reads numbers without a space between them', () {
    final bounds = linePath('M1.5.5l2-.25.5 4').getBounds();
    expect(bounds, const Rect.fromLTRB(1.5, 0.25, 4, 4.25));
  });

  test('repeats the last command for more numbers', () {
    expect(
      linePath('M0 0 4 0 4 6').getBounds(),
      linePath('M0 0L4 0L4 6').getBounds(),
    );
  });

  test('draws arcs and closes shapes', () {
    final circle = linePath('M12 3.5a8.5 8.5 0 1 0 0 17a8.5 8.5 0 1 0 0-17z');
    final bounds = circle.getBounds();
    expect(bounds.left, closeTo(3.5, 0.01));
    expect(bounds.right, closeTo(20.5, 0.01));
    expect(circle.contains(const Offset(12, 12)), isTrue);
  });

  test('refuses anything else', () {
    expect(() => linePath('M0 0C1 1 2 2 3 3'), throwsFormatException);
    expect(() => linePath('M0'), throwsFormatException);
  });

  test('every icon stays inside its square', () {
    const square = Rect.fromLTWH(0, 0, LineIcon.size, LineIcon.size);
    for (final icon in LineIcon.values) {
      final bounds = linePath(icon.path).getBounds();
      expect(square.contains(bounds.topLeft), isTrue, reason: icon.name);
      expect(square.contains(bounds.bottomRight), isTrue, reason: icon.name);
    }
  });
}
