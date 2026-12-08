import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../design_system/adaptive_controls.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';
import '../filters/about_safety_sheet.dart';

/// Masthead holding the wordmark, calm 1-tap `About & safety` entry point,
/// truthful companion tagline, and concise educational disclaimer above the fold.
class QuietPresenceHeader extends StatelessWidget {
  const QuietPresenceHeader({super.key, this.onOpenAbout});

  final VoidCallback? onOpenAbout;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final screenSize = MediaQuery.sizeOf(context);
    final isLandscapeCompact =
        screenSize.height > 0 && screenSize.height < 430;
    final effectiveScale = MediaQuery.textScalerOf(context).scale(1.0);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final stackTitleRow = effectiveScale > 1.5 || screenSize.width < 340;

    final titleWidget = Semantics(
      container: true,
      header: true,
      child: Text(
        AppConfig.appTitle,
        style: TypographyScale.headline(tokens).copyWith(
          fontSize: isLandscapeCompact ? 21 : 24,
        ),
      ),
    );

    final aboutButton = ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      child: TextButton(
        key: const ValueKey<String>('about-safety-header-button'),
        onPressed: onOpenAbout ??
            () => showAdaptiveSheet<void>(
                  context: context,
                  builder: (_) => const AboutSafetySheet(),
                ),
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          tapTargetSize: MaterialTapTargetSize.padded,
        ).copyWith(
          animationDuration: reduceMotion ? Duration.zero : null,
        ),
        child: Text(
          'About & safety',
          softWrap: true,
          textAlign: TextAlign.center,
          style: TypographyScale.uiLabel(tokens).copyWith(
            color: tokens.sage,
            fontSize: 13.5,
          ),
        ),
      ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        isLandscapeCompact ? 6 : 12,
        20,
        isLandscapeCompact ? 4 : 8,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (stackTitleRow)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                titleWidget,
                aboutButton,
              ],
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Expanded(child: titleWidget),
                const SizedBox(width: 8),
                aboutButton,
              ],
            ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ExcludeSemantics(
                child: Container(
                  margin: const EdgeInsets.only(top: 10),
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: tokens.presence,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  AppConfig.quietCompanyLine,
                  style: TypographyScale.secondary(tokens),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            AppConfig.headerDisclaimerLine,
            semanticsLabel:
                'Curated oncology research summaries, educational only, not medical advice',
            style: TypographyScale.secondary(tokens).copyWith(
              fontSize: 13,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}
