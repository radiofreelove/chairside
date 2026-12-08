import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../design_system/adaptive_controls.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';
import '../../features/feed/story.dart';
import '../config/app_config.dart';

typedef UrlLauncherDelegate = Future<bool> Function(Uri uri, LaunchMode mode);
typedef CanLaunchUrlDelegate = Future<bool> Function(Uri uri);

/// Validates and launches external HTTPS and mailto links with a calm modal
/// copy fallback rendered above any active bottom sheet.
class SafeUrlLauncher {
  const SafeUrlLauncher._();

  static bool isAllowedUri(Uri? uri) {
    if (uri == null) return false;
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'https') {
      return uri.host.trim().isNotEmpty;
    }
    if (scheme == 'mailto') {
      return uri.path.trim().isNotEmpty;
    }
    return false;
  }

  static Uri buildIssueReportUri(Story story) {
    final subject = Uri.encodeComponent(
      'Chairside summary issue: ${story.headline}',
    );
    final body = Uri.encodeComponent(
      'Story ID: ${story.id}\n'
      'Source: ${story.resolvedSourceName}\n\n'
      'Please describe what looks inaccurate, unclear, or outdated:\n',
    );
    return Uri.parse(
      'mailto:${AppConfig.editorialEmail}?subject=$subject&body=$body',
    );
  }

  static Future<bool> _invokeLauncher(
    UrlLauncherDelegate? launcher,
    Uri uri,
    LaunchMode mode,
  ) {
    if (launcher != null) {
      return launcher(uri, mode);
    }
    return launchUrl(uri, mode: mode);
  }

  static Future<bool> open(
    BuildContext context,
    String rawUrl, {
    String? fallbackMessage,
    UrlLauncherDelegate? launcher,
    CanLaunchUrlDelegate? canLaunchCheck,
  }) async {
    final uri = Uri.tryParse(rawUrl.trim());
    final isMailto = uri?.scheme.toLowerCase() == 'mailto';
    final effectiveFallback = fallbackMessage ??
        (isMailto
            ? 'No mail app found. You can write to ${AppConfig.editorialEmail}.'
            : 'Unable to open this link right now.');
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;

    if (!isAllowedUri(uri)) {
      await _showFallbackDialog(
        context,
        message: effectiveFallback,
        isMailto: isMailto,
      );
      return false;
    }

    final validUri = uri!;
    final copyTarget =
        isMailto ? validUri.path.trim() : validUri.toString();

    if (isMailto || kIsWeb) {
      try {
        if (canLaunchCheck != null && !(await canLaunchCheck(validUri))) {
          if (context.mounted) {
            await _showFallbackDialog(
              context,
              message: effectiveFallback,
              copyTarget: copyTarget,
              isMailto: isMailto,
            );
          }
          return false;
        }
        final launched = await _invokeLauncher(
          launcher,
          validUri,
          LaunchMode.externalApplication,
        );
        if (!launched && context.mounted) {
          await _showFallbackDialog(
            context,
            message: effectiveFallback,
            copyTarget: copyTarget,
            isMailto: isMailto,
          );
        }
        return launched;
      } catch (_) {
        if (context.mounted) {
          await _showFallbackDialog(
            context,
            message: effectiveFallback,
            copyTarget: copyTarget,
            isMailto: isMailto,
          );
        }
        return false;
      }
    }

    // Verify in-app browser availability first; on iOS, SFSafariViewController
    // may return false on user early dismissal for a valid https:// URL without
    // indicating a launch failure.
    bool canUseInApp = true;
    try {
      if (canLaunchCheck != null) {
        canUseInApp = await canLaunchCheck(validUri);
      } else if (launcher == null) {
        canUseInApp = await supportsLaunchMode(LaunchMode.inAppBrowserView);
      }
    } catch (_) {
      canUseInApp = true;
    }

    if (canUseInApp) {
      try {
        final launched = await _invokeLauncher(
          launcher,
          validUri,
          LaunchMode.inAppBrowserView,
        );
        if (launched) return true;
        if (isIos) {
          return false;
        }
      } catch (_) {
        // Fall through to externalApplication on launch exception.
      }
    }

    try {
      final launched = await _invokeLauncher(
        launcher,
        validUri,
        LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        await _showFallbackDialog(
          context,
          message: effectiveFallback,
          copyTarget: copyTarget,
          isMailto: false,
        );
      }
      return launched;
    } catch (_) {
      if (context.mounted) {
        await _showFallbackDialog(
          context,
          message: effectiveFallback,
          copyTarget: copyTarget,
          isMailto: false,
        );
      }
      return false;
    }
  }

  static Future<void> _showFallbackDialog(
    BuildContext context, {
    required String message,
    String? copyTarget,
    required bool isMailto,
  }) async {
    if (!context.mounted) return;
    final navigator = Navigator.maybeOf(context, rootNavigator: true);
    if (navigator == null) return;
    final tokens = context.tokens;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    await showGeneralDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: true,
      barrierLabel: 'Close',
      barrierColor: Colors.black54,
      transitionDuration:
          reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
      pageBuilder: (dialogContext, _, __) {
        return _SafeUrlFallbackDialog(
          tokens: tokens,
          message: message,
          copyTarget: copyTarget,
          isMailto: isMailto,
        );
      },
    );
  }
}

