import '../design/design_tokens.dart';
import 'number_text.dart';

/// Draws the app icon as an SVG in [look].
///
/// It is flat color only, with no style element, so the site's content policy
/// has nothing to allow.
String emitIconSvg(IconTokens icon, IconLook look) {
  final colors = icon.looks[look]!;
  final size = numberText(icon.size);
  final fold = numberText(icon.fold);
  final paths = [
    (colors.left, 'M0 0H${fold}V${size}H0Z'),
    (colors.right, 'M$fold 0H${size}V${size}H${fold}Z'),
    for (final (index, pane) in icon.panes.indexed)
      (
        index < icon.panes.length ~/ 2 ? colors.leftLight : colors.rightLight,
        '${[for (final (corner, point) in pane.indexed) '${corner == 0 ? 'M' : 'L'}${numberText(point.x)} '
              '${numberText(point.y)}'].join()}Z',
      ),
  ];
  return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 $size $size">\n'
      '  <!-- $generatedNotice -->\n'
      '${[for (final (color, path) in paths) '  <path fill="${color.hex}" d="$path"/>\n'].join()}'
      '</svg>\n';
}
