import 'package:chairside_core/chairside_core.dart';
import 'package:flutter/widgets.dart';

final _command = RegExp('([MLHVAZmlhvaz])([^A-Za-z]*)');
final _number = RegExp(r'-?(?:[0-9]+\.?[0-9]*|\.[0-9]+)');

/// Reads the small part of SVG path data that the line icons use.
///
/// Throws a [FormatException] for any other command.
Path linePath(String data) {
  final path = Path();
  var at = Offset.zero;
  var start = Offset.zero;
  var read = 0;
  for (final match in _command.allMatches(data)) {
    if (match.start != read) break;
    read = match.end;
    final letter = match[1]!;
    final kind = letter.toUpperCase();
    final from = letter == kind ? Offset.zero : null;
    final numbers = [
      for (final number in _number.allMatches(match[2]!))
        double.parse(number[0]!),
    ];
    if (kind == 'Z') {
      path.close();
      at = start;
      continue;
    }
    final each = switch (kind) {
      'H' || 'V' => 1,
      'A' => 7,
      _ => 2,
    };
    if (numbers.isEmpty || numbers.length % each != 0) {
      throw FormatException('Wrong count of numbers', data, match.start);
    }
    for (var i = 0; i < numbers.length; i += each) {
      final base = from ?? at;
      switch (kind) {
        case 'H':
          at = Offset(base.dx + numbers[i], at.dy);
          path.lineTo(at.dx, at.dy);
        case 'V':
          at = Offset(at.dx, base.dy + numbers[i]);
          path.lineTo(at.dx, at.dy);
        case 'A':
          at = base + Offset(numbers[i + 5], numbers[i + 6]);
          path.arcToPoint(
            at,
            radius: Radius.elliptical(numbers[i], numbers[i + 1]),
            rotation: numbers[i + 2],
            largeArc: numbers[i + 3] != 0,
            clockwise: numbers[i + 4] != 0,
          );
        case 'M' when i == 0:
          at = start = base + Offset(numbers[0], numbers[1]);
          path.moveTo(at.dx, at.dy);
        default:
          at = base + Offset(numbers[i], numbers[i + 1]);
          path.lineTo(at.dx, at.dy);
      }
    }
  }
  if (read != data.length) throw FormatException('Unknown command', data, read);
  return path;
}

/// Draws a [LineIcon]. The words beside it carry the meaning.
class LineDrawing extends StatelessWidget {
  /// Creates a drawing of [size] by [size] points.
  const LineDrawing(
    this.icon, {
    required this.color,
    this.size = LineIcon.size,
    super.key,
  });

  /// What to draw.
  final LineIcon icon;

  /// The color of the line.
  final Color color;

  /// The width and height.
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _LinePainter(icon, color));
}

class _LinePainter extends CustomPainter {
  const _LinePainter(this.icon, this.color);

  final LineIcon icon;
  final Color color;

  static final _paths = <LineIcon, Path>{};

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(size.width / LineIcon.size)
      ..drawPath(
        _paths[icon] ??= linePath(icon.path),
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = LineIcon.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.icon != icon || old.color != color;
}
