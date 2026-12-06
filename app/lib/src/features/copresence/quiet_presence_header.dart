import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/typography_scale.dart';
import 'presence_service.dart';

final presenceLineProvider = FutureProvider<String>((ref) async {
  return const RealtimePresenceWrapper(MockPresenceService()).presenceLine();
});

/// Passive header. It holds the wordmark and the co-presence line only.
/// Zero interactive buttons live in the top 25 percent of the screen.
class QuietPresenceHeader extends ConsumerWidget {
  const QuietPresenceHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final line = ref.watch(presenceLineProvider).maybeWhen(
          data: (value) => value,
          orElse: () => AppConfig.quietCompanyLine,
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Chairside',
            style: TypographyScale.headline(tokens).copyWith(fontSize: 24),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                margin: const EdgeInsets.only(top: 10),
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: tokens.presence,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(line, style: TypographyScale.secondary(tokens)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
