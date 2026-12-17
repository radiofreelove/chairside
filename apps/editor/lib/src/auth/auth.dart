/// Signing in to the desk: an email sign-in link, then an authenticator
/// code.
///
/// Cloudflare Access already asked for an email code before the browser
/// received the Editor at all. This is the desk's own sign-in: Supabase
/// Auth emails a sign-in link to the editor's address, the link opens the
/// Editor again with a first session, and the Editor then asks for a code
/// from an authenticator app (TOTP). Only a session with both (assurance
/// level aal2) whose user is on the desk's editor list can read or change
/// anything; the database checks this on every request. See
/// docs/decisions/0014-desk-sign-in-link.md.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

/// Where sign-in stands.
sealed class SignInStep {
  const SignInStep();
}

/// Starting up or waiting on the desk.
final class CheckingSession extends SignInStep {
  const CheckingSession();
}

/// No session: ask for the email address.
final class SignedOut extends SignInStep {
  const SignedOut();
}

/// A sign-in link was sent to [email]. Opening it starts the Editor again
/// in a new tab, signed in with the first factor.
final class SignInLinkSent extends SignInStep {
  const SignInLinkSent(this.email);

  final String email;
}

/// The sign-in link worked; ask for the authenticator code.
final class AuthenticatorNeeded extends SignInStep {
  const AuthenticatorNeeded(this.factorId);

  final String factorId;
}

/// The account has no authenticator yet: show the setup key, then ask for
/// the first code.
final class AuthenticatorSetup extends SignInStep {
  const AuthenticatorSetup(this.setup);

  final TotpSetup setup;
}

/// Signed in with both codes, but not on the editor list.
final class NotAnEditor extends SignInStep {
  const NotAnEditor(this.email);

  final String? email;
}

/// Signed in with both codes and on the editor list.
final class SignedIn extends SignInStep {
  const SignedIn(this.email);

  final String? email;
}

/// A new authenticator, waiting for its first code.
final class TotpSetup {
  const TotpSetup({
    required this.factorId,
    required this.secret,
    required this.uri,
  });

  final String factorId;

  /// The key to type into an authenticator app.
  final String secret;

  /// The `otpauth://` address a QR code carries.
  final String uri;
}

/// What sign-in needs from Supabase Auth. The real one is in
/// supabase_auth.dart; tests use a fake.
abstract interface class AuthBackend {
  /// The signed-in address, if any.
  String? get email;

  bool get hasSession;

  /// Whether the current session has the second factor (aal2).
  bool get hasSecondFactor;

  /// Fires when the session ends on its own (it could not be refreshed, or
  /// it was signed out in another tab).
  Stream<void> get sessionEnded;

  /// Picks up the session this tab already had, if any.
  Future<void> restore();

  /// Emails a sign-in link to [email]. The link returns to the Editor.
  Future<void> sendSignInLink(String email);

  /// Finishes signing in with the sign-in link the Editor was opened with.
  /// Returns false when the Editor was not opened from a sign-in link, and
  /// throws when the link carried an error or the desk refused it.
  Future<bool> completeSignInLink();

  /// The verified authenticator's id, or null when there is none.
  Future<String?> verifiedAuthenticator();

  /// Starts setting up an authenticator. Removes any setup that was started
  /// before and never finished.
  Future<TotpSetup> startAuthenticatorSetup();

  Future<void> verifyAuthenticatorCode(String factorId, String code);

  /// Asks the desk whether this session may use it.
  Future<bool> isEditor();

  Future<void> signOut();
}

/// Drives sign-in for the screens.
final class AuthController extends ChangeNotifier {
  AuthController(this._backend);

  final AuthBackend _backend;
  StreamSubscription<void>? _ended;

  SignInStep _step = const CheckingSession();
  SignInStep get step => _step;

  /// What went wrong with the last attempt, in plain words.
  String? _error;
  String? get error => _error;

  bool _busy = false;
  bool get busy => _busy;

