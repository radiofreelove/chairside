import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/app_config.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/ios_safe_frame.dart';
import '../../design_system/typography_scale.dart';
import '../copresence/presence_service.dart';
import '../filters/comfort_preferences.dart';
import 'feed_notifier.dart';
import 'story.dart';
import 'story_card.dart';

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

/// Terminal card at the end of the finite feed.
class EndOfFeedCard extends StatelessWidget {
  const EndOfFeedCard({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      key: const ValueKey<String>('end-of-feed-card'),
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: tokens.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.border),
      ),
      child: Text(
        AppConfig.caughtUpMessage,
        style: TypographyScale.headline(tokens),
        textAlign: TextAlign.center,
      ),
    );
  }
}

/// Two-layer story card. The whole card surface is one tap target.
class TwoLayerStoryCard extends ConsumerWidget {
  const TwoLayerStoryCard({
    super.key,
    required this.story,
    required this.expanded,
    required this.nodded,
  });

  final Story story;
  final bool expanded;
  final bool nodded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      decoration: BoxDecoration(
        color: tokens.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tokens.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () =>
            ref.read(feedProvider.notifier).toggleExpanded(story.id),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              LayerOne(story: story),
              const SizedBox(height: 14),
              QuietNodButton(
                count: story.nodCount,
                nodded: nodded,
                onPressed: () =>
                    ref.read(feedProvider.notifier).sendNod(story.id),
              ),
              AnimatedSize(
                duration:
                    Duration(milliseconds: reduceMotion ? 0 : 220),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: expanded
                    ? LayerTwo(
                        story: story,
                        onOpenSource: () async {
                          final uri = Uri.parse(story.primarySourceUrl);
                          await launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          );
                        },
                      )
                    : const SizedBox(width: double.infinity),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Diagnosis filter sheet, anchored in the bottom thumb zone.
/// Builds a ChoiceChip in Chairside tokens. The Material default chip
/// palette carries a blue-gray cast, so every chip sets its colors here.
ChoiceChip comfortChip(
  CompanionTokens tokens, {
  required String label,
  required bool selected,
  required ValueChanged<bool> onSelected,
}) {
  return ChoiceChip(
    label: Text(label),
    selected: selected,
    onSelected: onSelected,
    backgroundColor: tokens.well,
    selectedColor: tokens.well,
    checkmarkColor: tokens.sage,
    side: BorderSide(color: selected ? tokens.sage : tokens.border),
    labelStyle: TypographyScale.uiLabel(tokens).copyWith(
      color: selected ? tokens.sage : tokens.primaryText,
    ),
  );
}

class DiagnosisFilterSheet extends ConsumerWidget {
  const DiagnosisFilterSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final selected = ref.watch(comfortPreferencesProvider).cancerTag;
    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('Diagnosis filter',
                  style: TypographyScale.headline(tokens)),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: <Widget>[
                  for (final tag in ComfortPreferences.cancerTags)
                    comfortChip(
                      tokens,
                      label: tag,
                      selected: selected == tag,
                      onSelected: (_) {
                        ref
                            .read(comfortPreferencesProvider.notifier)
                            .setCancerTag(tag);
                        Navigator.of(context).pop();
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}

/// Comfort settings sheet: palette, text size, and thumb alignment.
class ComfortSettingsSheet extends ConsumerWidget {
  const ComfortSettingsSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final prefs = ref.watch(comfortPreferencesProvider);
    final notifier = ref.read(comfortPreferencesProvider.notifier);
    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('Comfort settings',
                  style: TypographyScale.headline(tokens)),
              const SizedBox(height: 16),
              Text('Palette', style: TypographyScale.uiLabel(tokens)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                children: <Widget>[
                  comfortChip(
                    tokens,
                    label: 'Warm Dark',
                    selected: !prefs.paperMode,
                    onSelected: (_) => notifier.setPaperMode(false),
                  ),
                  comfortChip(
                    tokens,
                    label: 'Warm Paper',
                    selected: prefs.paperMode,
                    onSelected: (_) => notifier.setPaperMode(true),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Text size', style: TypographyScale.uiLabel(tokens)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                children: <Widget>[
                  for (final scale in <double>[1.0, 1.2, 1.4])
                    comfortChip(
                      tokens,
                      label: '${scale.toStringAsFixed(1)}x',
                      selected: prefs.textScale == scale,
                      onSelected: (_) => notifier.setTextScale(scale),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text('Thumb bar side', style: TypographyScale.uiLabel(tokens)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 10,
                children: <Widget>[
                  comfortChip(
                    tokens,
                    label: 'Left hand',
                    selected: prefs.thumbAlignment == ThumbAlignment.left,
                    onSelected: (_) =>
                        notifier.setThumbAlignment(ThumbAlignment.left),
                  ),
                  comfortChip(
                    tokens,
                    label: 'Right hand',
                    selected: prefs.thumbAlignment == ThumbAlignment.right,
                    onSelected: (_) =>
                        notifier.setThumbAlignment(ThumbAlignment.right),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}

/// The 72dp bottom thumb bar. Every target measures at least 56 by 56dp.
class BottomThumbBar extends ConsumerWidget {
  const BottomThumbBar({super.key, required this.onNext});

  final VoidCallback onNext;

  static const double barHeight = 72;
  static const double minTarget = 56;

  Widget _barButton(
    BuildContext context, {
    required String label,
    required VoidCallback onPressed,
  }) {
    final tokens = context.tokens;
    return ConstrainedBox(
      constraints:
          const BoxConstraints(minWidth: minTarget, minHeight: minTarget),
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          minimumSize: const Size(minTarget, minTarget),
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
        child: Text(
          label,
          style: TypographyScale.uiLabel(tokens)
              .copyWith(color: tokens.sage, fontSize: 14),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = context.tokens;
    final leftHanded =
        ref.watch(comfortPreferencesProvider).thumbAlignment ==
            ThumbAlignment.left;
    final buttons = <Widget>[
      _barButton(
        context,
        label: 'Filter',
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          backgroundColor: tokens.card,
          builder: (_) => const DiagnosisFilterSheet(),
        ),
      ),
      _barButton(
        context,
        label: 'Comfort',
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          backgroundColor: tokens.card,
          builder: (_) => const ComfortSettingsSheet(),
        ),
      ),
      _barButton(context, label: 'Next card', onPressed: onNext),
    ];
    return Container(
      height: barHeight,
      decoration: BoxDecoration(
        color: tokens.card,
        border: Border(top: BorderSide(color: tokens.border)),
      ),
      child: Row(
        children: <Widget>[
          // Left-hand mode mirrors the bar so Next card sits under the
          // left thumb.
          for (final button
              in (leftHanded ? buttons.reversed.toList() : buttons))
            Expanded(child: button),
        ],
      ),
    );
  }
}

/// The finite feed screen.
class FeedScreen extends ConsumerStatefulWidget {
  const FeedScreen({super.key, this.scrollToEnd = false});

  final bool scrollToEnd;

  @override
  ConsumerState<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends ConsumerState<FeedScreen> {
  final ScrollController _controller = ScrollController();
  bool _didScrollToEnd = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _nextCard() {
    if (!_controller.hasClients) return;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final target = (_controller.offset + 420).clamp(
      0.0,
      _controller.position.maxScrollExtent,
    );
    if (reduceMotion) {
      _controller.jumpTo(target);
    } else {
      _controller.animateTo(
        target,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final feed = ref.watch(feedProvider);
    final tag = ref.watch(comfortPreferencesProvider).cancerTag;
    final visible = tag == 'All Cancer Advances'
        ? feed.stories
        : feed.stories.where((s) => s.cancerTag == tag).toList();

    if (widget.scrollToEnd && !_didScrollToEnd && visible.isNotEmpty) {
      _didScrollToEnd = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_controller.hasClients) {
          _controller.jumpTo(_controller.position.maxScrollExtent);
        }
      });
    }

    return Scaffold(
      backgroundColor: tokens.canvas,
      body: IosSafeFrame(
        child: Column(
          children: <Widget>[
            const QuietPresenceHeader(),
            Expanded(
              child: feed.loading
                  ? Center(
                      child: Text('Loading your edition',
                          style: TypographyScale.secondary(tokens)),
                    )
                  : SingleChildScrollView(
                      controller: _controller,
                      child: Column(
                        children: <Widget>[
                        for (final story in visible)
                          TwoLayerStoryCard(
                            story: story,
                            expanded: feed.expandedId == story.id,
                            nodded: feed.noddedIds.contains(story.id),
                          ),
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: EndOfFeedCard(),
                        ),
                        ],
                      ),
                    ),
            ),
            BottomThumbBar(onNext: _nextCard),
          ],
        ),
      ),
    );
  }
}
