/// Where this browser tab keeps its desk session.
///
/// The session lives in the tab's sessionStorage: it survives a reload, so
/// the editor is not asked for new codes each time, and it is gone when the
/// tab closes. It never goes to localStorage or a cookie.
library;

import 'session_store_memory.dart'
    if (dart.library.js_interop) 'session_store_web.dart'
    as platform;

abstract interface class SessionStore {
  /// The store for the platform the Editor runs on: the tab's
  /// sessionStorage on the web, memory elsewhere (tests).
  factory SessionStore.forPlatform() => platform.platformStore();

  String? read();

  void write(String session);

  void clear();
}

/// A store in memory, for tests and anywhere without a browser.
final class MemorySessionStore implements SessionStore {
  String? _value;

  @override
  String? read() => _value;

  @override
  void write(String session) => _value = session;

  @override
  void clear() => _value = null;
}
