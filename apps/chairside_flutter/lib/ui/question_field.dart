import 'package:chairside_core/chairside_core.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import '../generated/design_tokens.g.dart';
import '../theme/reader_theme.dart';
import 'focus_ring.dart';
import 'pressable.dart';
import 'reader_sheet.dart';

/// A private text field with its label above it.
class PrivateField extends StatefulWidget {
  /// Creates a field that holds [text] and at most [limit] characters.
  const PrivateField({
    required this.label,
    required this.text,
    required this.limit,
    required this.onChanged,
    this.semanticsLabel,
    this.showsCount = false,
    super.key,
  });

  /// What the field is for.
  final String label;

  /// What assistive technology calls the field when it needs more context than
  /// [label].
  final String? semanticsLabel;

  /// The text so far.
  final String text;

  /// The most characters, counted as Unicode scalar values.
  final int limit;

  /// Receives every change.
  final ValueChanged<String> onChanged;

  /// Whether it shows how much of the limit is used.
  final bool showsCount;

  @override
  State<PrivateField> createState() => _PrivateFieldState();
}

class _PrivateFieldState extends State<PrivateField> {
  late final _controller = TextEditingController(text: widget.text);
  late final _focusNode = FocusNode()..addListener(_onFocusChanged);
  var _wasTrimmed = false;

  void _onFocusChanged() {
    DoneBar.updateEditableFocus(_focusNode, hasFocus: _focusNode.hasFocus);
    setState(() {});
    if (!_focusNode.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _focusNode.hasFocus) FocusReveal.revealIfPresent(context);
    });
  }

  void _onTrimmed() {
    if (_wasTrimmed) return;
    setState(() => _wasTrimmed = true);
  }

  void _onChanged(String text) {
    if (_wasTrimmed && text.runes.length < widget.limit) {
      setState(() => _wasTrimmed = false);
    }
    widget.onChanged(text);
  }

  @override
  void didUpdateWidget(PrivateField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The same question can be open on the story and in visit prep.
    if (_controller.text != widget.text) _controller.text = widget.text;
    if (_wasTrimmed && widget.text.runes.length < widget.limit) {
      _wasTrimmed = false;
    }
  }

  @override
  void dispose() {
    DoneBar.updateEditableFocus(_focusNode, hasFocus: false);
    _focusNode
      ..removeListener(_onFocusChanged)
      ..dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    final palette = theme.palette;
    final caption = theme.text(
      ChairsideType.caption,
      color: palette.secondaryText,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ChairsideTokens.spaceS,
      children: [
        ExcludeSemantics(
          child: Text(widget.label, style: theme.text(ChairsideType.note)),
        ),
        Semantics(
          label: widget.semanticsLabel ?? widget.label,
          child: FocusRing(
            isFocused: _focusNode.hasFocus,
            radius: ChairsideTokens.radiusSheet,
            child: CupertinoTextField(
              controller: _controller,
              focusNode: _focusNode,
              onChanged: _onChanged,
              inputFormatters: [
                _CleanText(widget.limit, onTrimmed: _onTrimmed),
              ],
              minLines: 3,
              maxLines: null,
              textCapitalization: TextCapitalization.sentences,
              style: theme.text(ChairsideType.body),
              cursorColor: palette.primaryText,
              padding: const EdgeInsets.all(ChairsideTokens.spaceM),
              decoration: BoxDecoration(
                color: palette.card,
                border: Border.all(color: palette.controlBorder, width: 1.25),
                borderRadius: BorderRadius.circular(
                  ChairsideTokens.radiusSheet,
                ),
              ),
            ),
          ),
        ),
        if (widget.showsCount)
          Text(
            AppCopy.questionCount(
              widget.text.runes.length,
              limit: widget.limit,
            ),
            style: caption,
            textAlign: TextAlign.end,
          ),
        if (_wasTrimmed)
          Semantics(
            liveRegion: true,
            child: Text(
              AppCopy.textTrimmed(widget.limit),
              style: theme.text(
                ChairsideType.caption,
                color: palette.accentAttention,
              ),
            ),
          ),
      ],
    );
  }
}

/// Read-only display of a private question saved before a story was retracted.
class RetractedQuestionBlock extends StatelessWidget {
  /// Creates a read-only block for [question].
  const RetractedQuestionBlock({required this.question, super.key});

  /// The saved question text.
  final String question;

  @override
  Widget build(BuildContext context) {
    final theme = ReaderTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: ChairsideTokens.spaceXs,
      children: [
        Text(
          AppCopy.retractedQuestionLabel,
          style: theme.text(
            ChairsideType.note,
            color: theme.palette.secondaryText,
          ),
        ),
        Text(question, style: theme.text(ChairsideType.body)),
      ],
    );
  }
}

/// Keeps what a reader types inside the shared rules.
class _CleanText extends TextInputFormatter {
  _CleanText(this.limit, {required this.onTrimmed});

  final int limit;
  final VoidCallback onTrimmed;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final clean = cleanReaderText(newValue.text, limit: limit);
    final wasTrimmed =
        clean.runes.length == limit &&
        cleanReaderText(newValue.text, limit: limit + 1).runes.length > limit;
    if (wasTrimmed) onTrimmed();
    if (clean == newValue.text) return newValue;
    return TextEditingValue(
      text: clean,
      selection: TextSelection.collapsed(
        offset: newValue.selection.end.clamp(0, clean.length),
      ),
    );
  }
}
