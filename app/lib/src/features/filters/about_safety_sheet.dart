import 'package:flutter/foundation.dart'
    show LicenseEntry, LicenseParagraph, LicenseRegistry;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/app_config.dart';
import '../../core/licenses/font_licenses.dart';
import '../../core/links/safe_url_launcher.dart';
import '../../design_system/adaptive_controls.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';

/// Legal, medical disclaimer, editorial methodology, and contact sheet.
class AboutSafetySheet extends ConsumerWidget {
  const AboutSafetySheet({super.key, this.urlLauncher});

  @visibleForTesting
  final UrlLauncherDelegate? urlLauncher;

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
            launcher: urlLauncher,
          ),
        ),
        const SizedBox(height: 10),
        _SheetLinkButton(
          label: 'Editorial standards',
          onPressed: () => SafeUrlLauncher.open(
            context,
            AppConfig.editorialStandardsUrl,
            launcher: urlLauncher,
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
            launcher: urlLauncher,
          ),
        ),
        const SizedBox(height: 10),
        _SheetLinkButton(
          label: 'Open-source & font licenses',
          onPressed: () => showLicensesSheet(context),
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

/// Presents the calm Warm Dark / Warm Paper in-app font & OSS license reader.
Future<void> showLicensesSheet(BuildContext context) {
  return showAdaptiveSheet<void>(
    context: context,
    builder: (context) => const LicensesSheet(),
  );
}

class LicensesSheet extends StatefulWidget {
  const LicensesSheet({super.key});

  @override
  State<LicensesSheet> createState() => _LicensesSheetState();
}

class _LicenseBucket {
  _LicenseBucket(this.title, {required this.isBundledFonts});

  final String title;
  final bool isBundledFonts;
  final List<String> paragraphs = <String>[];
}

class _LicensesSheetState extends State<LicensesSheet> {
  List<_LicenseBucket>? _buckets;
  final Set<String> _expandedTitles = <String>{};

  @override
  void initState() {
    super.initState();
    registerBundledFontLicenses();
    _loadLicenses();
  }

  Future<void> _loadLicenses() async {
    final grouped = <String, _LicenseBucket>{};
    await for (final LicenseEntry entry in LicenseRegistry.licenses) {
      final packages = entry.packages.toList()..sort();
      final title = packages.isEmpty ? 'Other notices' : packages.join(', ');
      final isBundledFonts = packages.contains('Source Serif 4') ||
          packages.contains('Atkinson Hyperlegible Next') ||
          packages.contains('Atkinson Hyperlegible Mono');
      final bucket = grouped.putIfAbsent(
        title,
        () => _LicenseBucket(title, isBundledFonts: isBundledFonts),
      );
      for (final LicenseParagraph p in entry.paragraphs) {
        final text = p.text.trim();
        if (text.isNotEmpty) {
          bucket.paragraphs.add(text);
        }
      }
    }

    final list = grouped.values.toList()
      ..sort((a, b) {
        if (a.isBundledFonts != b.isBundledFonts) {
          return a.isBundledFonts ? -1 : 1;
        }
        return a.title.toLowerCase().compareTo(b.title.toLowerCase());
      });

    if (!mounted) return;
    setState(() {
      _buckets = list;
      for (final b in list) {
        if (b.isBundledFonts) {
          _expandedTitles.add(b.title);
        }
      }
    });
  }

  void _toggle(String title) {
    setState(() {
      if (!_expandedTitles.remove(title)) {
        _expandedTitles.add(title);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final screenHeight = MediaQuery.sizeOf(context).height;
    final effectiveScale = MediaQuery.textScalerOf(context).scale(1.0);
    final header = AdaptiveSheetHeader(
      title: 'Open-source & font licenses',
      onDone: () => Navigator.of(context).pop(),
    );

    final buckets = _buckets;
    final sheetHeight = screenHeight > 0 ? screenHeight * 0.82 : 520.0;

    if (buckets == null) {
      return SafeArea(
        top: false,
        child: SizedBox(
          height: sheetHeight,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: AdaptiveScrollConfiguration(
              child: SingleChildScrollView(
                physics: adaptiveScrollPhysics(context),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    header,
                    const SizedBox(height: 24),
                    const AdaptiveLoadingIndicator(message: 'Loading notices'),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    final scrollHeader = effectiveScale > 1.5;
    final itemCount = buckets.length + (scrollHeader ? 1 : 0);

    final listView = AdaptiveScrollConfiguration(
      child: ListView.separated(
        physics: adaptiveScrollPhysics(context),
        itemCount: itemCount,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          if (scrollHeader && index == 0) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: header,
            );
          }
          final bucket = buckets[scrollHeader ? index - 1 : index];
          final expanded = _expandedTitles.contains(bucket.title);
          final titleText = Text(
            bucket.title,
            softWrap: true,
            style: TypographyScale.uiLabel(tokens).copyWith(
              color: expanded ? tokens.sage : tokens.primaryText,
            ),
          );
          final actionText = Text(
            expanded ? 'Hide' : 'Read',
            style: TypographyScale.secondary(tokens).copyWith(
              color: tokens.sage,
            ),
          );
          return Container(
            decoration: BoxDecoration(
              color: tokens.well,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: expanded ? tokens.sage : tokens.controlBorder,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Semantics(
                  container: true,
                  button: true,
                  expanded: expanded,
                  child: InkWell(
                    onTap: () => _toggle(bucket.title),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 52),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: scrollHeader
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  titleText,
                                  const SizedBox(height: 6),
                                  actionText,
                                ],
                              )
                            : Row(
                                children: <Widget>[
                                  Expanded(child: titleText),
                                  const SizedBox(width: 8),
                                  actionText,
                                ],
                              ),
                      ),
                    ),
                  ),
                ),
                if (expanded)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: Text(
                      bucket.paragraphs.join('\n\n'),
                      style: TypographyScale.secondary(tokens).copyWith(
                        color: tokens.primaryText,
                        fontSize: 14,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );

    return SafeArea(
      top: false,
      child: SizedBox(
        height: sheetHeight,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: scrollHeader
              ? listView
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    header,
                    const SizedBox(height: 16),
                    Expanded(child: listView),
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
