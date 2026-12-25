import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

/// The words and links of the article on a web page, without menus and page
/// furniture.
({String text, List<String> links}) readArticle(String page) {
  final article = _articleOn(page);
  if (article == null) return (text: '', links: const <String>[]);
  return (text: nodeText(article), links: _linksOf(article));
}

/// The words of the article on a web page, without menus and page furniture.
String articleText(String page) {
  final article = _articleOn(page);
  return article == null ? '' : nodeText(article);
}

/// Every address that the article on a web page links to.
List<String> articleLinks(String page) {
  final article = _articleOn(page);
  return article == null ? const <String>[] : _linksOf(article);
}

List<String> _linksOf(Element article) => [
  for (final link in article.querySelectorAll('a[href]'))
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
String plainText(String fragment) => nodeText(html.parseFragment(fragment));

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

/// The words in a parsed HTML [root] node, one block to a line.
String nodeText(Node root) {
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
final _minus = RegExp('[\u2212\u2013]');
final _exponent = RegExp(r'^-?\d{1,2}$');
final _digits = RegExp(r'^\d+$');
final _footnote = RegExp(
  r'^[\[(]?\d{1,3}(?:\s*[,;\u2013-]\s*\d{1,3})*[\])]?$|'
  '^[*\u2020\u2021\u00a7\u00b6#]+\$',
);

String _resolveRaised(Match match) {
  final raw = match[1]!;
  final mark = raw.replaceAll(_minus, '-');
  final input = match.input;
  if (_exponent.hasMatch(mark)) {
    var end = match.start;
    while (end > 0 && _isWhitespace(input.codeUnitAt(end - 1))) {
      end--;
    }
    if (_isAfterTen(input, end)) return '^$mark';
    if (_isAfterLength(input, end)) return mark;
  }
  final isIsotope =
      _digits.hasMatch(mark) &&
      _isAfterSpace(input, match.start) &&
      _isBeforeElement(input, match.end);
  if (isIsotope) return mark;
  return _footnote.hasMatch(raw) ? '' : mark;
}

bool _isAfterTen(String input, int end) {
  if (end < 2 ||
      input.codeUnitAt(end - 2) != 0x31 ||
      input.codeUnitAt(end - 1) != 0x30) {
    return false;
  }
  if (end == 2) return true;
  final prev = input.codeUnitAt(end - 3);
  return !_isDigit(prev) && prev != 0x2E && prev != 0x2C;
}

bool _isAfterLength(String input, int end) {
  if (end < 1 || input.codeUnitAt(end - 1) != 0x6D) return false;
  final mIndex = end - 1;
  if (mIndex == 0 || _isLengthBoundary(input.codeUnitAt(mIndex - 1))) {
    return true;
  }
  final prefix = input.codeUnitAt(mIndex - 1);
  if (prefix != 0x63 && prefix != 0x6B && prefix != 0x6D) return false;
  return mIndex == 1 || _isLengthBoundary(input.codeUnitAt(mIndex - 2));
}

bool _isLengthBoundary(int codeUnit) =>
    _isWhitespace(codeUnit) ||
    codeUnit == 0x2F ||
    codeUnit == 0x28 ||
    _isDigit(codeUnit);

bool _isAfterSpace(String input, int start) {
  if (start == 0) return true;
  final prev = input.codeUnitAt(start - 1);
  return _isWhitespace(prev) ||
      prev == 0x28 ||
      prev == 0x5B ||
      prev == 0x2F ||
      prev == 0x2D;
}

bool _isBeforeElement(String input, int end) {
  if (end >= input.length) return false;
  final next = input.codeUnitAt(end);
  return next >= 0x41 && next <= 0x5A;
}

bool _isDigit(int codeUnit) => codeUnit >= 0x30 && codeUnit <= 0x39;

bool _isWhitespace(int codeUnit) =>
    codeUnit == 0x20 ||
    (codeUnit >= 0x09 && codeUnit <= 0x0D) ||
    codeUnit == 0xA0 ||
    codeUnit == 0x1680 ||
    (codeUnit >= 0x2000 && codeUnit <= 0x200A) ||
    codeUnit == 0x2028 ||
    codeUnit == 0x2029 ||
    codeUnit == 0x202F ||
    codeUnit == 0x205F ||
    codeUnit == 0x3000 ||
    codeUnit == 0xFEFF;
