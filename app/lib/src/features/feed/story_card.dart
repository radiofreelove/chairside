import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../design_system/companion_theme.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';
import '../glossary/clinical_glossary.dart';
import 'story.dart';

export 'quiet_nod_button.dart';

/// Layer 1 of a story card: optional inactive-saved care-team warning banner,
/// unboxed sage credibility row with optional jurisdiction badge and edition
/// position, serif headline, short takeaway, regulatory/correction notices, and
/// primary source attribution + date.
class LayerOne extends StatelessWidget {
  const LayerOne({
    super.key,
    required this.story,
    this.index,
    this.total,
    this.headlineFocusNode,
    this.isInactiveSaved = false,
  });

  final Story story;
  final int? index;
  final int? total;
  final FocusNode? headlineFocusNode;
  final bool isInactiveSaved;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final showIndex = index != null && total != null && total! > 0;
    final jurisdictionBadge = story.jurisdictionBadge;
    final formattedDate = story.formattedDate;
    final spokenBadge =
        story.formattedBadge.replaceAll(RegExp(r'\s*\u00B7\s*'), ', ');
    final headlineText = Text(
      story.headline,
      style: TypographyScale.headline(tokens),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (isInactiveSaved) ...<Widget>[
          Semantics(
            liveRegion: true,
            container: true,
            child: Container(
              key: ValueKey<String>('inactive-saved-banner-${story.id}'),
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: tokens.well,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: tokens.amber, width: 1.5),
              ),
              child: Text(
                AppConfig.inactiveSavedStoryBannerText,
                style: TypographyScale.uiLabel(tokens).copyWith(
                  color: tokens.primaryText,
                  fontSize: 14.5,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        Semantics(
          container: true,
          child: Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                story.formattedBadge,
                semanticsLabel: spokenBadge,
                style: TypographyScale.badge(tokens),
              ),
              if (jurisdictionBadge != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: tokens.well,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: tokens.controlBorder),
                  ),
                  child: Text(
                    jurisdictionBadge,
                    style: TypographyScale.badge(tokens).copyWith(
                      color: tokens.primaryText,
                      fontSize: 12,
                    ),
                  ),
                ),
              if (showIndex)
                Text(
                  '${index! + 1} of $total',
                  style: TypographyScale.badge(tokens).copyWith(
                    color: tokens.secondaryText,
                    fontWeight: FontWeight.w400,
                    fontVariations:
                        TypographyScale.weightVariation(FontWeight.w400),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Semantics(
          container: true,
          header: true,
          child: headlineFocusNode != null
              ? Focus(
                  focusNode: headlineFocusNode,
                  skipTraversal: true,
                  child: headlineText,
                )
              : headlineText,
        ),
        const SizedBox(height: 10),
        Semantics(
          container: true,
          child: Text(
            story.whyItMatters,
            style: TypographyScale.bodyLayerOne(tokens),
          ),
        ),
        if (story.isAcceleratedApproval) ...<Widget>[
          const SizedBox(height: 10),
          Semantics(
            container: true,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: tokens.well,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: tokens.amber),
              ),
              child: Text(
                'Accelerated approval - confirmatory trial ongoing',
                semanticsLabel:
                    'Accelerated approval, confirmatory trial ongoing',
                style: TypographyScale.badge(tokens).copyWith(
                  color: tokens.amber,
                  fontSize: 13,
                ),
              ),
            ),
          ),
        ],
        if (story.hasCorrectionNote) ...<Widget>[
          const SizedBox(height: 10),
          Semantics(
            container: true,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: tokens.well,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: tokens.controlBorder),
              ),
              child: Text(
                'Correction: ${story.correctionNote!.trim()}',
                style: TypographyScale.bodyLayerTwo(tokens).copyWith(
                  fontSize: 15,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 10),
        Semantics(
          container: true,
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                'Source: ${story.resolvedSourceName}',
                style: TypographyScale.badge(tokens).copyWith(
                  color: tokens.secondaryText,
                  fontWeight: FontWeight.w400,
                  fontVariations:
                      TypographyScale.weightVariation(FontWeight.w400),
                ),
              ),
              if (formattedDate != null)
                Text(
                  '\u00B7 $formattedDate',
                  semanticsLabel: formattedDate,
                  style: TypographyScale.badge(tokens).copyWith(
                    color: tokens.secondaryText,
                    fontWeight: FontWeight.w400,
                    fontVariations:
                        TypographyScale.weightVariation(FontWeight.w400),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Layer 2 of a story card: soft hairline divider, plain-English breakdown,
/// borderless tinted study context and limits, optional offline Plain-English
/// Clinical Glossary well for matched terms, primary source link button,
/// and a discreet summary issue reporting link.
class LayerTwo extends StatelessWidget {
  const LayerTwo({
    super.key,
    required this.story,
    required this.onOpenSource,
    required this.onReportIssue,
    this.matchedTerms = const <GlossaryTerm>[],
  });

  final Story story;
  final VoidCallback onOpenSource;
  final VoidCallback onReportIssue;
  final List<GlossaryTerm> matchedTerms;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Divider(height: 1, thickness: 1, color: tokens.border),
        ),
        Text(
          story.layerTwoBody,
          style: TypographyScale.bodyLayerTwo(tokens),
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tokens.well,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            story.studyContext,
            style: TypographyScale.bodyLayerTwo(tokens),
          ),
        ),
        if (matchedTerms.isNotEmpty) ...<Widget>[
          const SizedBox(height: 12),
          PlainEnglishGlossaryDrawer(
            storyId: story.id,
            terms: matchedTerms,
          ),
        ],
        const SizedBox(height: 14),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
          child: OutlinedButton(
            onPressed: onOpenSource,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(56, 52),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              side: BorderSide(color: tokens.sage),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ).copyWith(
              side: CompanionTheme.focusAwareSide(tokens, tokens.sage),
              animationDuration: reduceMotion ? Duration.zero : null,
            ),
            child: Semantics(
              link: true,
              child: Text(
                story.primarySourceLabel,
                softWrap: true,
                textAlign: TextAlign.center,
                style: TypographyScale.uiLabel(tokens)
                    .copyWith(color: tokens.sage),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
          child: TextButton(
            onPressed: onReportIssue,
            style: TextButton.styleFrom(
              minimumSize: const Size(56, 52),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
              alignment: AlignmentDirectional.centerStart,
            ).copyWith(
              animationDuration: reduceMotion ? Duration.zero : null,
            ),
            child: Text(
              'Report an issue with this summary',
              softWrap: true,
              style: TypographyScale.uiLabel(tokens).copyWith(
                color: tokens.secondaryText,
                fontWeight: FontWeight.w500,
                fontVariations: TypographyScale.weightVariation(FontWeight.w500),
                decoration: TextDecoration.underline,
                decorationColor: tokens.secondaryText,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
