import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';

/// Masthead holding the wordmark, truthful companion tagline, and concise
/// educational disclaimer with zero interactive controls in the top 25% zone.
class QuietPresenceHeader extends StatelessWidget {
  const QuietPresenceHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final screenSize = MediaQuery.sizeOf(context);
    final isLandscapeCompact =
        screenSize.height > 0 && screenSize.height < 430;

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
          Semantics(
            container: true,
            header: true,
            child: Text(
              AppConfig.appTitle,
              style: TypographyScale.headline(tokens).copyWith(
                fontSize: isLandscapeCompact ? 21 : 24,
              ),
            ),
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
