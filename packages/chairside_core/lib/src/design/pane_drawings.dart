import 'package:meta/meta.dart';

import '../enums/evidence_labels.dart';
import 'design_tokens.dart';

/// A point of a drawing, across and down from its top left corner.
typedef DrawingPoint = (double, double);

/// A line from one point to another.
typedef DrawingLine = (DrawingPoint, DrawingPoint);

/// Four corners, clockwise from the top left. The top leans to the right.
typedef Pane = List<DrawingPoint>;

Pane _pane({
  required double left,
  required double top,
  required double width,
  required double bottom,
  required double lean,
}) => [
  (left + lean, top),
  (left + lean + width, top),
  (left + width, bottom),
  (left, bottom),
];

/// One pane for each story of an edition, with a mark under the open one.
///
/// Every app draws these corners, so the rail looks the same everywhere.
@immutable
final class RailDrawing {
  /// Creates a rail for [total] stories.
  RailDrawing(this._tokens, {required int total})
    : width =
          total * (_tokens.width + _tokens.gap) -
          _tokens.gap +
          _tokens.height * _tokens.slant +
          _tokens.stroke * 2,
      height = _tokens.height + _markRoom,
      panes = [
        for (var index = 0; index < total; index++)
          _pane(
            left: _tokens.stroke + index * (_tokens.width + _tokens.gap),
            top: _tokens.stroke,
            width: _tokens.width,
            bottom: _tokens.height,
            lean: _tokens.height * _tokens.slant,
          ),
      ];

  /// The width of the line under the open story.
  static const double markStroke = 2.5;

  static const double _markRoom = 8;
  static const double _markDrop = 5;

  final PaneTokens _tokens;

  /// The width of the drawing.
  final double width;

  /// The height of the drawing, with the room under the panes for the mark.
  final double height;

  /// The panes in reading order.
  final List<Pane> panes;

  /// The line under the pane of story [current], counted from 1.
  DrawingLine mark(int current) {
    final (left, bottom) = panes[current - 1].last;
    final y = bottom + _markDrop;
    return ((left, y), (left + _tokens.width, y));
  }

  /// How far words beside the drawing move up from its middle, so that they
  /// stand level with the panes and not with the panes and the mark together.
  double get wordShift => (_markRoom - _tokens.stroke) / 2;
}

/// Four panes that rise like steps.
@immutable
final class StepsDrawing {
  /// Creates the steps.
  StepsDrawing(PaneTokens tokens)
    : width = _count * (_width + _gap) + _height * tokens.slant,
      height = _height + tokens.stroke,
      panes = [
        for (var step = 0; step < _count; step++)
          if (_height - (_count - 1 - step) * _rise case final height)
            _pane(
              left: tokens.stroke + step * (_width + _gap),
              top: _height - height + tokens.stroke / 2,
              width: _width,
              bottom: _height,
              lean: height * tokens.slant,
            ),
      ];

  static const int _count = EvidenceCertainty.maxSteps;
  static const double _width = 9;
  static const double _gap = 3;
  static const double _height = 17;
  static const double _rise = 3;

  /// The width of the drawing.
  final double width;

  /// The height of the drawing.
  final double height;

  /// The steps from the lowest to the highest.
  final List<Pane> panes;
}

/// One number of a comparison, drawn as the share of a leaning bar.
@immutable
final class BarDrawing {
  /// Creates a bar of [length] points that is filled up to [share].
  factory BarDrawing({required double length, required double share}) {
    final inside = length - _lean - 2 * _edge;
    final filled = inside * share;
    const bottom = height - _edge;
    Pane part(double width) => _pane(
      left: _edge,
      top: _edge,
      width: width,
      bottom: bottom,
      lean: _lean,
    );
    return BarDrawing._(
      outline: part(inside),
      fill: part(filled),
      lines: [
        for (var x = _between; x <= filled; x += _between)
          ((_edge + x, bottom), (_edge + x + _lean, _edge)),
      ],
    );
  }

  const BarDrawing._({
    required this.outline,
    required this.fill,
    required this.lines,
  });

  /// The height of every bar.
  static const double height = 13;

  /// The width of the outline.
  static const double outlineStroke = 1.5;

  /// The width of one slanted line.
  static const double lineStroke = 1.25;

  static const double _edge = 1;
  static const double _lean = 3;
  static const double _between = 3.5;

  /// The whole bar.
  final Pane outline;

  /// The share, for the number that is filled with light.
  final Pane fill;

  /// The share, for the number that is drawn with slanted lines.
  final List<DrawingLine> lines;
}
