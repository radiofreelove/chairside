import 'dart:io';

/// The folder of this app, from wherever the tests were started.
Directory appFolder() {
  const name = 'apps/chairside_flutter';
  for (var at = Directory.current; ; at = at.parent) {
    if (at.path.endsWith(name)) return at;
    final inside = Directory('${at.path}/$name');
    if (inside.existsSync()) return inside;
    if (at.path == at.parent.path) {
      throw StateError('Run the tests inside the repository.');
    }
  }
}
