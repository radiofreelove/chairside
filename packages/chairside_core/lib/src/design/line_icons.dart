/// The line drawings that stand beside the words on controls.
///
/// Each one is an SVG path in a square of [size] by [size] points, drawn with
/// round ends and a line [stroke] points wide. A drawing never replaces the
/// words. The website and the Flutter twin draw from here, and the iOS app
/// uses the system's own symbols.
enum LineIcon {
  /// An arrow back.
  previous('M19 12H5M11 6l-6 6 6 6'),

  /// An arrow on.
  next('M5 12h14M13 6l6 6-6 6'),

  /// An arrow up to the first story.
  top('M12 19V5M6 11l6-6 6 6'),

  /// Lines that get shorter.
  filter('M4 7h16M7 12h10M10 17h4'),

  /// A large and a small letter.
  comfort('M3 18l5-12 5 12M4.7 14h6.6M14.5 18l3.2-7.6L21 18M15.6 15.6h4.3'),

  /// A sheet with lines on it.
  visitPrep(
    'M7 3.5h10a2 2 0 0 1 2 2v13a2 2 0 0 1-2 2H7a2 2 0 0 1-2-2v-13a2 2 0 0 1 '
    '2-2zM8.5 8h7M8.5 12h7M8.5 16h4',
  ),

  /// A small letter i in a circle.
  about('M12 3.5a8.5 8.5 0 1 0 0 17a8.5 8.5 0 1 0 0-17M12 11v5M12 8v.01'),

  /// A small arrow that points down to folded text.
  unfold('M6 9.5l6 6 6-6'),

  /// A check mark.
  chosen('M5 12.5l4.5 4.5L19 7.5');

  const LineIcon(this.path);

  /// The width and height of the square.
  static const double size = 24;

  /// The width of the line.
  static const double stroke = 1.9;

  /// The drawing.
  final String path;
}
