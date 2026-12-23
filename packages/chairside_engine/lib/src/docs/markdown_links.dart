import 'package:path/path.dart' as p;

import 'markdown_page.dart';
import 'repository_files.dart';

/// Where a link of a page leads.
sealed class LinkPlace {
  const LinkPlace();
}

/// Somewhere outside the repository, or to a heading of the same page.
final class ElsewherePlace extends LinkPlace {
  /// Creates the place.
  const ElsewherePlace();
}

/// To a file or a folder of the repository.
final class RepositoryPlace extends LinkPlace {
  /// Creates the place.
  const RepositoryPlace(this.path, this.fragment, {required this.isFolder});

  /// The path from the top folder.
  final String path;

  /// What stands after `#`, or an empty text.
  final String fragment;

  /// Whether [path] is a folder.
  final bool isFolder;
}

/// Nowhere.
final class BrokenPlace extends LinkPlace {
  /// Creates the place.
  const BrokenPlace(this.problem);

  /// What is wrong, as one sentence.
  final String problem;
}

final _scheme = RegExp('^[a-z][a-z0-9+.-]*:');
final _ownFile = RegExp(
  r'^https://github\.com/[^/]+/chairside/(?:blob|tree)/[^/]+/(.+)$',
);
final _lines = RegExp(r'^L(\d+)(?:-L(\d+))?$');

/// Finds out where [link] on the page at [from] leads.
LinkPlace placeOf(MarkdownLink link, String from, RepositoryFiles files) {
  final target = link.target;
  if (_ownFile.firstMatch(target) case final match?) {
    return BrokenPlace(
      'Link to ${match[1]} by its path, so that this check can follow it.',
    );
  }
  if (target.startsWith('http://')) {
    return BrokenPlace('$target is not encrypted. Use https.');
  }
  if (_scheme.hasMatch(target)) return const ElsewherePlace();
  if (target.startsWith('/')) {
    return BrokenPlace('Write $target as a path from this page.');
  }

  final hash = target.indexOf('#');
  final written = hash < 0 ? target : target.substring(0, hash);
  final fragment = hash < 0 ? '' : target.substring(hash + 1);
  final path = written.isEmpty
      ? from
      : p.posix.normalize(
          p.posix.join(p.posix.dirname(from), Uri.decodeComponent(written)),
        );
  if (path == '..' || path.startsWith('../')) {
    return BrokenPlace('$written is outside the repository.');
  }
  if (!files.hasFile(path)) {
    return files.hasFolder(path)
        ? RepositoryPlace(path, fragment, isFolder: true)
        : BrokenPlace('There is no $path.');
  }
  if (fragment.isNotEmpty) {
    final problem = _fragmentProblem(path, fragment, files);
    if (problem != null) return BrokenPlace(problem);
  }
  return written.isEmpty
      ? const ElsewherePlace()
      : RepositoryPlace(path, fragment, isFolder: false);
}

String? _fragmentProblem(String path, String fragment, RepositoryFiles files) {
  if (path.endsWith('.md')) {
    return files.page(path).anchors.contains(fragment)
        ? null
        : '$path has no heading #$fragment.';
  }
  final lines = _lines.firstMatch(fragment);
  if (lines == null) {
    return '$path has no #$fragment. Link to a line, such as #L5.';
  }
  final last = '\n'.allMatches(files.text(path)).length;
  for (final line in [lines[1], ?lines[2]]) {
    if (int.parse(line!) > last) return '$path has no line $line.';
  }
  return null;
}
