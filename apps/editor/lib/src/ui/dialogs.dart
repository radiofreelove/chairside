/// Dialogs that ask for a reason or a confirmation.
library;

import 'package:material_ui/material_ui.dart';

/// Asks for text, such as a rejection reason. Returns null when cancelled.
Future<String?> askForText(
  BuildContext context, {
  required String title,
  required String label,
  required String action,
  String? explanation,
  String? initial,
  String? Function(String text)? check,
}) => showDialog<String>(
  context: context,
  builder: (context) => _TextDialog(
    title: title,
    label: label,
    action: action,
    explanation: explanation,
    initial: initial,
    check: check,
  ),
);

class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.title,
    required this.label,
    required this.action,
    this.explanation,
    this.initial,
    this.check,
  });

  final String title;
  final String label;
  final String action;
  final String? explanation;
  final String? initial;
  final String? Function(String text)? check;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _controller = TextEditingController(text: widget.initial);
  String? _problem;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _controller.text.trim();
    final problem = text.isEmpty
        ? 'This is required.'
        : widget.check?.call(text);
    if (problem != null) {
      setState(() => _problem = problem);
      return;
    }
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 520,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.explanation case final text?) ...[
            Text(text),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _controller,
            autofocus: true,
            minLines: 3,
            maxLines: 8,
            decoration: InputDecoration(
              labelText: widget.label,
              errorText: _problem,
              errorMaxLines: 4,
            ),
            onChanged: (_) {
              if (_problem != null) setState(() => _problem = null);
            },
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _submit, child: Text(widget.action)),
    ],
  );
}

/// Asks the editor to confirm. Returns true when confirmed.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required Widget body,
  required String action,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(child: body),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;
