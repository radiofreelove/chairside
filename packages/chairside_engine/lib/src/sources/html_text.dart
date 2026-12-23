import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

/// The words of the article on a web page, without menus and page furniture.
String articleText(String page) {
  final article = _articleOn(page);
  return article == null ? '' : _textOf(article);
}

/// Every address that the article on a web page links to.
List<String> articleLinks(String page) => [
  for (final link
      in _articleOn(page)?.querySelectorAll('a[href]') ?? const <Element>[])
    link.attributes['href']!,
];

Element? _articleOn(String page) {
  final document = html.parse(page);
  return document.querySelector('#main-content') ??
      document.querySelector('main, [role="main"]') ??
      document.body;
}

/// The words in a piece of HTML, one block to a line.
///
/// Raised figures keep their meaning. A power of ten is written `10^6`, an
/// area stays `m2`, and a footnote mark is dropped, so that no mark ever turns
/// into a digit of the number before it.
String plainText(String fragment) => _textOf(html.parseFragment(fragment));

/// [text] cut to at most [maxCharacters], after a whole sentence if possible.
String shorten(String text, int maxCharacters) {
  if (text.length <= maxCharacters) return text;
  final window = text.substring(0, maxCharacters + 1);
  final end =
      _sentenceEnd.allMatches(window).lastOrNull?.start ??
      _anySpace.allMatches(window).lastOrNull?.start ??
      0;
  return text.substring(0, end);
}

final _sentenceEnd = RegExp(r'(?<=[.?!])(?=\s)|(?=\n)');
final _anySpace = RegExp(r'\s');

const _skipped = {
  'aside',
  'audio',
  'button',
  'figcaption',
  'footer',
  'form',
  'header',
  'iframe',
  'nav',
  'noscript',
  'object',
  'script',
  'select',
  'style',
  'svg',
  'template',
  'textarea',
  'video',
};

const _blocks = {
  'address',
  'article',
  'blockquote',
  'br',
  'caption',
  'dd',
  'details',
  'div',
  'dl',
  'dt',
  'figure',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'hr',
  'li',
  'main',
  'ol',
  'p',
  'pre',
  'section',
  'summary',
  'table',
  'tbody',
  'tfoot',
  'thead',
  'tr',
  'ul',
};

const _cells = {'td', 'th'};

/// Marks around a raised figure while the text on both sides is not yet known.
const _raisedStart = '\ue000';
const _raisedEnd = '\ue001';

String _textOf(Node root) {
  final buffer = StringBuffer();
  void visit(Node node) {
    if (node is Text) {
      // A line break in the file is only a space on the page.
      buffer.write(node.text.replaceAll('\n', ' '));
      return;
    }
    if (node is Element) {
      final name = node.localName;
      final isHidden =
          node.attributes.containsKey('hidden') ||
          node.attributes['aria-hidden'] == 'true';
      if (isHidden || _skipped.contains(name)) return;
      if (name == 'sup') {
        buffer.write('$_raisedStart${node.text.trim()}$_raisedEnd');
        return;
      }
      if (_blocks.contains(name)) buffer.write('\n');
      if (_cells.contains(name)) buffer.write(' ');
      node.nodes.forEach(visit);
      if (_blocks.contains(name)) buffer.write('\n');
      if (_cells.contains(name)) buffer.write(' ');
      return;
    }
    node.nodes.forEach(visit);
  }

  visit(root);
  final text = buffer
      .toString()
      .replaceAll(_noWidth, '')
      .replaceAllMapped(_digitGroups, (m) => m[0]!.replaceAll(_anySpace, ''))
      .replaceAllMapped(_raised, _resolveRaised);
  return [
    for (final line in text.split('\n'))
      if (line.replaceAll(_spaces, ' ').trim() case final tidy
          when tidy.isNotEmpty)
        tidy,
  ].join('\n');
}

final _spaces = RegExp(r'\s+');

/// Soft hyphens, joiners, and other characters that nobody can see.
final _noWidth = RegExp('[\u00ad\u200b-\u200d\u2060\ufeff]');

/// A number whose thousands are set apart with thin or fixed spaces.
final _digitGroups = RegExp(
  '(?<![\\d.])\\d{1,3}(?:[\u2009\u202f\u00a0]\\d{3})+(?!\\d)',
);

final _raised = RegExp('$_raisedStart([^$_raisedEnd]*)$_raisedEnd');
final _exponent = RegExp(r'^-?\d{1,2}$');
final _afterTen = RegExp(r'(?<![\d.,])10\s*$');
final _afterLength = RegExp(r'(?:^|[\s/(\d])[ckm]?m\s*$');
final _afterSpace = RegExp(r'(?:^|[\s(\[/-])$');
final _beforeElement = RegExp('^[A-Z]');
final _digits = RegExp(r'^\d+$');
final _footnote = RegExp(
  r'^[\[(]?\d{1,3}(?:\s*[,;\u2013-]\s*\d{1,3})*[\])]?$|'
  '^[*\u2020\u2021\u00a7\u00b6#]+\$',
);

String _resolveRaised(Match match) {
  final mark = match[1]!.replaceAll(RegExp('[\u2212\u2013]'), '-');
  final before = match.input.substring(0, match.start);
  final after = match.input.substring(match.end);
  if (_exponent.hasMatch(mark)) {
    if (_afterTen.hasMatch(before)) return '^$mark';
    if (_afterLength.hasMatch(before)) return mark;
  }
  final isIsotope =
      _digits.hasMatch(mark) &&
      _afterSpace.hasMatch(before) &&
      _beforeElement.hasMatch(after);
  if (isIsotope) return mark;
  return _footnote.hasMatch(match[1]!) ? '' : mark;
}
