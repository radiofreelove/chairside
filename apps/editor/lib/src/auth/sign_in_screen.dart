/// The sign-in screens: email, the emailed sign-in link, then the
/// authenticator code.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr/qr.dart';

import '../ui/theme.dart';
import 'auth.dart';

class SignInScreen extends StatelessWidget {
  const SignInScreen({required this.auth, super.key});

  final AuthController auth;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ListenableBuilder(
                listenable: auth,
                builder: (context, _) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        'Chairside Editor',
                        style: headlineStyle(context, size: 26),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ..._step(context),
                    if (auth.error case final error?) ...[
                      const SizedBox(height: 12),
                      Text(
                        error,
                        style: const TextStyle(color: findingRed),
                        semanticsLabel: 'Problem: $error',
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> _step(BuildContext context) => switch (auth.step) {
    CheckingSession() =>
      auth.busy || auth.error == null
          ? const [Center(child: CircularProgressIndicator())]
          : [
              const Text(
                'Could not check the session with the desk. Try again, or '
                'start over to sign in with a new link.',
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: auth.start,
                child: const Text('Try again'),
              ),
              TextButton(
                onPressed: auth.startOver,
                child: const Text('Start over'),
              ),
            ],
    SignedIn() => const [Center(child: CircularProgressIndicator())],
    SignedOut() => [
      const Text(
        'Sign in with the address on the desk\'s editor list. The desk '
        'emails a sign-in link to it.',
      ),
      const SizedBox(height: 16),
      _CodeForm(
        key: const ValueKey('email'),
        label: 'Email address',
        action: 'Send link',
        busy: auth.busy,
        keyboard: TextInputType.emailAddress,
        autofill: const [AutofillHints.email],
        onSubmit: auth.sendSignInLink,
      ),
    ],
    SignInLinkSent(:final email) => [
      Text(
        'We sent a sign-in link to $email. Open it on this device, in this '
        'browser. It opens the Editor in a new tab, and works once.',
      ),
      const SizedBox(height: 16),
      OutlinedButton(
        onPressed: auth.busy ? null : auth.resendSignInLink,
        child: const Text('Send another link'),
      ),
      TextButton(
        onPressed: auth.busy ? null : auth.startOver,
        child: const Text('Use a different address'),
      ),
    ],
    AuthenticatorNeeded() => [
      const Text('Enter the code your authenticator app shows for Chairside.'),
      const SizedBox(height: 16),
      _CodeForm(
        key: const ValueKey('totp'),
        label: 'Authenticator code',
        action: 'Sign in',
        busy: auth.busy,
        keyboard: TextInputType.number,
        autofill: const [AutofillHints.oneTimeCode],
        onSubmit: auth.verifyAuthenticatorCode,
      ),
    ],
    AuthenticatorSetup(:final setup) => [
      const Text(
        'This account has no authenticator yet. Scan the code with an '
        'authenticator app, or type the key into it, then enter the code it '
        'shows. Every later sign-in asks for a code from the same app.',
      ),
      const SizedBox(height: 16),
      Center(child: _QrCode(data: setup.uri)),
      const SizedBox(height: 12),
      _SetupKey(secret: setup.secret),
      const SizedBox(height: 16),
      _CodeForm(
        key: const ValueKey('totp-setup'),
        label: 'Authenticator code',
        action: 'Finish setup',
        busy: auth.busy,
        keyboard: TextInputType.number,
        autofill: const [AutofillHints.oneTimeCode],
        onSubmit: auth.verifyAuthenticatorCode,
      ),
    ],
    NotAnEditor(:final email) => [
      Text(
        '${email ?? 'This account'} signed in, but is not on the desk\'s '
        'editor list, so the desk shows it nothing. The owner adds editors '
        '(see docs/setup/accounts.md).',
      ),
      const SizedBox(height: 16),
      OutlinedButton(
        onPressed: auth.busy ? null : auth.signOut,
        child: const Text('Sign out'),
      ),
    ],
  };
}

class _CodeForm extends StatefulWidget {
  const _CodeForm({
    required this.label,
    required this.action,
    required this.busy,
    required this.keyboard,
    required this.autofill,
    required this.onSubmit,
    super.key,
  });

  final String label;
  final String action;
  final bool busy;
  final TextInputType keyboard;
  final List<String> autofill;
  final Future<void> Function(String value) onSubmit;

  @override
  State<_CodeForm> createState() => _CodeFormState();
}

class _CodeFormState extends State<_CodeForm> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (widget.busy || _controller.text.trim().isEmpty) return;
    await widget.onSubmit(_controller.text);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: widget.keyboard,
        autofillHints: widget.autofill,
        enabled: !widget.busy,
        decoration: InputDecoration(labelText: widget.label),
        onSubmitted: (_) => _submit(),
      ),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: widget.busy ? null : _submit,
        child: widget.busy
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Text(widget.action),
      ),
    ],
  );
}

class _SetupKey extends StatelessWidget {
  const _SetupKey({required this.secret});

  final String secret;

  /// The key in groups of four, as authenticator apps print it.
  String get _grouped => [
    for (var i = 0; i < secret.length; i += 4)
      secret.substring(i, i + 4 > secret.length ? secret.length : i + 4),
  ].join(' ');

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: SelectableText(
          _grouped,
          style: monoStyle(context, size: 15),
          semanticsLabel: 'Setup key $_grouped',
        ),
      ),
      IconButton(
        tooltip: 'Copy the setup key',
        icon: const Icon(Icons.copy),
        onPressed: () => Clipboard.setData(ClipboardData(text: secret)),
      ),
    ],
  );
}

/// A QR code drawn by the app itself, so the setup key never goes to a
/// QR service.
class _QrCode extends StatelessWidget {
  const _QrCode({required this.data});

  final String data;

  @override
  Widget build(BuildContext context) {
    final image = QrImage(QrCode(payload: QrPayload.fromString(data)));
    return Semantics(
      label:
          'QR code for the authenticator app. The setup key below holds '
          'the same information.',
      child: Container(
        color: const Color(0xFFF8F3EB),
        padding: const EdgeInsets.all(12),
        child: CustomPaint(
          size: const Size.square(200),
          painter: _QrPainter(image),
        ),
      ),
    );
  }
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.image);

  final QrImage image;

  @override
  void paint(Canvas canvas, Size size) {
    final count = image.moduleCount;
    final cell = size.width / count;
    final paint = Paint()..color = const Color(0xFF171412);
    for (var row = 0; row < count; row++) {
      for (var col = 0; col < count; col++) {
        if (image.isDark(row, col)) {
          canvas.drawRect(
            Rect.fromLTWH(col * cell, row * cell, cell + 0.5, cell + 0.5),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter oldDelegate) => oldDelegate.image != image;
}
