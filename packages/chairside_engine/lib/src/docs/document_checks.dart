import 'package:chairside_core/chairside_core.dart';
import 'package:path/path.dart' as p;

import '../rules/typed_sentence.dart';
import 'markdown_links.dart';
import 'repository_files.dart';

const _index = 'docs/README.md';
const _wiki = 'wiki/';
const _sidebar = 'wiki/_Sidebar.md';

/// The page whose examples run against the real rules.
const rulesPage = 'wiki/Rules-explained.md';

/// Every page in `docs/` that the index leaves out.
List<String> docsIndexCoverage(RepositoryFiles files) {
  if (!files.hasFile(_index)) return ['$_index is missing.'];
  final linked = _linkedFrom(_index, files);
  return [
    for (final path in files.where(
      (path) => path.startsWith('docs/') && path.endsWith('.md'),
    ))
      if (path != _index &&
          path != 'docs/decisions/0000-template.md' &&
          !linked.contains(path))
        '$_index does not link to $path.',
  ];
}

Set<String> _linkedFrom(String page, RepositoryFiles files) => {
  for (final link in files.page(page).links)
    if (placeOf(link, page, files) case RepositoryPlace(:final path)) path,
};

/// Everything that would keep the wiki from working as a flat set of pages
/// with a full sidebar.
List<String> wikiStructureAndSidebar(RepositoryFiles files) {
  final pages = [...files.where((path) => path.startsWith(_wiki))];
  final name = RegExp(r'^[A-Z][A-Za-z0-9]*(?:-[A-Za-z0-9]+)*\.md$');
  final linked = files.hasFile(_sidebar)
      ? _linkedFrom(_sidebar, files)
      : const <String>{};
  const required = ['wiki/Home.md', _sidebar, 'wiki/_Footer.md'];
  return [
    for (final path in required)
      if (!files.hasFile(path)) '$path is missing.',
    for (final path in pages)
      if (p.posix.dirname(path) != 'wiki')
        '$path: The wiki has no folders.'
      else if (!path.endsWith('.md'))
        '$path: The wiki holds pages only. Put pictures in docs/assets/.'
      else if (!required.contains(path) &&
          !name.hasMatch(p.posix.basename(path)))
        '$path: Name a page with letters, digits, and hyphens, and start with '
            'a capital letter.',
    for (final path in pages)
      if (p.posix.dirname(path) == 'wiki' &&
          path.endsWith('.md') &&
          !p.posix.basename(path).startsWith('_') &&
          !linked.contains(path))
        '$_sidebar does not link to $path.',
  ];
}

/// Every link that leads nowhere, in every Markdown file.
List<String> markdownLinkAndAnchorIntegrity(RepositoryFiles files) {
  final html = RegExp(r'<(?:a|img)\s[^>]*(?:href|src)=', caseSensitive: false);
  final reference = RegExp(r'^ {0,3}\[[^\]]+\]:\s');
  return [
    for (final path in files.where((path) => path.endsWith('.md'))) ...[
      for (final link in files.page(path).links)
        if (placeOf(link, path, files) case BrokenPlace(:final problem))
          '$path:${link.line}: $problem',
      for (final (index, line) in files.page(path).prose.split('\n').indexed)
        if (html.hasMatch(line))
          '$path:${index + 1}: Write links and pictures in Markdown, so that '
              'this check can follow them.'
        else if (reference.hasMatch(line))
          '$path:${index + 1}: Write the address where the link is, so that '
              'this check can follow it.',
    ],
  ];
}

/// Every example on the page about the rules that the rules judge otherwise.
///
/// A block labeled `source` holds the public text. Each block after it holds
/// one sentence, labeled `allowed`, or `refused` with the name of a rule.
List<String> wikiExamplesLiveTest(RepositoryFiles files) {
  if (!files.hasFile(rulesPage)) return ['$rulesPage is missing.'];
  final problems = <String>[];
  String? source;
  var allowed = 0;
  var refused = 0;
  for (final (:label, :code, :line) in files.page(rulesPage).codeBlocks) {
    final words = label.split(' ');
    final sentence = code.trim();
    void report(String problem) => problems.add('$rulesPage:$line: $problem');
    switch (words) {
      case ['source']:
        source = sentence;
      case ['allowed' || 'refused', ...] when source == null:
        report('No source stands above this sentence.');
      case ['allowed']:
        allowed++;
        final broken = {
          for (final finding in checkTypedSentence(sentence, source!))
            finding.rule.name,
        };
        if (broken.isNotEmpty) {
          report('The rules refuse this sentence: ${broken.join(', ')}.');
        }
      case ['refused', final name]:
        refused++;
        final rule = RuleId.values.asNameMap()[name];
        if (rule == null) {
          report('There is no rule $name.');
        } else if (!checkTypedSentence(
          sentence,
          source!,
        ).any((finding) => finding.rule == rule)) {
          report('The rule $name does not refuse this sentence.');
        }
    }
  }
  return [
    ...problems,
    if (allowed == 0 && problems.isEmpty)
      '$rulesPage shows no sentence that the rules allow.',
    if (refused == 0 && problems.isEmpty)
      '$rulesPage shows no sentence that the rules refuse.',
  ];
}

final _leftover = RegExp(r'\b(?:TODO|TBD|FIXME)\b');
// An address holds two slashes too, but never after a space.
final _comment = RegExp(r'(?:^|\s)//.*$');
final _inlineCode = RegExp('`[^`]*`');

/// Every place where a page or a comment breaks house style.
List<String> houseStyleDocs(RepositoryFiles files) => [
  for (final path in files.paths)
    if (_proseLines(path, files) case final lines?)
      for (final (index, line) in lines.indexed)
        if (line.isNotEmpty)
          for (final problem in [
            ...houseStyleProblems(line),
            ?_leftover.firstMatch(line)?[0],
          ])
            '$path:${index + 1}: $problem',
];

/// The lines that people read in the file at [path], or null when it is a file
/// of another kind.
///
/// Of a program, that is its comments.
List<String>? _proseLines(String path, RepositoryFiles files) {
  switch (p.posix.extension(path)) {
    case '.md':
      return files.page(path).prose.split('\n');
    case '.dart' || '.swift':
      return [
        for (final line in files.text(path).split('\n'))
          if (!line.contains('//'))
            ''
          else
            switch (_comment.firstMatch(line)?[0]) {
              final text? => text.replaceAll(_inlineCode, ''),
              null => '',
            },
      ];
    default:
      return null;
  }
}
