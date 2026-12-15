import '../check.dart';
import '../repo.dart';
import 'markdown_links.dart';

/// Every page under `docs/` is linked from `docs/README.md`, so nothing is
/// written and then lost.
final class DocsIndexCheck implements Check {
  static const indexPath = 'docs/README.md';

  @override
  String get name => 'docs_index';

  @override
  String get description => 'Every docs page is linked from docs/README.md.';

  @override
  List<Finding> run(Repo repo) {
    final index = repo.files.contains(indexPath) ? repo.text(indexPath) : null;
    if (index == null) {
      return [Finding(name, indexPath, 'Documentation index is missing')];
    }
    final linked = {
      for (final link in MarkdownLinksCheck.linksIn(index))
        ?MarkdownLinksCheck.resolve(indexPath, link.target),
    };
    return [
      for (final file in repo.files)
        if (file.startsWith('docs/') &&
            file.toLowerCase().endsWith('.md') &&
            file != indexPath &&
            !linked.contains(file))
          Finding(name, file, 'Not linked from $indexPath'),
    ];
  }
}