class _SafeUrlFallbackDialog extends StatefulWidget {
  const _SafeUrlFallbackDialog({
    required this.tokens,
    required this.message,
    required this.copyTarget,
    required this.isMailto,
  });

  final CompanionTokens tokens;
  final String message;
  final String? copyTarget;
  final bool isMailto;

  @override
  State<_SafeUrlFallbackDialog> createState() => _SafeUrlFallbackDialogState();
}

class _SafeUrlFallbackDialogState extends State<_SafeUrlFallbackDialog> {
  bool _copied = false;

  Future<void> _copyTarget() async {
    final target = widget.copyTarget;
    if (target == null) return;
    await Clipboard.setData(ClipboardData(text: target));
    if (!mounted) return;
    AdaptiveHaptics.selection(context);
    setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final tokens = widget.tokens;
    final target = widget.copyTarget;
    final copyLabel = _copied
        ? (widget.isMailto ? 'Email copied' : 'Link copied')
        : (widget.isMailto ? 'Copy email' : 'Copy link');

    return SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Material(
              key: const ValueKey<String>('safe-url-fallback-dialog'),
              color: tokens.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: tokens.controlBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: AdaptiveScrollConfiguration(
                child: SingleChildScrollView(
                  physics: adaptiveScrollPhysics(context),
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Semantics(
                        header: true,
                        child: Text(
                          widget.isMailto ? 'Contact Chairside' : 'Open link',
                          style: TypographyScale.headline(tokens),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        widget.message,
                        style: TypographyScale.bodyLayerTwo(tokens),
                      ),
                      if (target != null && target.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: tokens.well,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: tokens.controlBorder),
                          ),
                          child: Text(
                            target,
                            softWrap: true,
                            style: TypographyScale.secondary(tokens).copyWith(
                              color: tokens.primaryText,
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: 52,
                            minWidth: 56,
                          ),
                          child: OutlinedButton(
                            onPressed: _copyTarget,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(56, 52),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              side: BorderSide(color: tokens.sage),
                              backgroundColor:
                                  _copied ? tokens.well : tokens.card,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: Text(
                              copyLabel,
                              softWrap: true,
                              textAlign: TextAlign.center,
                              style: TypographyScale.uiLabel(tokens).copyWith(
                                color: tokens.sage,
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: 52,
                          minWidth: 56,
                        ),
                        child: TextButton(
                          onPressed: () => Navigator.of(context).pop(),
                          style: TextButton.styleFrom(
                            minimumSize: const Size(56, 52),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                          ),
                          child: Text(
                            'Close',
                            style: TypographyScale.uiLabel(tokens).copyWith(
                              color: tokens.primaryText,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
