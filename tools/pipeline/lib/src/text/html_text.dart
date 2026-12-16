/// Plain text from HTML.
library;

import 'package:chairside_rules/chairside_rules.dart'
    show capText, maxPublicTextCharacters;
import 'package:html/dom.dart';
import 'package:html/parser.dart' as html_parser;

export 'package:chairside_rules/chairside_rules.dart'
    show capText, maxPublicTextCharacters;

const _dropped = {
  'script',
  'style',
  'noscript',
  'template',
  'svg',
  'iframe',
  'form',
  'button',
  'nav',
  'header',
  'footer',
  'aside',
  'select',
  'input',
};

const _blocks = {
  'p',
  'div',
  'section',
  'article',
  'main',
  'li',
  'ul',
  'ol',
  'table',
  'tr',
  'td',
  'th',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'br',
  'dd',
  'dt',
  'dl',
  'blockquote',
  'figcaption',
  'caption',
  'pre',
};

/// Text from an HTML fragment, such as an RSS description.
String fragmentText(String html) {
  final fragment = html_parser.parseFragment(html);
  final out = StringBuffer();
  for (final node in fragment.nodes) {
    _write(node, out);
  }
  return tidyText(out.toString());
}

/// The main text of a page: its `main` element, else its `article`, else
/// the body, without navigation, headers, footers, forms or scripts.
String pageText(String html) {
  final document = html_parser.parse(html);
  final root =
      document.querySelector('main') ??
      document.querySelector('[role=main]') ??
      document.querySelector('article') ??
      document.body;
  if (root == null) return '';
  final out = StringBuffer();
  _write(root, out);
  return tidyText(out.toString());
}

void _write(Node node, StringBuffer out) {
  if (node is Text) {
    out.write(node.data);
    return;
  }
  if (node is! Element) return;
  final tag = node.localName ?? '';
  if (_dropped.contains(tag)) return;
  if (node.attributes['hidden'] != null ||
      node.attributes['aria-hidden'] == 'true') {
    return;
  }
  final block = _blocks.contains(tag);
  if (block) out.write('\n');
  for (final child in node.nodes) {
    _write(child, out);
  }
  if (block) out.write('\n');
  if (tag == 'td' || tag == 'th') out.write(' ');
}

/// Collapses spaces within lines, drops empty lines beyond one, and cuts
/// the text to [maxPublicTextCharacters].
String tidyText(String text) {
  final lines = text
      .replaceAll(String.fromCharCode(0xa0), ' ')
      .replaceAll('\r', '')
      .split('\n')
      .map((line) => line.replaceAll(RegExp(r'[ \t\f\v]+'), ' ').trim());
  final kept = <String>[];
  var blank = false;
  for (final line in lines) {
    if (line.isEmpty) {
      if (!blank && kept.isNotEmpty) kept.add('');
      blank = true;
    } else {
      kept.add(line);
      blank = false;
    }
  }
  while (kept.isNotEmpty && kept.last.isEmpty) {
    kept.removeLast();
  }
  return capText(kept.join('\n'));
}
