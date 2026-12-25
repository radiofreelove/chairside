import 'dart:convert';
import 'dart:typed_data';

import 'package:collection/collection.dart';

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
  /// Starts a script from pre-signed [envelopes] and decoded [trustedKeys].
  ReaderScript({
    required this.envelopes,
    required Map<String, Uint8List> trustedKeys,
    ReaderState state = const ReaderState(),
    Iterable<Map<String, Object?>> initialSteps = const [],
  }) : _machine = ReaderStateMachine(trustedKeys: trustedKeys, state: state) {
    steps.addAll(initialSteps);
  }

  final ReaderStateMachine _machine;

  /// The signed files, by name.
  final Map<String, Object?> envelopes;

  /// The steps so far.
  final steps = <Map<String, Object?>>[];

  /// The current state of the underlying reader state machine.
  ReaderState get state => _machine.state;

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
  void save(String story, {required String on, RemovalOrigin? origin}) {
    steps.add({
      'do': 'save',
      'story': story,
      'on': on,
      'origin': ?origin?.wire,
    });
    _machine.toggleSave(
      story,
      on: CalendarDate.parse(on),
      origin: origin ?? RemovalOrigin.story,
    );
  }

  /// Restores the most recently removed saved story.
  void undoRemove() {
    steps.add({'do': 'undo_remove'});
    _machine.undoRemove();
  }

  /// Clears the in-memory undo record, optionally scoped to [origin].
  void clearLastRemoved({RemovalOrigin? origin}) {
    steps.add({'do': 'clear_last_removed', 'origin': ?origin?.wire});
    _machine.clearLastRemoved(origin: origin);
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
