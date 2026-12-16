// The sign-in steps: email code, authenticator, editor list.
import 'package:chairside_editor/src/auth/auth.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

void main() {
  test('a tab with no session starts signed out', () async {
    final auth = AuthController(FakeAuthBackend());
    await auth.start();
    expect(auth.step, isA<SignedOut>());
    expect(auth.error, isNull);
  });

  test('a tab with a full session goes straight to the desk', () async {
    final auth = AuthController(FakeAuthBackend(restoredSession: true));
    await auth.start();
    expect(auth.step, isA<SignedIn>());
    expect((auth.step as SignedIn).email, 'editor@example.org');
  });

  test('a first sign-in sets up an authenticator', () async {
    final backend = FakeAuthBackend();
    final auth = AuthController(backend);
    await auth.start();
    await auth.sendEmailCode('  editor@example.org ');
    expect(auth.step, isA<EmailCodeSent>());
    expect((auth.step as EmailCodeSent).email, 'editor@example.org');
    await auth.verifyEmailCode('123 456');
    expect(backend.calls, contains('verify editor@example.org 123456'));
    final setup = auth.step;
    expect(setup, isA<AuthenticatorSetup>());
    expect((setup as AuthenticatorSetup).setup.uri, startsWith('otpauth://'));
    await auth.verifyAuthenticatorCode('654321');
    expect(backend.calls, contains('totp new-factor 654321'));
    expect(auth.step, isA<SignedIn>());
  });

  test('a returning editor is asked for the authenticator code', () async {
    final backend = FakeAuthBackend(factorId: 'factor-1');
    final auth = AuthController(backend);
    await auth.start();
    await auth.sendEmailCode('editor@example.org');
    await auth.verifyEmailCode('123456');
    expect(auth.step, isA<AuthenticatorNeeded>());
    expect(backend.calls, isNot(contains('setup')));
    await auth.verifyAuthenticatorCode('111222');
    expect(backend.calls, contains('totp factor-1 111222'));
    expect(auth.step, isA<SignedIn>());
  });

  test('someone not on the editor list is told so', () async {
    final auth = AuthController(
      FakeAuthBackend(editor: false, restoredSession: true),
    );
    await auth.start();
    expect(auth.step, isA<NotAnEditor>());
  });

  test('a bad address never reaches Supabase', () async {
    final backend = FakeAuthBackend();
    final auth = AuthController(backend);
    await auth.start();
    await auth.sendEmailCode('editor');
    expect(auth.step, isA<SignedOut>());
    expect(auth.error, contains('email address'));
    expect(backend.calls, isNot(contains(startsWith('send'))));
  });

  test('a rejected code keeps the step and explains', () async {
    final backend = FakeAuthBackend()..rejectNextCode = true;
    final auth = AuthController(backend);
    await auth.start();
    await auth.sendEmailCode('editor@example.org');
    await auth.verifyEmailCode('000000');
    expect(auth.step, isA<EmailCodeSent>());
    expect(auth.error, contains('did not work'));
    expect(auth.busy, isFalse);
  });

  test('a session that ends on its own returns to sign-in', () async {
    final backend = FakeAuthBackend(restoredSession: true);
    final auth = AuthController(backend);
    await auth.start();
    expect(auth.step, isA<SignedIn>());
    backend.endSession();
    await pumpEventQueue();
    expect(auth.step, isA<SignedOut>());
    expect(auth.error, contains('session ended'));
    auth.dispose();
  });

  test('the desk refusing a session signs out with its message', () async {
    final auth = AuthController(FakeAuthBackend(restoredSession: true));
    await auth.start();
    auth.sessionRefused('Sign in again to continue.');
    expect(auth.step, isA<SignedOut>());
    expect(auth.error, 'Sign in again to continue.');
  });

  test('signing out', () async {
    final backend = FakeAuthBackend(restoredSession: true);
    final auth = AuthController(backend);
    await auth.start();
    await auth.signOut();
    expect(auth.step, isA<SignedOut>());
    expect(backend.calls.last, 'signOut');
  });

  test('describeAuthError gives plain messages', () {
    expect(
      describeAuthError(Exception('over_email_send_rate_limit: rate limit')),
      contains('Too many codes'),
    );
    expect(
      describeAuthError(Exception('Signups not allowed for otp')),
      'The desk did not send a code to that address.',
    );
    expect(describeAuthError(Exception('boom')), startsWith('Sign-in failed'));
  });
}
