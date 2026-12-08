import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';
import '../../features/feed/story.dart';
import '../config/app_config.dart';

typedef UrlLauncherDelegate = Future<bool> Function(Uri uri, LaunchMode mode);

/// Validates and launches external HTTPS and mailto links with calm fallback.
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

  static Future<bool> open(
    BuildContext context,
    String rawUrl, {
    String? fallbackMessage,
    UrlLauncherDelegate? launcher,
  }) async {
    final uri = Uri.tryParse(rawUrl.trim());
    final isMailto = uri?.scheme.toLowerCase() == 'mailto';
    final effectiveFallback = fallbackMessage ??
        (isMailto
            ? 'No mail app found. You can write to ${AppConfig.editorialEmail}.'
            : 'Unable to open this link right now.');

    if (!isAllowedUri(uri)) {
      _showFallback(context, effectiveFallback);
      return false;
    }

    final mode = (isMailto || kIsWeb)
        ? LaunchMode.externalApplication
        : LaunchMode.inAppBrowserView;

    try {
      final launched = await (launcher ?? launchUrl)(uri!, mode: mode);
      if (!launched && context.mounted) {
        _showFallback(context, effectiveFallback);
      }
      return launched;
    } catch (_) {
      if (context.mounted) {
        _showFallback(context, effectiveFallback);
      }
      return false;
    }
  }

  static void _showFallback(BuildContext context, String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final tokens = context.tokens;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: tokens.well,
        behavior: SnackBarBehavior.floating,
        content: Text(
          message,
          style: TypographyScale.uiLabel(tokens)
              .copyWith(color: tokens.primaryText),
        ),
      ),
    );
  }
}
