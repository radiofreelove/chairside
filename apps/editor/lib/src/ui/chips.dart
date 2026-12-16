/// Compact labels used in lists.
library;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// A small outlined label.
class Tag extends StatelessWidget {
  const Tag(this.text, {this.color, this.icon, super.key});

  final String text;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tint = color ?? scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        border: Border.all(color: tint),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: tint),
            const SizedBox(width: 4),
          ],
          Text(text, style: monoStyle(context).copyWith(color: tint)),
        ],
      ),
    );
  }
}

/// Whether a draft passes the gate.
class GateTag extends StatelessWidget {
  const GateTag({required this.passes, super.key});

  final bool passes;

  @override
  Widget build(BuildContext context) => passes
      ? Tag(
          'passes the gate',
          color: Theme.of(context).colorScheme.primary,
          icon: Icons.check,
        )
      : const Tag('fails the gate', color: findingRed, icon: Icons.block);
}
