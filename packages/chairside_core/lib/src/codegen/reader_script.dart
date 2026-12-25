import 'dart:convert';

import 'package:collection/collection.dart';

import '../crypto/encoding.dart';
import '../design/design_tokens.dart';
import '../enums/wire_enums.dart';
import '../model/calendar_date.dart';
import '../reader/comparison.dart';
import '../reader/notices.dart';
import '../reader/reader_state.dart';
import '../reader/reader_state_machine.dart';
import '../reader/visit_prep.dart';
import 'sample_edition.dart';

/// Records what a reader does, step by step, and what the app then holds.
///
/// The Swift app replays [steps] and must end up with the same [expected]
/// values.
final class ReaderScript {
  ReaderScript._(this._machine, this.envelopes);

  /// Starts a script that can open the given editions, each signed with the
  /// test key.
  static Future<ReaderScript> open(
    Map<String, Object?> editions, {
    Map<String, Object?> start = const {},
  }) async => ReaderScript._(
    ReaderStateMachine(
      trustedKeys: {
        for (final MapEntry(key: id, value: key)
            in (await sampleTrustedKeys()).entries)
          id: decodeStrictBase64(key)!,
      },
      state: ReaderState.fromJson(start),
    ),
    {
      for (final MapEntry(key: name, value: edition) in editions.entries)
        name: await signedSample(edition),
    },
  );

  final ReaderStateMachine _machine;

  /// The signed files, by name.
  final Map<String, Object?> envelopes;

  /// The steps so far.
  final steps = <Map<String, Object?>>[];

  /// Downloads the edition called [name].
  Future<void> edition(String name) async {
    steps.add({'do': 'open', 'envelope': name});
    await _machine.verifyAndIngestEdition(
      utf8.encode(jsonEncode(envelopes[name])),
      now: sampleNow,
    );
  }

  /// Presses one topic.
  void topic(CancerTag topic) {
    steps.add({'do': 'topic', 'topic': topic.wire});
    _machine.toggleTopic(topic);
  }

  /// Clears the filter.
  void everything() {
    steps.add({'do': 'everything'});
    _machine.showEverything();
  }

  /// Shows saved stories.
  void savedOnly() {
    steps.add({'do': 'saved_only'});
    _machine.showSavedOnly();
  }

  /// Presses save.
  void save(String story, {required String on}) {
    steps.add({'do': 'save', 'story': story, 'on': on});
    _machine.toggleSave(story, on: CalendarDate.parse(on));
  }

  /// Restores the most recently removed saved story.
  void undoRemove() {
    steps.add({'do': 'undo_remove'});
    _machine.undoRemove();
  }

  /// Types a private question.
  void question(String story, String text) {
    steps.add({'do': 'question', 'story': story, 'text': text});
    _machine.updateQuestion(story, text);
  }

  /// Presses the quiet nod.
  void nod(String story) {
    steps.add({'do': 'nod', 'story': story});
    _machine.toggleNod(story);
  }

  /// Presses the quiet nod on many made-up stories.
  void nodNumbered(int from, int to) {
    steps.add({'do': 'nod_numbered', 'from': from, 'to': to});
    for (var i = from; i <= to; i++) {
      _machine.toggleNod('00000000-0000-4000-8000-${'$i'.padLeft(12, '0')}');
    }
  }

  /// Types a visit note.
  void visitNote(String text) {
    steps.add({'do': 'visit_note', 'text': text});
    _machine.updateVisitNote(text);
  }

  /// Changes a comfort choice.
  void comfort({String? look, String? textSize, String? thumbSide}) {
    steps.add({
      'do': 'comfort',
      'look': ?look,
      'text_size': ?textSize,
      'thumb_side': ?thumbSide,
    });
    _machine.updateComfort(
      look: ReaderLook.values.firstWhereOrNull((item) => item.wire == look),
      textSize: ComfortSize.values.firstWhereOrNull(
        (item) => item.wire == textSize,
      ),
      thumbSide: ThumbSide.values.firstWhereOrNull(
        (item) => item.wire == thumbSide,
      ),
    );
  }

  /// What the app shows and stores now.
  Map<String, Object?> expected({String? today, bool withState = true}) => {
    'visible': [for (final story in _machine.visibleStories) story.id],
    'notice': emptyNotice(
      _machine.state,
      request: EditionRequest.accepted,
      now: sampleNow,
    )?.name,
    'retracted_saved_notice': retractedSavedNotice(_machine.state)?.name,
    if (withState) 'state': _machine.state.toJson(),
    if (!withState) ...{
      'nod_count': _machine.state.nods.length,
      'oldest_nod': _machine.state.nods.first,
    },
    if (today != null) ...{
      'today': today,
      'visit_prep_is_empty': !hasExportableVisitPrep(_machine.state),
      'plain_text': formatVisitPrepPlainText(
        _machine.state,
        today: CalendarDate.parse(today),
      ),
      'print_html': formatVisitPrepPrintHtml(
        _machine.state,
        today: CalendarDate.parse(today),
      ),
    },
  };
}

/// The two sides of a comparison, or null.
Map<String, Object?>? comparisonJson(NumberComparison? comparison) {
  Map<String, Object?> side(ComparedNumber number) => {
    'value': number.value,
    'caption': number.caption,
    'share': number.share,
  };
  return comparison == null
      ? null
      : {'first': side(comparison.first), 'second': side(comparison.second)};
}
