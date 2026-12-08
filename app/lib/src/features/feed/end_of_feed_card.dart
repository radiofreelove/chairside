import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';

/// Terminal resting state at the end of the finite feed.
///
/// Rendered directly on the bare canvas with generous breathing room and a
/// quiet hairline rule above it so the feed visibly exhales instead of looking
/// like another story card, followed by a concise medical-disclaimer footer.
class EndOfFeedCard extends StatelessWidget {
  const EndOfFeedCard({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      key: const ValueKey<String>('end-of-feed-card'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(28, 36, 28, 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ExcludeSemantics(
            child: Container(
              width: 48,
              height: 1,
              color: tokens.border,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            AppConfig.caughtUpMessage,
            style: TypographyScale.headline(tokens),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          Text(
            AppConfig.endOfFeedDisclaimer,
            style: TypographyScale.secondary(tokens).copyWith(fontSize: 14),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
