import 'package:path/path.dart' as p;

import 'markdown_links.dart';
import 'markdown_page.dart';
import 'repository_files.dart';

const _pictures = {'.png', '.jpg', '.svg', '.gif'};

/// The pages of `wiki/`, ready for the wiki on GitHub.
final class WikiExport {
  /// Turns every link between the files of a repository into an address on
  /// GitHub.
  ///
  /// The wiki lives apart from the code there, so a path such as
  /// `../docs/README.md` would lead nowhere. [repository] is the owner and the
  /// name, and [branch] holds the files that the wiki links to.
  factory WikiExport.of(
    RepositoryFiles files, {
    required String repository,
    required String branch,
  }) {
    final pages = <String, String>{};
    final problems = <String>[];
    final sources = files.where(
      (path) => p.posix.dirname(path) == 'wiki' && path.endsWith('.md'),
    );
    for (final path in sources) {
      String address(MarkdownLink link) {
        final place = placeOf(link, path, files);
        if (place is BrokenPlace) {
          problems.add('$path:${link.line}: ${place.problem}');
        }
        return place is RepositoryPlace
            ? _address(place, repository: repository, branch: branch)
            : link.target;
      }

      pages[p.posix.basename(path)] = files.page(path).withTargets(address);
    }
    return WikiExport._(pages, problems);
  }

  const WikiExport._(this.pages, this.problems);

  /// The text of each page, by the name of its file.
  final Map<String, String> pages;

  /// Every link that leads nowhere. The wiki must not be published with one.
  final List<String> problems;

  static String _address(
    RepositoryPlace place, {
    required String repository,
    required String branch,
  }) {
    final RepositoryPlace(:path, :fragment, :isFolder) = place;
    final site = 'https://github.com/$repository';
    if (!isFolder && _pictures.contains(p.posix.extension(path))) {
      return 'https://raw.githubusercontent.com/$repository/$branch/$path';
    }
    final page = p.posix.dirname(path) == 'wiki' && path.endsWith('.md')
        ? '$site/wiki/${p.posix.basenameWithoutExtension(path)}'
        : '$site/${isFolder ? 'tree' : 'blob'}/$branch/$path';
    return fragment.isEmpty ? page : '$page#$fragment';
  }
}
