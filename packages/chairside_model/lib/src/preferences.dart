/// The reader's on-device settings and feed filter.
library;

import 'enums.dart';
import 'palettes.dart';
import 'tokens.dart';

/// What the feed shows: everything, one cancer tag, or saved stories.
sealed class FeedFilter {
  const FeedFilter();

  /// Reads a stored filter. Unknown values give [AllCancerAdvances], so a
  /// reader is never left with an empty feed by a bad setting.
  factory FeedFilter.fromStorage(String? value) {
    if (value == SavedStories.storageKey) return const SavedStories();
    final tag = value == null ? null : CancerTag.fromWire(value);
    if (tag != null) return TagFilter(tag);
    return const AllCancerAdvances();
  }

  /// Every choice, in the order the Diagnosis filter shows them.
  static final List<FeedFilter> choices = List.unmodifiable([
    const AllCancerAdvances(),
    for (final tag in CancerTag.values) TagFilter(tag),
    const SavedStories(),
  ]);

  /// The label shown in the Diagnosis filter.
  String get label;

  /// The value stored on the device.
  String get storageValue;
}

/// Every story in the edition.
final class AllCancerAdvances extends FeedFilter {
  const AllCancerAdvances();

  static const String storageKey = 'all';

  @override
  String get label => 'All Cancer Advances';

  @override
  String get storageValue => storageKey;

  @override
  bool operator ==(Object other) => other is AllCancerAdvances;

  @override
  int get hashCode => storageKey.hashCode;
}

/// The reader's saved stories.
final class SavedStories extends FeedFilter {
  const SavedStories();

  static const String storageKey = 'saved';

  @override
  String get label => 'Saved';

  @override
  String get storageValue => storageKey;

  @override
  bool operator ==(Object other) => other is SavedStories;

  @override
  int get hashCode => storageKey.hashCode;
}

/// Stories with one cancer tag.
final class TagFilter extends FeedFilter {
  const TagFilter(this.tag);

  final CancerTag tag;

  @override
  String get label => tag.label;

  @override
  String get storageValue => tag.wire;

  @override
  bool operator ==(Object other) => other is TagFilter && other.tag == tag;

  @override
  int get hashCode => tag.hashCode;
}

/// The settings stored under `chairside.comfort.v1`.
final class ComfortSettings {
  const ComfortSettings({
    this.palette = PaletteBase.warmDark,
    this.scale = ComfortScale.standard,
    this.hand = ThumbHand.right,
    this.filter = const AllCancerAdvances(),
  });

  /// Reads stored settings. Missing or unknown values fall back to the
  /// defaults one by one, so a damaged setting never blocks reading.
  factory ComfortSettings.fromJson(Object? json) {
    final map = json is Map<String, Object?> ? json : const <String, Object?>{};
    String? text(String key) => switch (map[key]) {
      final String value => value,
      _ => null,
    };
    const defaults = ComfortSettings();
    return ComfortSettings(
      palette:
          PaletteBase.fromStorage(text('palette') ?? '') ?? defaults.palette,
      scale: ComfortScale.fromStorage(text('scale') ?? '') ?? defaults.scale,
      hand: ThumbHand.fromStorage(text('hand') ?? '') ?? defaults.hand,
      filter: FeedFilter.fromStorage(text('filter')),
    );
  }

  /// The storage key in `shared_preferences`.
  static const String storageKey = 'chairside.comfort.v1';

  final PaletteBase palette;
  final ComfortScale scale;
  final ThumbHand hand;
  final FeedFilter filter;

  ComfortSettings copyWith({
    PaletteBase? palette,
    ComfortScale? scale,
    ThumbHand? hand,
    FeedFilter? filter,
  }) => ComfortSettings(
    palette: palette ?? this.palette,
    scale: scale ?? this.scale,
    hand: hand ?? this.hand,
    filter: filter ?? this.filter,
  );

  Map<String, Object?> toJson() => {
    'palette': palette.storageValue,
    'scale': scale.name,
    'hand': hand.name,
    'filter': filter.storageValue,
  };

  @override
  bool operator ==(Object other) =>
      other is ComfortSettings &&
      other.palette == palette &&
      other.scale == scale &&
      other.hand == hand &&
      other.filter == filter;

  @override
  int get hashCode => Object.hash(palette, scale, hand, filter);
}
