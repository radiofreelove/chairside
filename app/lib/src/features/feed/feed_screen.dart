import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../design_system/adaptive_controls.dart';
import '../../design_system/companion_tokens.dart';
import '../../design_system/ios_safe_frame.dart';
import '../copresence/quiet_presence_header.dart';
import '../filters/bottom_thumb_bar.dart';
import '../filters/comfort_preferences.dart';
import 'end_of_feed_card.dart';
import 'feed_notifier.dart';
import 'two_layer_story_card.dart';

export '../copresence/quiet_presence_header.dart';
export '../filters/bottom_thumb_bar.dart';
export '../filters/comfort_settings_sheet.dart';
export '../filters/diagnosis_filter_sheet.dart';
export 'end_of_feed_card.dart';
export 'quiet_nod_button.dart';
export 'two_layer_story_card.dart';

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
  bool _atEnd = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_handleScroll);
  }

  @override
  void dispose() {
    _controller.removeListener(_handleScroll);
    _controller.dispose();
    super.dispose();
  }

  void _handleScroll() {
    if (!_controller.hasClients) return;
    final pos = _controller.position;
    final nowAtEnd = pos.maxScrollExtent > 0 &&
        pos.pixels >= (pos.maxScrollExtent - 24);
    if (nowAtEnd != _atEnd) {
      setState(() => _atEnd = nowAtEnd);
    }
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

  void _backToTop() {
    if (!_controller.hasClients) return;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (reduceMotion) {
      _controller.jumpTo(0);
    } else {
      _controller.animateTo(
        0,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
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
          if (mounted && !_atEnd) {
            setState(() => _atEnd = true);
          }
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
                  ? const AdaptiveLoadingIndicator(
                      message: 'Loading your edition',
                    )
                  : Stack(
                      children: <Widget>[
                        AdaptiveScrollConfiguration(
                          child: SingleChildScrollView(
                            controller: _controller,
                            physics: adaptiveScrollPhysics(context),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Column(
                              children: <Widget>[
                                for (int i = 0; i < visible.length; i++)
                                  TwoLayerStoryCard(
                                    story: visible[i],
                                    expanded: feed.expandedId == visible[i].id,
                                    nodded:
                                        feed.noddedIds.contains(visible[i].id),
                                    index: i,
                                    total: visible.length,
                                  ),
                                const EndOfFeedCard(),
                              ],
                            ),
                          ),
                        ),
                        // Subtle 18dp top & bottom canvas fades soften scroll
                        // clipping so lines never slice harshly mid-glyph.
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          height: 18,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: <Color>[
                                    tokens.canvas,
                                    tokens.canvas.withValues(alpha: 0),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 0,
                          left: 0,
                          right: 0,
                          height: 18,
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.bottomCenter,
                                  end: Alignment.topCenter,
                                  colors: <Color>[
                                    tokens.canvas,
                                    tokens.canvas.withValues(alpha: 0),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
            BottomThumbBar(
              onNext: _nextCard,
              onBackToTop: _backToTop,
              atEnd: _atEnd,
            ),
          ],
        ),
      ),
    );
  }
}
