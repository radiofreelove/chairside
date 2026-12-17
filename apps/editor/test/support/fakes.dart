// Fakes for the Editor's tests: a desk in memory that records each call,
// and a sign-in backend driven by the test.

import 'dart:async';

import 'package:chairside_editor/src/app.dart';
import 'package:chairside_editor/src/auth/auth.dart';
import 'package:chairside_editor/src/config.dart';
import 'package:chairside_editor/src/desk/desk.dart';
import 'package:chairside_editor/src/desk/models.dart';
import 'package:chairside_editor/src/ui/scope.dart';
import 'package:chairside_editor/src/ui/theme.dart';
import 'package:chairside_model/chairside_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// One recorded desk call.
typedef DeskCall = ({String name, List<Object?> args});

final class FakeDesk implements EditorDesk {
  FakeDesk({
    List<DraftDetail> drafts = const [],
    this.editionRows = const [],
    HealthReport? healthReport,
  }) : healthReport =
           healthReport ??
           const HealthReport(runs: [], sources: [], spendMicros: 0) {
    for (final d in drafts) {
      this.drafts[d.id] = d;
    }
  }

  final Map<String, DraftDetail> drafts = {};
  List<EditionRow> editionRows;
  HealthReport healthReport;
  final List<DeskCall> calls = [];

  /// When set, the next change throws this instead of succeeding.
  DeskException? refuseNext;

  /// When set, the next change throws this unexpected error instead.
  Object? throwNext;

  /// When set, reading the queue throws this.
  DeskException? refuseQueue;

  Future<void> _change(String name, List<Object?> args) async {
    calls.add((name: name, args: args));
    final error = throwNext;
    if (error != null) {
      throwNext = null;
      throw error;
    }
    final refusal = refuseNext;
    if (refusal != null) {
      refuseNext = null;
      throw refusal;
    }
  }

  List<DraftSummary> _where(bool Function(DraftSummary) keep) => [
    for (final d in drafts.values)
      if (keep(d.summary)) d.summary,
  ];

  @override
  Future<List<DraftSummary>> queue() async {
    if (refuseQueue case final refusal?) throw refusal;
    return _queue();
  }

  List<DraftSummary> _queue() => _where(
    (s) =>
        s.status == EditorialStatus.needsReview ||
        s.status == EditorialStatus.held,
  );

  @override
  Future<ReviewBundle> review(String draftId) async {
    final draft = drafts[draftId];
    if (draft == null) {
      throw const DeskException(DeskFailure.notFound, 'No such draft');
    }
    final versions = [
      for (final d in drafts.values)
        if (d.summary.candidateId == draft.summary.candidateId)
          DraftVersion(id: d.id, version: d.summary.version, status: d.status),
    ]..sort((a, b) => a.version.compareTo(b.version));
    return ReviewBundle(draft: draft, decisions: const [], versions: versions);
  }

  @override
  Future<void> transition(
    String draftId,
    RowVersion expected,
    DraftAction action, {
    String? reason,
  }) => _change('transition', [draftId, expected.value, action, reason]);

  @override
  Future<void> rate(String draftId, int rating, {String? notes}) =>
      _change('rate', [draftId, rating, notes]);

  @override
  Future<void> edit(
    String draftId,
    RowVersion expected,
    DraftEdit text,
    Map<String, Object?> check,
  ) => _change('edit', [draftId, expected.value, text, check]);

  @override
  Future<void> requestRedraft(
    String draftId,
    RowVersion expected,
    String note,
  ) => _change('redraft', [draftId, expected.value, note]);

  @override
  Future<void> correct(
    String draftId,
    RowVersion expected,
    String note, {
    DraftEdit? text,
    Map<String, Object?>? check,
  }) => _change('correct', [draftId, expected.value, note, text, check]);

  @override
  Future<List<DraftSummary>> approved() async => _where(
    (s) =>
        s.status == EditorialStatus.approved &&
        s.retraction == RetractionStatus.clear,
  );

  @override
  Future<List<DraftSummary>> published() async => _where(
    (s) =>
        s.status == EditorialStatus.published ||
        s.status == EditorialStatus.archived,
  );

  @override
  Future<List<DraftSummary>> storiesById(Iterable<String> ids) async => [
    for (final id in ids)
      if (drafts[id] case final d?) d.summary,
  ];

  @override
  Future<List<EditionRow>> editions() async => editionRows;

