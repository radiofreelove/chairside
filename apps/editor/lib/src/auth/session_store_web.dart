import 'package:web/web.dart' as web;

import 'session_store.dart';

const _key = 'chairside-editor-session';

SessionStore platformStore() => _TabSessionStore();

final class _TabSessionStore implements SessionStore {
  @override
  String? read() => web.window.sessionStorage.getItem(_key);

  @override
  void write(String session) =>
      web.window.sessionStorage.setItem(_key, session);

  @override
  void clear() => web.window.sessionStorage.removeItem(_key);
}