  /// Finishes a sign-in link the Editor was opened with, or restores this
  /// tab's session, and works out the next step.
  Future<void> start() async {
    _ended ??= _backend.sessionEnded.listen((_) {
      _step = const SignedOut();
      _error = 'The session ended. Sign in again.';
      notifyListeners();
    });
    await _run(() async {
      if (_backend.hasSession) {
        await _advance();
        return;
      }
      SignInProblem? linkProblem;
      var fromLink = false;
      try {
        fromLink = await _backend.completeSignInLink();
      } on Object catch (error) {
        linkProblem = SignInProblem(describeLinkError(error));
      }
      if (!fromLink) {
        try {
          await _backend.restore();
        } on Object {
          // A stored session that no longer works just means signing in.
        }
      }
      await _advance();
      if (linkProblem != null && _step is SignedOut) throw linkProblem;
    });
  }

  Future<void> sendSignInLink(String email) => _run(() async {
    final address = email.trim();
    if (!address.contains('@')) {
      throw const SignInProblem('Enter the email address the desk knows.');
    }
    await _backend.sendSignInLink(address);
    _step = SignInLinkSent(address);
  });

  /// Sends the link again to the address it went to before.
  Future<void> resendSignInLink() async {
    if (_step case SignInLinkSent(:final email)) await sendSignInLink(email);
  }

  Future<void> verifyAuthenticatorCode(String code) => _run(() async {
    final factorId = switch (_step) {
      AuthenticatorNeeded(:final factorId) => factorId,
      AuthenticatorSetup(:final setup) => setup.factorId,
      _ => null,
    };
    if (factorId == null) return;
    await _backend.verifyAuthenticatorCode(factorId, _digits(code));
    await _advance();
  });

  /// Back to the email step, for a typo in the address.
  void startOver() {
    _step = const SignedOut();
    _error = null;
    notifyListeners();
  }

  Future<void> signOut() => _run(() async {
    await _backend.signOut();
    _step = const SignedOut();
  });

  /// Called when the desk refuses a request for want of a session.
  void sessionRefused(String message) {
    if (_step is! SignedIn) return;
    _step = const SignedOut();
    _error = message;
    notifyListeners();
  }

  Future<void> _advance() async {
    if (!_backend.hasSession) {
      _step = const SignedOut();
      return;
    }
    if (!_backend.hasSecondFactor) {
      final factorId = await _backend.verifiedAuthenticator();
      _step = factorId != null
          ? AuthenticatorNeeded(factorId)
          : AuthenticatorSetup(await _backend.startAuthenticatorSetup());
      return;
    }
    _step = await _backend.isEditor()
        ? SignedIn(_backend.email)
        : NotAnEditor(_backend.email);
  }

  Future<void> _run(Future<void> Function() body) async {
    if (_busy) return;
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      await body();
    } on SignInProblem catch (problem) {
      _error = problem.message;
    } on Object catch (error) {
      _error = describeAuthError(error);
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    unawaited(_ended?.cancel());
    super.dispose();
  }
}

/// A sign-in problem with a message ready for the editor.
final class SignInProblem implements Exception {
  const SignInProblem(this.message);

  final String message;

  @override
  String toString() => message;
}

String _digits(String code) => code.replaceAll(RegExp(r'\s'), '');

/// A plain message for an error from Supabase Auth. Supabase's messages
/// differ in case ("Invalid TOTP code entered"), so matching ignores it.
String describeAuthError(Object error) {
  if (error is SignInProblem) return error.message;
  final text = '$error';
  final lower = text.toLowerCase();
  if (lower.contains('rate limit') ||
      lower.contains('429') ||
      lower.contains('only request this after')) {
    return 'Too many sign-in emails were asked for. Wait a while, then try '
        'again.';
  }
  if (lower.contains('expired') || lower.contains('invalid')) {
    return 'That code did not work. Enter the code your authenticator app '
        'shows now.';
  }
  if (lower.contains('signups not allowed') ||
      lower.contains('not found') ||
      lower.contains('otp_disabled')) {
    return 'The desk did not send a link to that address.';
  }
  return 'Sign-in failed: $text';
}

/// A plain message for a sign-in link that did not work.
String describeLinkError(Object error) {
  if (error is SignInProblem) return error.message;
  final text = '$error';
  final lower = text.toLowerCase();
  if (lower.contains('expired') ||
      lower.contains('invalid') ||
      lower.contains('access_denied')) {
    return 'That sign-in link has expired or was already used. Each link '
        'works once. Send a new one.';
  }
  return 'The sign-in link did not work: $text';
}
