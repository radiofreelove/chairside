import 'edition_cache_store.dart';

final MemoryEditionCacheStore _sharedMemoryStore = MemoryEditionCacheStore();

EditionCacheStore createPlatformEditionCacheStore({String? filePath}) =>
    _sharedMemoryStore;

Future<void> clearPlatformEditionCacheStore() => _sharedMemoryStore.delete();
