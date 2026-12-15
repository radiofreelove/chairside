import 'package:chairside_model/chairside_model.dart';
import 'package:test/test.dart';

void main() {
  group('FeedFilter', () {
    test('choices are All Cancer Advances, the 13 tags, then Saved', () {
      final labels = [for (final f in FeedFilter.choices) f.label];
      expect(labels, hasLength(15));
      expect(labels.first, 'All Cancer Advances');
      expect(labels.last, 'Saved');
      expect(labels.sublist(1, 14), [
        for (final tag in CancerTag.values) tag.label,
      ]);
    });

    test('every choice survives storage', () {
      for (final filter in FeedFilter.choices) {
        expect(FeedFilter.fromStorage(filter.storageValue), filter);
      }
    });

    test('an unknown or missing value shows everything', () {
      expect(FeedFilter.fromStorage(null), const AllCancerAdvances());
      expect(FeedFilter.fromStorage('GI'), const AllCancerAdvances());
      expect(FeedFilter.fromStorage(''), const AllCancerAdvances());
    });

    test('tag filters compare by tag', () {
      expect(const TagFilter(CancerTag.lung), const TagFilter(CancerTag.lung));
      expect(
        const TagFilter(CancerTag.lung),
        isNot(const TagFilter(CancerTag.breast)),
      );
      expect(
        const TagFilter(CancerTag.lung).hashCode,
        const TagFilter(CancerTag.lung).hashCode,
      );
    });
  });

  group('ComfortSettings', () {
    const custom = ComfortSettings(
      palette: PaletteBase.warmPaper,
      scale: ComfortScale.largest,
      hand: ThumbHand.left,
      filter: TagFilter(CancerTag.supportiveCare),
    );

    test('defaults to Warm Dark, standard text, right hand, everything', () {
      const settings = ComfortSettings();
      expect(settings.palette, PaletteBase.warmDark);
      expect(settings.scale, ComfortScale.standard);
      expect(settings.hand, ThumbHand.right);
      expect(settings.filter, const AllCancerAdvances());
      expect(ComfortSettings.storageKey, 'chairside.comfort.v1');
    });

    test('round-trips through JSON', () {
      expect(custom.toJson(), {
        'palette': 'warmPaper',
        'scale': 'largest',
        'hand': 'left',
        'filter': 'Supportive Care',
      });
      expect(ComfortSettings.fromJson(custom.toJson()), custom);
    });

    test('falls back field by field on damaged values', () {
      expect(
        ComfortSettings.fromJson({
          'palette': 'neon',
          'scale': 'largest',
          'hand': 7,
          'filter': 'nope',
        }),
        const ComfortSettings(scale: ComfortScale.largest),
      );
      expect(ComfortSettings.fromJson('not a map'), const ComfortSettings());
      expect(ComfortSettings.fromJson(null), const ComfortSettings());
    });

    test('copyWith changes only what it is given', () {
      final changed = custom.copyWith(hand: ThumbHand.right);
      expect(changed.hand, ThumbHand.right);
      expect(changed.palette, custom.palette);
      expect(changed.filter, custom.filter);
      expect(changed, isNot(custom));
      expect(custom.copyWith(), custom);
      expect(custom.copyWith().hashCode, custom.hashCode);
    });
  });
}
