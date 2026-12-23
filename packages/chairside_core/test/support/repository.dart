import 'dart:io';

/// The path of the repository root, found from wherever the tests started.
///
/// `dart test` runs from the root or from a package folder, so the search
/// walks up until it meets the workspace's own configuration.
String repositoryRoot() {
  var folder = Directory.current.absolute;
  while (!File('${folder.path}/config/design_tokens.json').existsSync()) {
    final parent = folder.parent;
    if (parent.path == folder.path) {
      throw StateError('No repository root above ${Directory.current.path}.');
    }
    folder = parent;
  }
  return folder.path;
}
