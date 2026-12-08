import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/links/safe_url_launcher.dart';
import '../../design_system/adaptive_controls.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';

/// Legal, medical disclaimer, editorial methodology, and contact sheet.
class AboutSafetySheet extends ConsumerWidget {
  const AboutSafetySheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final effectiveScale = MediaQuery.textScalerOf(context).scale(1.0);
    final header = AdaptiveSheetHeader(
      title: 'About, safety & editorial standards',
      onDone: () => Navigator.of(context).pop(),
    );

    final bodyContent = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            'Medical safety',
            style: TypographyScale.uiLabel(tokens),
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: tokens.well,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: tokens.controlBorder),
          ),
          child: Text(
            AppConfig.medicalDisclaimerVerbatim,
            style: TypographyScale.bodyLayerTwo(tokens),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          AppConfig.clinicianGuidance,
          style: TypographyScale.bodyLayerTwo(tokens),
        ),
        const SizedBox(height: 20),
        Semantics(
          header: true,
          child: Text(
            'Editorial & AI methodology',
            style: TypographyScale.uiLabel(tokens),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Every summary is grounded in primary peer-reviewed journals or U.S. FDA oncology notices and reviewed by a human science editor before publication. Automated drafting tools are used strictly on public scientific sources during editorial preparation. Chairside collects zero personal or diagnosis data and sends zero user data to AI.',
          style: TypographyScale.bodyLayerTwo(tokens),
        ),
        const SizedBox(height: 20),
        Semantics(
          header: true,
          child: Text(
            'Masthead & contact',
            style: TypographyScale.uiLabel(tokens),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${AppConfig.editorialMasthead} \u00B7 Version ${AppConfig.appVersion}',
          style: TypographyScale.secondary(tokens),
        ),
        const SizedBox(height: 14),
        _SheetLinkButton(
          label: 'Privacy policy',
          onPressed: () => SafeUrlLauncher.open(
            context,
            AppConfig.privacyPolicyUrl,
          ),
        ),
        const SizedBox(height: 10),
        _SheetLinkButton(
          label: 'Editorial standards',
          onPressed: () => SafeUrlLauncher.open(
            context,
            AppConfig.editorialStandardsUrl,
          ),
        ),
        const SizedBox(height: 10),
        _SheetLinkButton(
          label: 'Contact ${AppConfig.editorialEmail}',
          onPressed: () => SafeUrlLauncher.open(
            context,
            'mailto:${AppConfig.editorialEmail}',
            fallbackMessage:
                'No mail app found. You can write to ${AppConfig.editorialEmail}.',
          ),
        ),
      ],
    );

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: screenHeight > 0 ? screenHeight * 0.85 : double.infinity,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: effectiveScale > 1.5
              ? AdaptiveScrollConfiguration(
                  child: SingleChildScrollView(
                    physics: adaptiveScrollPhysics(context),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        header,
                        const SizedBox(height: 16),
                        bodyContent,
                      ],
                    ),
                  ),
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    header,
                    const SizedBox(height: 16),
                    Flexible(
                      child: AdaptiveScrollConfiguration(
                        child: SingleChildScrollView(
                          physics: adaptiveScrollPhysics(context),
                          child: bodyContent,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _SheetLinkButton extends StatelessWidget {
  const _SheetLinkButton({
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52, minWidth: 56),
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(56, 52),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          side: BorderSide(color: tokens.controlBorder),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Text(
          label,
          softWrap: true,
          textAlign: TextAlign.center,
          style: TypographyScale.uiLabel(tokens).copyWith(color: tokens.sage),
        ),
      ),
    );
  }
}
