// The sign-in steps: email sign-in link, authenticator, editor list.
import 'package:chairside_editor/src/auth/auth.dart';
import 'package:chairside_editor/src/auth/opening_address.dart';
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

  test('sending a link waits for it to be opened', () async {
    final backend = FakeAuthBackend();
    final auth = AuthController(backend);
    await auth.start();
    await auth.sendSignInLink('  editor@example.org ');
    expect(backend.calls, contains('send editor@example.org'));
    expect(auth.step, isA<SignInLinkSent>());
    expect((auth.step as SignInLinkSent).email, 'editor@example.org');
    expect(backend.hasSession, isFalse);
  });

  test('sending another link goes to the same address', () async {
    final backend = FakeAuthBackend();
    final auth = AuthController(backend);
    await auth.start();
    await auth.sendSignInLink('editor@example.org');
    await auth.resendSignInLink();
    expect(
      backend.calls.where((c) => c == 'send editor@example.org'),
      hasLength(2),
    );
    expect(auth.step, isA<SignInLinkSent>());
  });

  test('a first sign-in from the link sets up an authenticator', () async {
    final backend = FakeAuthBackend()..openedFromLink = true;
    final auth = AuthController(backend);
    await auth.start();
    expect(backend.calls, contains('link'));
    expect(backend.calls, isNot(contains('restore')));
    final setup = auth.step;
    expect(setup, isA<AuthenticatorSetup>());
    expect((setup as AuthenticatorSetup).setup.uri, startsWith('otpauth://'));
    await auth.verifyAuthenticatorCode('654 321');
    expect(backend.calls, contains('totp new-factor 654321'));
    expect(auth.step, isA<SignedIn>());
  });

  test('a returning editor is asked for the authenticator code', () async {
    final backend = FakeAuthBackend(factorId: 'factor-1')
      ..openedFromLink = true;
    final auth = AuthController(backend);
    await auth.start();
    expect(auth.step, isA<AuthenticatorNeeded>());
    expect(backend.calls, isNot(contains('setup')));
    await auth.verifyAuthenticatorCode('111222');
    expect(backend.calls, contains('totp factor-1 111222'));
    expect(auth.step, isA<SignedIn>());
  });

  test('a used or expired link signs out and says why', () async {
    final backend = FakeAuthBackend()
      ..linkError = 'Email link is invalid or has expired';
    final auth = AuthController(backend);
    await auth.start();
    expect(auth.step, isA<SignedOut>());
    expect(auth.error, contains('expired or was already used'));
    expect(auth.busy, isFalse);
  });

  test('a failed link falls back to the tab\'s own session', () async {
    final backend = FakeAuthBackend(restoredSession: true)
      ..linkError = 'Email link is invalid or has expired';
    final auth = AuthController(backend);
    await auth.start();
    expect(backend.calls, containsAllInOrder(['link', 'restore']));
    expect(auth.step, isA<SignedIn>());
    expect(auth.error, isNull);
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
    await auth.sendSignInLink('editor');
    expect(auth.step, isA<SignedOut>());
    expect(auth.error, contains('email address'));
    expect(backend.calls, isNot(contains(startsWith('send'))));
  });

  test('a rejected authenticator code keeps the step and explains', () async {
    final backend = FakeAuthBackend(factorId: 'factor-1')
      ..openedFromLink = true
      ..rejectNextAuthenticatorCode = true;
    final auth = AuthController(backend);
    await auth.start();
    await auth.verifyAuthenticatorCode('000000');
    expect(auth.step, isA<AuthenticatorNeeded>());
    expect(auth.error, contains('That code did not work'));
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

    // A second refusal after already leaving SignedIn does not overwrite state.
    await auth.sendSignInLink('editor@example.org');
    auth.sessionRefused('Late failure');
    expect(auth.step, isA<SignInLinkSent>());
    expect(auth.error, isNull);
  });

  test(
    'retrying start after a transient error skips re-redeeming the link',
    () async {
      final backend = FakeAuthBackend()
        ..openedFromLink = true
        ..failNextAuthenticator = true;
      final auth = AuthController(backend);
      await auth.start();
      expect(auth.step, isA<CheckingSession>());
      expect(auth.error, contains('Network unavailable'));
      expect(backend.calls, ['link']);

      await auth.start();
      expect(auth.step, isA<AuthenticatorSetup>());
      expect(auth.error, isNull);
      expect(backend.calls.where((c) => c == 'link'), hasLength(1));
    },
  );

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
      contains('Too many sign-in emails'),
    );
    expect(
      describeAuthError(
        Exception(
          'For security purposes, you can only request this after '
          '42 seconds.',
        ),
      ),
      contains('Too many sign-in emails'),
    );
    expect(
      describeAuthError(Exception('Signups not allowed for otp')),
      'The desk did not send a link to that address.',
    );
    expect(
      describeAuthError(Exception('Invalid TOTP code entered')),
      contains('That code did not work'),
    );
    expect(describeAuthError(Exception('boom')), startsWith('Sign-in failed'));
  });

  test('describeLinkError gives plain messages', () {
    expect(
      describeLinkError(
        Exception(
          'AuthException(message: Email link is invalid or has '
          'expired, statusCode: otp_expired, code: access_denied)',
        ),
      ),
      contains('expired or was already used'),
    );
    expect(
      describeLinkError(Exception('No refresh_token detected.')),
      startsWith('The sign-in link did not work'),
    );
  });

  group('signInLinkFields', () {
    test('reads the session a link left in the fragment', () {
      final fields = signInLinkFields(
        Uri.parse(
          'https://desk.example.org/#access_token=a&expires_in=3600'
          '&refresh_token=r&token_type=bearer&type=magiclink',
        ),
      );
      expect(fields['access_token'], 'a');
      expect(fields['type'], 'magiclink');
    });

    test('reads the error a link left in the fragment', () {
      final fields = signInLinkFields(
        Uri.parse(
          'https://desk.example.org/#error=access_denied'
          '&error_code=otp_expired'
          '&error_description=Email+link+is+invalid+or+has+expired',
        ),
      );
      expect(fields['error_code'], 'otp_expired');
    });

    test('ignores addresses that did not come from a link', () {
      for (final address in [
        'https://desk.example.org/',
        'https://desk.example.org/#/',
        'https://desk.example.org/#/queue',
        'https://desk.example.org/?access_token=a',
        'https://desk.example.org/#%zz',
      ]) {
        expect(signInLinkFields(Uri.parse(address)), isEmpty, reason: address);
      }
    });
  });
}
