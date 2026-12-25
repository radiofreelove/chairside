/// A block of code between two fences.
typedef CodeBlock = ({String label, String code, int line});

/// A link or a picture in a Markdown page.
final class MarkdownLink {
  const MarkdownLink._(
    this.target,
    this._start,
    this._end, {
    required this.line,
    required this.isImage,
  });

  /// Where it leads, as it is written.
  final String target;

  /// The line on which it stands, counted from 1.
  final int line;

  /// Whether it shows a picture.
  final bool isImage;

  final int _start;
  final int _end;
}

/// A Markdown page, taken apart just far enough to check it and to change its
/// links.
///
/// Code and comments never count as links, headings, or prose.
final class MarkdownPage {
  /// Reads the page in [text].
  MarkdownPage(this.text) {
    _hideCode();
  }

  static final _fence = RegExp('^( *)(`{3,}|~{3,})(.*)\$');
  static final _inlineCode = RegExp('(?<!`)(`+)(?!`)(.+?)(?<!`)\\1(?!`)');
  static final _comment = RegExp('<!--.*?-->', dotAll: true);
  static final _heading = RegExp(r'^ {0,3}#{1,6} +(.+?) *#*$', multiLine: true);
  static final _link = RegExp(
    r'(!?)\[(?:[^\[\]]|\[[^\]]*\])*\]\((<[^>\n]*>|[^()\s]*)(?: +"[^"]*")?\)',
  );
  static final _address = RegExp(
    r'<(?:https?|mailto):[^>]*>|https?://[^\s)>]+',
  );
  static final _nonNewline = RegExp('[^\n]');
  static final _anchorStrip = RegExp(r'[^\p{L}\p{N}\s_-]', unicode: true);
  static final _whitespace = RegExp(r'\s');

  /// The page as it is written.
  final String text;

  /// The blocks of code, in order.
  final List<CodeBlock> codeBlocks = [];

  /// [text] with spaces in place of code and comments, so that every place
  /// keeps its number.
  late final String _open;

  void _hideCode() {
    final lines = text.split('\n');
    final kept = <String>[];
    String? fence;
    var label = '';
    var start = 0;
    var code = <String>[];
    for (final (index, line) in lines.indexed) {
      final match = _fence.firstMatch(line);
      final mark = match?.group(2);
      if (fence == null) {
        if (mark == null || mark.startsWith('`') && match![3]!.contains('`')) {
          kept.add(line);
          continue;
        }
        fence = mark;
        label = match![3]!.trim();
        start = index + 1;
        code = [];
      } else if (mark != null &&
          mark.startsWith(fence) &&
          match![3]!.trim().isEmpty) {
        codeBlocks.add((label: label, code: code.join('\n'), line: start));
        fence = null;
      } else {
        code.add(line);
      }
      kept.add(_blank(line));
    }
    _open = kept
        .join('\n')
        .replaceAllMapped(_inlineCode, (match) => _blank(match[0]!))
        .replaceAllMapped(_comment, (match) => _blank(match[0]!));
  }

  /// Spaces in place of everything but the ends of lines.
  static String _blank(String text) => text.replaceAll(_nonNewline, ' ');

  late final List<int> _newlines = [
    for (var i = text.indexOf('\n'); i >= 0; i = text.indexOf('\n', i + 1)) i,
  ];

  int _lineAt(int place) {
    var low = 0;
    var high = _newlines.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (_newlines[mid] < place) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low + 1;
  }

  /// The links and pictures, in order.
  late final List<MarkdownLink> links = [
    for (final match in _link.allMatches(_open))
      if (match[2]!.isNotEmpty) _linkFrom(match),
  ];

  MarkdownLink _linkFrom(RegExpMatch match) {
    // The text of a link can hold brackets, so its address starts at the last
    // place that reads "](".
    final whole = match[0]!;
    final start = match.start + whole.lastIndexOf('](') + 2;
    final written = match[2]!;
    final isWrapped = written.startsWith('<');
    return MarkdownLink._(
      isWrapped ? written.substring(1, written.length - 1) : written,
      start,
      start + written.length,
      line: _lineAt(match.start),
      isImage: match[1] == '!',
    );
  }

  /// The names that a link to a heading of this page can use.
  ///
  /// They follow GitHub: small letters, hyphens for spaces, no other marks,
  /// and a number for a heading that repeats.
  late final Set<String> anchors = () {
    final names = <String>{};
    final seen = <String, int>{};
    for (final match in _heading.allMatches(_open)) {
      final line = text.substring(match.start, match.end);
      final name = _heading
          .firstMatch(line)![1]!
          .replaceAllMapped(_link, (link) {
            final whole = link[0]!;
            return whole.substring(
              link[1]!.length + 1,
              whole.lastIndexOf(']('),
            );
          })
          .toLowerCase()
          .replaceAll(_anchorStrip, '')
          .replaceAll(_whitespace, '-');
      final count = seen[name] ?? 0;
      seen[name] = count + 1;
      names.add(count == 0 ? name : '$name-$count');
    }
    return names;
  }();

  /// The words of the page. Code, comments, and addresses are spaces, so every
  /// line keeps its number.
  late final String prose = () {
    final String masked;
    if (links.isEmpty) {
      masked = _open;
    } else {
      final words = StringBuffer();
      var place = 0;
      for (final link in links) {
        words
          ..write(_open.substring(place, link._start))
          ..write(' ' * (link._end - link._start));
        place = link._end;
      }
      words.write(_open.substring(place));
      masked = words.toString();
    }
    return masked.replaceAllMapped(_address, (match) => _blank(match[0]!));
  }();

  /// The page with a new address on each link.
  String withTargets(String Function(MarkdownLink link) targetOf) {
    final page = StringBuffer();
    var place = 0;
    for (final link in links) {
      page
        ..write(text.substring(place, link._start))
        ..write(targetOf(link));
      place = link._end;
    }
    page.write(text.substring(place));
    return page.toString();
  }
}
