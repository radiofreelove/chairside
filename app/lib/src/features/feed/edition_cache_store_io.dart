import 'dart:io';

import 'edition_cache_store.dart';

/// File-backed [EditionCacheStore] residing in the OS temp/cache directory so
/// the ~855 KB edition corpus never triggers `SharedPreferences` /
/// `NSUserDefaults` fsyncs on every bookmark or Quiet Nod toggle.
class FileEditionCacheStore implements EditionCacheStore {
  FileEditionCacheStore({String? filePath}) : file = File(filePath ?? defaultPath);

  static String get defaultPath =>
      '${Directory.systemTemp.path}${Platform.pathSeparator}chairside_cached_edition_v2.json';

  final File file;

  @override
  Future<String?> read() async {
    if (!file.existsSync()) return null;
    return file.readAsStringSync();
  }

  @override
  Future<void> write(String contents) async {
    final parent = file.parent;
    if (!parent.existsSync()) {
      parent.createSync(recursive: true);
    }
    final tmp = File('${file.path}.tmp');
    try {
      tmp.writeAsStringSync(contents);
      tmp.renameSync(file.path);
    } catch (_) {
      file.writeAsStringSync(contents);
      if (tmp.existsSync()) {
        try {
          tmp.deleteSync();
        } catch (_) {}
      }
    }
  }

  @override
  Future<void> delete() async {
    if (file.existsSync()) {
      file.deleteSync();
    }
    final tmp = File('${file.path}.tmp');
    if (tmp.existsSync()) {
      tmp.deleteSync();
    }
  }
}

EditionCacheStore createPlatformEditionCacheStore({String? filePath}) =>
    FileEditionCacheStore(filePath: filePath);

Future<void> clearPlatformEditionCacheStore() =>
    FileEditionCacheStore().delete();
