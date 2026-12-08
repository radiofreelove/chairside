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
          _ClinicalGlossaryWell(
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

class _ClinicalGlossaryWell extends StatefulWidget {
  const _ClinicalGlossaryWell({
    required this.storyId,
    required this.terms,
  });

  final String storyId;
  final List<GlossaryTerm> terms;

  @override
  State<_ClinicalGlossaryWell> createState() => _ClinicalGlossaryWellState();
}

class _ClinicalGlossaryWellState extends State<_ClinicalGlossaryWell> {
  bool _expanded = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final label = 'Plain-English terms in this study (${widget.terms.length})';
    final borderColor = _focused
        ? tokens.amber
        : (_expanded ? tokens.sage : tokens.controlBorder);

    return Container(
      key: ValueKey<String>('glossary-well-${widget.storyId}'),
      width: double.infinity,
      decoration: BoxDecoration(
        color: tokens.well,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: borderColor,
          width: _focused ? 2.5 : 1.0,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            container: true,
            button: true,
            expanded: _expanded,
            child: InkWell(
              key: ValueKey<String>('glossary-toggle-${widget.storyId}'),
              onFocusChange: (focused) {
                if (_focused != focused) {
                  setState(() => _focused = focused);
                }
              },
              onTap: () => setState(() => _expanded = !_expanded),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          label,
                          style: TypographyScale.uiLabel(tokens).copyWith(
                            color: _expanded ? tokens.sage : tokens.primaryText,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ExcludeSemantics(
                        child: _GlossaryChevronIcon(
                          color: _expanded ? tokens.sage : tokens.secondaryText,
                          pointUp: _expanded,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: Duration(milliseconds: reduceMotion ? 0 : 200),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _expanded
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Divider(
                        height: 1,
                        thickness: 1,
                        color: tokens.border,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            for (int i = 0; i < widget.terms.length; i++) ...<Widget>[
                              if (i > 0) const SizedBox(height: 12),
                              Semantics(
                                container: true,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      widget.terms[i].term,
                                      style: TypographyScale.uiLabel(tokens)
                                          .copyWith(color: tokens.sage),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      widget.terms[i].definition,
                                      style: TypographyScale.bodyLayerTwo(tokens)
                                          .copyWith(fontSize: 15.5),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _GlossaryChevronIcon extends StatelessWidget {
  const _GlossaryChevronIcon({required this.color, required this.pointUp});

  final Color color;
  final bool pointUp;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 12,
      height: 12,
      child: CustomPaint(
        painter: _GlossaryChevronPainter(color: color, pointUp: pointUp),
      ),
    );
  }
}

class _GlossaryChevronPainter extends CustomPainter {
  const _GlossaryChevronPainter({required this.color, required this.pointUp});

  final Color color;
  final bool pointUp;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path();
    if (pointUp) {
      path
        ..moveTo(size.width * 0.15, size.height * 0.68)
        ..lineTo(size.width * 0.50, size.height * 0.32)
        ..lineTo(size.width * 0.85, size.height * 0.68);
    } else {
      path
        ..moveTo(size.width * 0.15, size.height * 0.34)
        ..lineTo(size.width * 0.50, size.height * 0.70)
        ..lineTo(size.width * 0.85, size.height * 0.34);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_GlossaryChevronPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.pointUp != pointUp;
}
