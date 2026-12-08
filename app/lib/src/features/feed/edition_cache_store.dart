import 'edition_cache_store_stub.dart'
    if (dart.library.io) 'edition_cache_store_io.dart' as impl;

/// Persistent storage interface for the offline edition JSON cache.
abstract class EditionCacheStore {
  Future<String?> read();
  Future<void> write(String contents);
  Future<void> delete();
}

/// In-memory [EditionCacheStore] for web and isolated unit tests.
class MemoryEditionCacheStore implements EditionCacheStore {
  MemoryEditionCacheStore([this._contents]);

  String? _contents;

  @override
  Future<String?> read() async => _contents;

  @override
  Future<void> write(String contents) async {
    _contents = contents;
  }

  @override
  Future<void> delete() async {
    _contents = null;
  }
}

EditionCacheStore createDefaultEditionCacheStore({String? filePath}) =>
    impl.createPlatformEditionCacheStore(filePath: filePath);

Future<void> clearDefaultEditionCacheStore() =>
    impl.clearPlatformEditionCacheStore();
