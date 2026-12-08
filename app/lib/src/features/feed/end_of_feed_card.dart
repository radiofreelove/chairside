import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../design_system/companion_theme.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';

/// Terminal resting state at the end of the finite feed.
///
/// Rendered directly on the bare canvas with generous breathing room and a
/// quiet hairline rule above it so the feed visibly exhales instead of looking
/// like another story card, followed by a concise medical-disclaimer footer
/// and a single-tap Refresh option for switch and motor-impaired readers.
class EndOfFeedCard extends StatelessWidget {
  const EndOfFeedCard({
    super.key,
    this.isSavedView = false,
    this.headingFocusNode,
    this.onRefresh,
    this.refreshing = false,
  });

  final bool isSavedView;
  final FocusNode? headingFocusNode;
  final VoidCallback? onRefresh;
  final bool refreshing;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final headingText = Text(
      isSavedView
          ? AppConfig.savedEndOfFeedMessage
          : AppConfig.caughtUpMessage,
      style: TypographyScale.headline(tokens),
      textAlign: TextAlign.center,
    );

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
          Semantics(
            container: true,
            header: true,
            child: headingFocusNode != null
                ? Focus(
                    focusNode: headingFocusNode,
                    skipTraversal: true,
                    child: headingText,
                  )
                : headingText,
          ),
          const SizedBox(height: 16),
          Text(
            AppConfig.endOfFeedDisclaimer,
            style: TypographyScale.secondary(tokens).copyWith(fontSize: 14),
            textAlign: TextAlign.center,
          ),
          if (onRefresh != null) ...<Widget>[
            const SizedBox(height: 20),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
              child: OutlinedButton(
                key: const ValueKey<String>('end-of-feed-refresh-button'),
                onPressed: refreshing ? null : onRefresh,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(56, 52),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  side: BorderSide(color: tokens.controlBorder),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ).copyWith(
                  side: CompanionTheme.focusAwareSide(
                      tokens, tokens.controlBorder),
                  animationDuration: reduceMotion ? Duration.zero : null,
                ),
                child: Text(
                  refreshing ? 'Refreshing...' : 'Refresh',
                  softWrap: true,
                  textAlign: TextAlign.center,
                  style: TypographyScale.uiLabel(tokens).copyWith(
                    color: refreshing ? tokens.secondaryText : tokens.sage,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
