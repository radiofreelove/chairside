import 'package:material_ui/material_ui.dart';

import '../../design_system/adaptive_controls.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';

/// The local-only "Leave a quiet nod" pill. Minimum height 52dp.
class QuietNodButton extends StatelessWidget {
  const QuietNodButton({
    super.key,
    required this.nodded,
    required this.onPressed,
  });

  final bool nodded;
  final VoidCallback onPressed;

  static const double minHeight = 52;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: minHeight, minWidth: 56),
      child: OutlinedButton(
        onPressed: () {
          if (!nodded) {
            AdaptiveHaptics.selection(context);
          }
          onPressed();
        },
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(56, minHeight),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          side: BorderSide(
            color: nodded ? tokens.amber : tokens.controlBorder,
          ),
          backgroundColor: nodded ? tokens.well : tokens.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
        ),
        child: Semantics(
          toggled: nodded,
          child: Text(
            nodded ? 'Noted quietly' : 'Leave a quiet nod',
            softWrap: true,
            textAlign: TextAlign.center,
            style: TypographyScale.nodLabel(tokens, nodded: nodded),
          ),
        ),
      ),
    );
  }
}

/// Local-only "Save for my oncologist" bookmark pill. Minimum height 52dp.
class SaveForOncologistButton extends StatelessWidget {
  const SaveForOncologistButton({
    super.key,
    required this.saved,
    required this.onPressed,
  });

  final bool saved;
  final VoidCallback onPressed;

  static const double minHeight = 52;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: minHeight, minWidth: 56),
      child: OutlinedButton(
        onPressed: () {
          if (!saved) {
            AdaptiveHaptics.selection(context);
          }
          onPressed();
        },
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(56, minHeight),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          side: BorderSide(
            color: saved ? tokens.sage : tokens.controlBorder,
          ),
          backgroundColor: saved ? tokens.well : tokens.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
        ),
        child: Semantics(
          toggled: saved,
          child: Text(
            saved ? 'Saved for my oncologist' : 'Save for my oncologist',
            softWrap: true,
            textAlign: TextAlign.center,
            style: TypographyScale.uiLabel(tokens).copyWith(
              color: saved ? tokens.sage : tokens.primaryText,
            ),
          ),
        ),
      ),
    );
  }
}

/// Optional on-device "Listen" / "Stop listening" read-aloud pill. Minimum 52dp.
class ListenQuietlyButton extends StatelessWidget {
  const ListenQuietlyButton({
    super.key,
    required this.speaking,
    required this.onPressed,
  });

  final bool speaking;
  final VoidCallback onPressed;

  static const double minHeight = 52;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: minHeight, minWidth: 56),
      child: OutlinedButton(
        onPressed: () {
          AdaptiveHaptics.selection(context);
          onPressed();
        },
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(56, minHeight),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          side: BorderSide(
            color: speaking ? tokens.amber : tokens.controlBorder,
          ),
          backgroundColor: speaking ? tokens.well : tokens.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
          ),
        ),
        child: Semantics(
          toggled: speaking,
          child: Text(
            speaking ? 'Stop listening' : 'Listen',
            semanticsLabel: speaking ? 'Stop listening' : 'Listen quietly',
            softWrap: true,
            textAlign: TextAlign.center,
            style: TypographyScale.uiLabel(tokens).copyWith(
              color: speaking ? tokens.amber : tokens.primaryText,
            ),
          ),
        ),
      ),
    );
  }
}
