import 'package:path/path.dart' as p;

import 'check.dart';
import 'checks/markdown_links.dart';
import 'repo.dart';

/// The GitHub wiki is written in the repository's `wiki/` folder, where its
/// pages link each other and the rest of the repository with ordinary
/// relative links that the link check can test. [exportWiki] turns those
/// links into the absolute URLs a GitHub wiki needs.
abstract final class Wiki {
  static const folder = 'wiki';
  static const home = 'wiki/Home.md';
  static const sidebar = 'wiki/_Sidebar.md';
  static const footer = 'wiki/_Footer.md';

  /// Page file names: letters, digits and hyphens (the wiki shows hyphens as
  /// spaces in titles), or one of the two special pages.
  static final pageName = RegExp(
    r'^(?:[A-Za-z0-9][A-Za-z0-9-]*|_Sidebar|_Footer)\.md$',
  );

  /// The wiki pages in [repo], as repository paths.
  static List<String> pages(Repo repo) => [
    for (final file in repo.files)
      if (file.startsWith('$folder/')) file,
  ];
}

/// The wiki folder holds only well-named Markdown pages, has a home page,
/// sidebar and footer, and every page is reachable from the sidebar.
final class WikiCheck implements Check {
  @override
  String get name => 'wiki';

  @override
  String get description =>
      'wiki/ holds well-named pages, all linked from its sidebar.';

  @override
  List<Finding> run(Repo repo) {
    final pages = Wiki.pages(repo);
    if (pages.isEmpty) {
      return const [];
    }
    final findings = <Finding>[
      for (final required in [Wiki.home, Wiki.sidebar, Wiki.footer])
        if (!pages.contains(required))
          Finding(name, required, 'Required wiki page is missing'),
      for (final page in pages)
        if (p.posix.dirname(page) != Wiki.folder)
          Finding(name, page, 'Wiki pages cannot be in subfolders')
        else if (!Wiki.pageName.hasMatch(p.posix.basename(page)))
          Finding(
            name,
            page,
            'Wiki page names are Markdown files named with letters, digits '
            'and hyphens',
          ),
    ];
    final sidebar = pages.contains(Wiki.sidebar)
        ? repo.text(Wiki.sidebar)
        : null;
    if (sidebar != null) {
      final linked = {
        for (final link in MarkdownLinksCheck.linksIn(sidebar))
          ?MarkdownLinksCheck.resolve(Wiki.sidebar, link.target),
      };
      for (final page in pages) {
        if (page != Wiki.sidebar &&
            page != Wiki.footer &&
            p.posix.dirname(page) == Wiki.folder &&
            !linked.contains(page)) {
          findings.add(Finding(name, page, 'Not linked from ${Wiki.sidebar}'));
        }
      }
    }
    return findings;
  }
}

/// Every wiki page in [repo], with its links made absolute for the GitHub
/// wiki of [repositoryUrl], keyed by file name.
Map<String, String> exportWiki(
  Repo repo, {
  required String repositoryUrl,
  String branch = 'main',
}) => {
  for (final page in Wiki.pages(repo))
    p.posix.basename(page): exportWikiPage(
      page,
      repo.text(page) ?? '',
      repositoryUrl: repositoryUrl,
      branch: branch,
      isDirectory: (path) => repo.directories.contains(path),
    ),
};

final _inlineLink = RegExp(
  r'(!?)(\[[^\]]*\]\(\s*<?)([^)\s>]+)(>?(?:\s+"[^"]*")?\s*\))',
);
final _referenceLink = RegExp(
  r'^(\s{0,3}\[[^\]]+\]:\s*<?)(\S+?)(>?(?:\s+.*)?)$',
);
final _inlineCode = RegExp(r'`+[^`]*`+');

/// [text] of the wiki page [fromFile] with its relative links rewritten:
/// links to other wiki pages point at the wiki, images at their raw files,
/// and other repository paths at their pages on GitHub. Links in code blocks
/// and inline code are left alone.
String exportWikiPage(
  String fromFile,
  String text, {
  required String repositoryUrl,
  String branch = 'main',
  bool Function(String path)? isDirectory,
}) {
  final base = repositoryUrl.endsWith('/')
      ? repositoryUrl.substring(0, repositoryUrl.length - 1)
      : repositoryUrl;
  String convert(String target, {required bool image}) {
    final path = MarkdownLinksCheck.resolve(fromFile, target);
    if (path == null) {
      return target;
    }
    final cut = target.indexOf(RegExp('[#?]'));
    final suffix = cut == -1 ? '' : target.substring(cut);
    final encoded = path.split('/').map(Uri.encodeComponent).join('/');
    if (p.posix.dirname(path) == Wiki.folder && path.endsWith('.md')) {
      final page = p.posix.basenameWithoutExtension(path);
      return page == 'Home'
          ? '$base/wiki$suffix'
          : '$base/wiki/${Uri.encodeComponent(page)}$suffix';
    }
    if (image) {
      return '$base/raw/$branch/$encoded$suffix';
    }
    final kind = (isDirectory?.call(path) ?? false) ? 'tree' : 'blob';
    return '$base/$kind/$branch/$encoded$suffix';
  }

  String rewriteProse(String prose) {
    final reference = _referenceLink.firstMatch(prose);
    if (reference != null) {
      return '${reference[1]}${convert(reference[2]!, image: false)}'
          '${reference[3]}';
    }
    return prose.replaceAllMapped(
      _inlineLink,
      (m) => '${m[1]}${m[2]}${convert(m[3]!, image: m[1] == '!')}${m[4]}',
    );
  }

  // Inline code is swapped for placeholders while links are rewritten, so a
  // link inside code is left alone but a link whose text is code still works.
  String rewriteLine(String line) {
    final spans = <String>[];
    final masked = line.replaceAllMapped(_inlineCode, (m) {
      spans.add(m[0]!);
      return '\uE000${spans.length - 1}\uE001';
    });
    return rewriteProse(masked).replaceAllMapped(
      RegExp('\uE000(\\d+)\uE001'),
      (m) => spans[int.parse(m[1]!)],
    );
  }

  String? fence;
  final lines = text.split('\n');
  for (final (index, line) in lines.indexed) {
    final trimmed = line.trimLeft();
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
    if (fence == null) {
      lines[index] = rewriteLine(line);
    }
  }
  return lines.join('\n');
}
