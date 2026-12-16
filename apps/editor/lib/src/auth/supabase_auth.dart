/// Sign-in over Supabase Auth.
library;

import 'dart:async';
import 'dart:convert';

import 'package:supabase/supabase.dart';

import 'auth.dart';
import 'opening_address.dart';
import 'session_store.dart';

final class SupabaseAuthBackend implements AuthBackend {
  /// The second argument is the address the Editor was opened at (see
  /// opening_address.dart). Sign-in links return to its origin.
  SupabaseAuthBackend(this._client, this._openedAt, {SessionStore? store})
    : _store = store ?? SessionStore.forPlatform() {
    _changes = _client.auth.onAuthStateChange.listen(_remember);
  }

  /// The name authenticator apps show for the desk.
  static const issuer = 'Chairside Editor';

  final SupabaseClient _client;
  final Uri _openedAt;
  final SessionStore _store;
  late final StreamSubscription<AuthState> _changes;
  final _ended = StreamController<void>.broadcast();
  bool _signingOut = false;

  GoTrueClient get _auth => _client.auth;

  void _remember(AuthState state) {
    final session = state.session;
    switch (state.event) {
      case AuthChangeEvent.signedOut:
        _store.clear();
        if (!_signingOut) _ended.add(null);
      case _ when session != null:
        _store.write(jsonEncode(session.toJson()));
      case _:
        break;
    }
  }

  @override
  String? get email => _auth.currentUser?.email;

  @override
  bool get hasSession => _auth.currentSession != null;

  @override
  bool get hasSecondFactor =>
      _auth.mfa.getAuthenticatorAssuranceLevel().currentLevel ==
      AuthenticatorAssuranceLevels.aal2;

  @override
  Stream<void> get sessionEnded => _ended.stream;

  @override
  Future<void> restore() async {
    final saved = _store.read();
    if (saved == null) return;
    try {
      await _auth.recoverSession(saved);
    } on Object {
      _store.clear();
      rethrow;
    }
  }

  @override
  Future<void> sendSignInLink(String email) => _auth.signInWithOtp(
    email: email,
    shouldCreateUser: false,
    emailRedirectTo: '${_openedAt.origin}/',
  );

  @override
  Future<bool> completeSignInLink() async {
    if (signInLinkFields(_openedAt).isEmpty) return false;
    await _auth.getSessionFromUrl(_openedAt);
    return true;
  }

  @override
  Future<String?> verifiedAuthenticator() async {
    final factors = await _auth.mfa.listFactors();
    return factors.totp.isEmpty ? null : factors.totp.first.id;
  }

  @override
  Future<TotpSetup> startAuthenticatorSetup() async {
    final factors = await _auth.mfa.listFactors();
    for (final factor in factors.all) {
      if (factor.factorType == FactorType.totp &&
          factor.status == FactorStatus.unverified) {
        await _auth.mfa.unenroll(factor.id);
      }
    }
    final enrolled = await _auth.mfa.enroll(
      issuer: issuer,
      friendlyName: issuer,
    );
    final totp = enrolled.totp;
    if (totp == null) {
      throw const SignInProblem(
        'The desk did not return an authenticator key.',
      );
    }
    return TotpSetup(factorId: enrolled.id, secret: totp.secret, uri: totp.uri);
  }

  @override
  Future<void> verifyAuthenticatorCode(String factorId, String code) =>
      _auth.mfa.challengeAndVerify(factorId: factorId, code: code);

  @override
  Future<bool> isEditor() async =>
      await _client.rpc<Object?>('is_editor') == true;

  @override
  Future<void> signOut() async {
    _signingOut = true;
    try {
      await _auth.signOut();
    } finally {
      _store.clear();
      _signingOut = false;
    }
  }

  Future<void> dispose() async {
    await _changes.cancel();
    await _ended.close();
  }
}