  @override
  Future<void> queueEdition(CalendarDate date, List<String> storyIds) =>
      _change('queueEdition', [date, storyIds]);

  @override
  Future<void> cancelEdition(CalendarDate date) =>
      _change('cancelEdition', [date]);

  @override
  Future<HealthReport> health() async => healthReport;
}

final class FakeAuthBackend implements AuthBackend {
  FakeAuthBackend({
    this.editor = true,
    this.factorId,
    this.restoredSession = false,
  });

  bool editor;

  /// The verified authenticator, or null when none is set up.
  String? factorId;
  bool restoredSession;

  final calls = <String>[];
  final _ended = StreamController<void>.broadcast();
  bool _session = false;
  bool _secondFactor = false;

  /// The Editor was opened from a sign-in link that works.
  bool openedFromLink = false;

  /// The Editor was opened from a sign-in link that carries this error.
  String? linkError;

  /// Makes the next authenticator code fail.
  bool rejectNextAuthenticatorCode = false;

  /// Makes the next verifiedAuthenticator call fail with a transient error.
  bool failNextAuthenticator = false;

  /// Makes the next isEditor call fail with a transient error.
  bool failNextIsEditor = false;

  void endSession() {
    _session = false;
    _secondFactor = false;
    _ended.add(null);
  }

  @override
  String? get email => _session ? 'editor@example.org' : null;

  @override
  bool get hasSession => _session;

  @override
  bool get hasSecondFactor => _secondFactor;

  @override
  Stream<void> get sessionEnded => _ended.stream;

  @override
  Future<void> restore() async {
    calls.add('restore');
    if (restoredSession) {
      _session = true;
      _secondFactor = true;
    }
  }

  @override
  Future<void> sendSignInLink(String email) async => calls.add('send $email');

  @override
  Future<bool> completeSignInLink() async {
    if (linkError case final error?) {
      calls.add('link');
      throw Exception(error);
    }
    if (!openedFromLink) return false;
    calls.add('link');
    _session = true;
    return true;
  }

  @override
  Future<String?> verifiedAuthenticator() async {
    if (failNextAuthenticator) {
      failNextAuthenticator = false;
      throw Exception('Network unavailable');
    }
    return factorId;
  }

  @override
  Future<TotpSetup> startAuthenticatorSetup() async {
    calls.add('setup');
    return const TotpSetup(
      factorId: 'new-factor',
      secret: 'JBSWY3DPEHPK3PXPJBSWY3DP',
      uri:
          'otpauth://totp/Chairside%20Editor:editor?secret=JBSWY3DPEHPK3PXP'
          '&issuer=Chairside%20Editor',
    );
  }

  @override
  Future<void> verifyAuthenticatorCode(String factorId, String code) async {
    calls.add('totp $factorId $code');
    if (rejectNextAuthenticatorCode) {
      rejectNextAuthenticatorCode = false;
      throw Exception('Invalid TOTP code entered');
    }
    _secondFactor = true;
    this.factorId ??= factorId;
  }

  @override
  Future<bool> isEditor() async {
    if (failNextIsEditor) {
      failNextIsEditor = false;
      throw Exception('Network unavailable');
    }
    return editor;
  }

  @override
  Future<void> signOut() async {
    calls.add('signOut');
    _session = false;
    _secondFactor = false;
  }
}

const testConfig = EditorConfig(
  supabaseUrl: 'https://example.supabase.co',
  publishableKey: 'sb_publishable_test',
);

/// Pumps the Editor, signed in, at a desktop size.
Future<AuthController> pumpSignedIn(WidgetTester tester, FakeDesk desk) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = AuthController(FakeAuthBackend(restoredSession: true));
  await auth.start();
  await tester.pumpWidget(
    EditorApp(config: testConfig, auth: auth, desk: desk),
  );
  await tester.pumpAndSettle();
  return auth;
}

/// Pumps one screen inside the Editor's theme and desk scope.
Future<void> pumpScreen(
  WidgetTester tester,
  FakeDesk desk,
  Widget screen, {
  AuthController? auth,
}) async {
  tester.view.physicalSize = const Size(1400, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final controller =
      auth ?? AuthController(FakeAuthBackend(restoredSession: true));
  if (auth == null) await controller.start();
  await tester.pumpWidget(
    DeskScope(
      desk: desk,
      auth: controller,
      config: testConfig,
      child: MaterialApp(
        theme: editorTheme(),
        home: Scaffold(body: screen),
      ),
    ),
  );
  await tester.pumpAndSettle();
}
