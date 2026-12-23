import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'reader_theme.dart';

/// The size of [text] in a column of at most [maxWidth] points.
Size measureText(
  String text,
  TextStyle style, {
  double maxWidth = double.infinity,
}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: maxWidth);
  final size = painter.size;
  painter.dispose();
  return size;
}

/// The width of the longest word in [text].
///
/// A line can also break after a hyphen, so the parts count as words. It never
/// breaks at a no-break space.
double widestWord(String text, TextStyle style) => [
  for (final word in text.split(_betweenWords)) measureText(word, style).width,
].fold(0, math.max);

final _betweenWords = RegExp(r'[^\S\u00A0]+|(?<=-)');

/// A headline or a label. Its words stay whole at every text size.
///
/// Paragraphs use a plain [Text], because they always grow in full.
class WholeWords extends StatelessWidget {
  /// Creates text in one of the type styles.
  const WholeWords(
    this.text, {
    required this.style,
    this.color,
    this.textAlign,
    this.onOneLine = false,
    super.key,
  });

  /// The words.
  final String text;

  /// The type style at a text scale of 1.
  final TextStyle style;

  /// The color, or null for the primary text color.
  final Color? color;

  /// How lines align.
  final TextAlign? textAlign;

  /// Whether to shrink a little further to stay on one line.
  final bool onOneLine;

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => Text(
        text,
        textAlign: textAlign,
        style: theme.wholeWords(
          text,
          style,
          room: constraints.maxWidth,
          color: color,
          onOneLine: onOneLine,
        ),
      ),
    );
  }
}
