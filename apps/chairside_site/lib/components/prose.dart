import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

final _markup = RegExp(r'\*\*([^*]+)\*\*|\[([^\]]+)\]\(([^()\s]+)\)');

/// Turns [text] into words, with `[links](address)` and `**strong**` words.
///
/// It is only for text written in this package. Text from a source goes
/// through [Component.text], which never reads markup.
List<Component> inline(String text) {
  final parts = <Component>[];
  var end = 0;
  void addPlain(int start, int stop) {
    if (stop > start) parts.add(.text(text.substring(start, stop)));
  }

  for (final match in _markup.allMatches(text)) {
    addPlain(end, match.start);
    parts.add(
      match[1] != null
          ? strong([.text(match[1]!)])
          : a(href: match[3]!, [.text(match[2]!)]),
    );
    end = match.end;
  }
  addPlain(end, text.length);
  return parts;
}

/// One paragraph.
Component paragraph(String text, {String? classes}) =>
    p(classes: classes, inline(text));

/// A plain list with one item for each text.
Component bullets(List<String> items) =>
    ul([for (final item in items) li(inline(item))]);

/// One titled part of a page, with an address of its own.
@immutable
final class PageSection {
  /// Creates a part.
  const PageSection(this.id, this.title, this.children);

  /// The fragment that links to it.
  final String id;

  /// Its heading.
  final String title;

  /// What stands below the heading.
  final List<Component> children;

  /// Builds the part.
  Component build() => section(
    id: id,
    attributes: {'aria-labelledby': '$id-title'},
    [
      h2(id: '$id-title', [.text(title)]),
      ...children,
    ],
  );
}
