import 'package:path/path.dart' as p;

import '../check.dart';
import '../repo.dart';

/// Relative links in Markdown files point at files that exist.
final class MarkdownLinksCheck implements Check {
  static final _link = RegExp(
    r'!?\[[^\]]*\]\(\s*<?([^)\s>]+)>?(?:\s+"[^"]*")?\s*\)',
  );
  static final _reference = RegExp(
    r'^\s{0,3}\[[^\]]+\]:\s*<?(\S+?)>?(?:\s+.*)?$',
  );
  static final _inlineCode = RegExp(r'`+[^`]*`+');
  static final _external = RegExp(r'^(?:[a-zA-Z][a-zA-Z0-9+.-]*:|//|#)');

  @override
  String get name => 'markdown_links';

  @override
  String get description => 'Relative Markdown links resolve to real files.';

  @override
  List<Finding> run(Repo repo) {
    final findings = <Finding>[];
    for (final file in repo.files.where(
      (f) => f.toLowerCase().endsWith('.md'),
    )) {
      final text = repo.text(file);
      if (text == null) {
        continue;
      }
      for (final link in linksIn(text)) {
        final target = resolve(file, link.target);
        if (target == null) {
          continue;
        }
        if (target.startsWith('../') || target == '..') {
          findings.add(
            Finding(
              name,
              file,
              'Link leaves the repository: ${link.target}',
              line: link.line,
            ),
          );
        } else if (!repo.exists(target)) {
          findings.add(
            Finding(name, file, 'Broken link: ${link.target}', line: link.line),
          );
        }
      }
    }
    return findings;
  }

  /// Links outside fenced code blocks and inline code, with line numbers.
  static List<({String target, int line})> linksIn(String text) {
    final result = <({String target, int line})>[];
    String? fence;
    final lines = text.split('\n');
    for (final (index, raw) in lines.indexed) {
      final trimmed = raw.trimLeft();
      final marker = trimmed.startsWith('```')
          ? '```'
          : trimmed.startsWith('~~~')
          ? '~~~'
          : null;
      if (marker != null) {
        if (fence == null) {
          fence = marker;
        } else if (marker == fence) {
          fence = null;
        }
        continue;
      }
      if (fence != null) {
        continue;
      }
      final line = raw.replaceAll(_inlineCode, '');
      for (final match in _link.allMatches(line)) {
        result.add((target: match.group(1)!, line: index + 1));
      }
      final reference = _reference.firstMatch(line);
      if (reference != null) {
        result.add((target: reference.group(1)!, line: index + 1));
      }
    }
    return result;
  }

  /// The repository-relative path a link points at, or null for external
  /// links and same-page anchors.
  static String? resolve(String fromFile, String target) {
    if (_external.hasMatch(target)) {
      return null;
    }
    var path = target.split('#').first.split('?').first;
    if (path.isEmpty) {
      return null;
    }
    path = Uri.decodeComponent(path);
    final joined = path.startsWith('/')
        ? path.substring(1)
        : p.posix.join(p.posix.dirname(fromFile), path);
    final normalized = p.posix.normalize(joined);
    return normalized == '.' ? '' : normalized;
  }
}
