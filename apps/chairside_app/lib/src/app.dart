import 'dart:async';
import 'dart:isolate';

import 'package:chairside_core/chairside_core.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';

import 'bridge/host_bridge.dart';
import 'data/local_store.dart';
import 'data/seed_data.dart';
import 'net/anonymous_edition_client.dart';
import 'pdf/visit_prep_pdf.dart';

/// Root universal iOS and iPadOS Flutter 3.50 application widget for Chairside.
final class ChairsideApp extends StatefulWidget {
  /// Creates the Chairside app backed by [hostBridge] and [seedBundle].
  const ChairsideApp({
    required this.hostBridge,
    required this.seedBundle,
    this.editionClient,
    this.autoFetchEdition = true,
    this.initialPillarIndex = 0,
    super.key,
  });

  /// Native Apple-framework bridge (or [FakeHostBridge] in Linux tests).
  final HostBridge hostBridge;

  /// Offline seed content bundle and adaptive palettes.
  final ChairsideSeedBundle seedBundle;

  /// Optional anonymous cookieless client for live signed editions and audio.
  final AnonymousEditionHttpClient? editionClient;

  /// Whether to fetch the latest signed edition automatically on launch.
  final bool autoFetchEdition;

  /// Initial active pillar index (`0=Today, 1=Lifelines, 2=Resets, 3=Prep`).
  final int initialPillarIndex;

  @override
  State<ChairsideApp> createState() => _ChairsideAppState();
}

enum _UtilitySheet { none, support, aboutComfort }

enum _PaletteMode {
  auto,
  daylight,
  evening,
  highContrast,
  highContrastLight,
  highContrastDark,
}

final class _ChairsideAppState extends State<ChairsideApp>
    with WidgetsBindingObserver {
  static const ChairsideStateMachine _sm = ChairsideStateMachine();
  static const double _radiusXs = 2;
  static const double _radiusSm = 4;
  static const double _radiusMd = 6;
  static const double _radiusPill = 999;
  static ByteData? _cachedPdfFontData;

  late ChairsideState _state;
  late int _pillarIndex;
  ChairsideLocalStore? _localStore;
  EditionPayload? _liveEdition;
  String? _cachedEditionEtag;
  DateTime? _lastAcceptedPublishedAt;
  DateTime? _lastEditionRefreshAt;
  late final List<ScrollController> _pillarScrollControllers;
  bool _hasVerifiedSignature = false;
  bool _isHydrating = true;
  bool _refreshingEdition = false;
  bool _editionLoadFailed = false;
  bool _isExportingPdf = false;
  String? _editionStatus;
  String? _externalLinkUrl;
  String? _externalLinkNotice;
  String? _storageNotice;
  final Map<String, ResearchStory> _savedStoriesById = {};
  String? _dialFallbackNumber;

  _UtilitySheet _sheet = _UtilitySheet.none;
  _PaletteMode _paletteMode = _PaletteMode.auto;
  String _lifelineCategory = 'all';
  int _selectedResetIndex = 0;
  int _stillUsIndex = 0;
  final Set<String> _expandedStoryIds = {};
  final Set<String> _copiedScriptIds = {};
  String? _copiedNoticeScriptId;
  final Set<int> _checkedQuestionIndices = {};
  final Set<String> _cachedAudioUrls = {};

  final TextEditingController _questionController = TextEditingController();
  final TextEditingController _visitNotesController = TextEditingController();
  final TextEditingController _medsController = TextEditingController();
  final TextEditingController _urgentOneController = TextEditingController();
  final TextEditingController _urgentTwoController = TextEditingController();
  final TextEditingController _delegateController = TextEditingController();
  final TextEditingController _leaveUndoneController = TextEditingController();
  final TextEditingController _nameTokenController = TextEditingController();
  final TextEditingController _partnerTokenController = TextEditingController();
  final TextEditingController _helperTokenController = TextEditingController();
  final TextEditingController _dayTokenController = TextEditingController();
  final TextEditingController _dialFallbackController = TextEditingController();

  String _medsAndLogistics = '';
  bool _voicePlaying = false;
  bool _voiceUsedAudioFile = false;
  bool _hapticEnabled = false;
  bool _pacerRunning = false;
  bool _silentPacerActive = false;
  String? _voiceStatus;
  String? _pdfStatus;
  Timer? _pacerTimer;
  Timer? _persistDebounce;
  final ValueNotifier<int> _pacerElapsedMs = ValueNotifier<int>(0);

  static const List<(String, String)> _lifelineCategories = [
    ('all', 'All'),
    ('house_and_meals', 'House & meals'),
    ('money_and_bills', 'Money & bills'),
    ('work_and_legal', 'Work & legal'),
    ('travel_and_flights', 'Travel'),
    ('resets_and_retreats', 'Retreats'),
    ('peer_low_pressure', 'Peer'),
    ('kids_at_home', 'Kids at home'),
  ];

  EditionVerifier get _verifier =>
      widget.editionClient?.verifier ??
      EditionVerifier(keySet: ChairsideSeedBundle.editionKeySet);

  List<ResearchStory> get _activeStories =>
      _liveEdition?.stories ?? widget.seedBundle.stories;

  List<PracticalDrop> get _activeDrops =>
      _liveEdition?.drops ?? widget.seedBundle.drops;

  List<LifelineProgram> get _activeLifelines =>
      (_liveEdition != null && _liveEdition!.lifelines.isNotEmpty)
      ? _liveEdition!.lifelines
      : widget.seedBundle.lifelines;

  List<GroundedReset> get _activeResets =>
      (_liveEdition != null && _liveEdition!.resets.isNotEmpty)
      ? _liveEdition!.resets
      : widget.seedBundle.resets;

  String? get _currentSelectedResetId {
    final resets = _activeResets;
    if (resets.isEmpty) return null;
    final idx = _selectedResetIndex < resets.length ? _selectedResetIndex : 0;
    return resets[idx].id;
  }

  List<CorrectionEntry> get _activeCorrections =>
      _liveEdition?.corrections ?? const [];

  List<ResearchStory> get _resolvedSavedStories {
    final activeById = <String, ResearchStory>{
      for (final s in _activeStories) s.id: s,
    };
    final out = <ResearchStory>[];
    for (final id in _state.savedStoryIds) {
      final saved = _savedStoriesById[id];
      final resolved = (saved != null && saved.retracted)
          ? saved
          : (activeById[id] ?? saved);
      if (resolved != null) {
        out.add(resolved);
      }
    }
    return out;
  }

  @override
  void initState() {
    super.initState();
    _pillarScrollControllers = List<ScrollController>.generate(
      4,
      (_) => ScrollController(),
    );
    WidgetsBinding.instance.addObserver(this);
    widget.hostBridge.setOnAudioFinished(_handleNativeAudioFinished);
    _pillarIndex = widget.initialPillarIndex;
    _state = ChairsideState(
      activeEditionStoryIds: widget.seedBundle.stories
          .map((s) => s.id)
          .toList(growable: false),
      retractedStoryIds: widget.seedBundle.stories
          .where((s) => s.retracted)
          .map((s) => s.id)
          .toSet(),
    );
    _syncTokenControllers();
    _syncTriageControllers();
    unawaited(_bootstrapLocalAndLive());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.editionClient != null) {
      final last = _lastEditionRefreshAt;
      if (last == null ||
          DateTime.now().difference(last) >= const Duration(minutes: 5)) {
        unawaited(_refreshEdition());
      }
    }
  }

  void _handleNativeAudioFinished() {
    if (!mounted) return;
    _pacerTimer?.cancel();
    _pacerTimer = null;
    if (_hapticEnabled) {
      unawaited(widget.hostBridge.hapticStop());
    }
    setState(() {
      _voicePlaying = false;
      _voiceUsedAudioFile = false;
      _hapticEnabled = false;
      _pacerRunning = false;
      _silentPacerActive = false;
      _voiceStatus = null;
    });
  }

  void _handleStoreWriteError(String operation, Object error) {
    if (!mounted) return;
    setState(() {
      _storageNotice = 'Local changes could not be saved on this device.';
    });
  }

  void _syncTokenControllers() {
    _nameTokenController.text = _state.tokenValues['Name'] ?? '';
    _partnerTokenController.text = _state.tokenValues['Partner'] ?? '';
    _helperTokenController.text = _state.tokenValues['Helper'] ?? '';
    _dayTokenController.text = _state.tokenValues['Day'] ?? 'Tuesday';
  }

  void _syncTriageControllers() {
    final urgent = _state.triage.urgentItems;
    _urgentOneController.text = urgent.isNotEmpty ? urgent[0] : '';
    _urgentTwoController.text = urgent.length > 1 ? urgent[1] : '';
    _delegateController.text = _state.triage.delegateItem;
    _leaveUndoneController.text = _state.triage.leaveUndoneItem;
  }

  void _updateTriageFromControllers() {
    final urgent = <String>[
      if (_urgentOneController.text.trim().isNotEmpty)
        _urgentOneController.text.trim(),
      if (_urgentTwoController.text.trim().isNotEmpty)
        _urgentTwoController.text.trim(),
    ];
    _state = _sm.updateTriage(
      _state,
      TwoThingsTriage(
        urgentItems: urgent,
        delegateItem: _delegateController.text.trim(),
        leaveUndoneItem: _leaveUndoneController.text.trim(),
      ),
    );
    _schedulePersistState();
  }

  Future<void> _bootstrapLocalAndLive() async {
    var didMutateSaved = false;
    ChairsideLocalStore? store;
    try {
      final paths = await widget.hostBridge.storagePaths();
      final support = paths['support'];
      final caches = paths['caches'];
      if (support != null &&
          support.isNotEmpty &&
          caches != null &&
          caches.isNotEmpty) {
        store = ChairsideLocalStore(
          supportDir: support,
          cachesDir: caches,
          onWriteError: _handleStoreWriteError,
        );
        _localStore = store;

        final saved = await store.loadState(_state);
        final cachedEdition = await store.loadCachedEdition(_verifier);
        final cachedEtag = cachedEdition != null
            ? await store.loadCachedEditionEtag()
            : null;
        if (!mounted) return;

        if (saved != null || cachedEdition != null) {
          setState(() {
            if (saved != null) {
              _state = saved.state;
              _checkedQuestionIndices
                ..clear()
                ..addAll(saved.checkedQuestionIndices);
              _savedStoriesById
                ..clear()
                ..addEntries(saved.savedStories.map((s) => MapEntry(s.id, s)));
              _medsAndLogistics = saved.medsAndLogistics;
              _paletteMode = _parsePaletteMode(saved.paletteMode);
              _lastAcceptedPublishedAt = saved.lastAcceptedPublishedAt;
              _visitNotesController.text = _state.visitNotes;
              _medsController.text = _medsAndLogistics;
              _syncTokenControllers();
              _syncTriageControllers();
            }
            if (cachedEdition != null) {
              _cachedEditionEtag = cachedEtag;
              didMutateSaved = _applyEdition(cachedEdition);
            }
          });
        }
      }
    } finally {
      if (mounted && _isHydrating) {
        setState(() => _isHydrating = false);
      }
    }

    if (didMutateSaved) {
      await _persistState();
    }
    if (store != null && mounted) {
      await _scanCachedAudio();
    }
    if (widget.editionClient != null && widget.autoFetchEdition && mounted) {
      await _refreshEdition();
    }
  }

  Future<void> _scanCachedAudio() async {
    final store = _localStore;
    if (store == null) return;
    final found = <String>{};
    for (final reset in _activeResets) {
      final audio = reset.audio;
      if (audio == null) continue;
      final path = await store.verifiedCachedAudioPath(
        asset: audio,
        verifier: _verifier,
      );
      if (path != null) found.add(audio.url);
    }
    if (mounted && found.isNotEmpty) {
      setState(() => _cachedAudioUrls.addAll(found));
    }
  }

  bool _applyEdition(EditionPayload payload) {
    _liveEdition = payload;
    _hasVerifiedSignature = true;
    final newer = payload.publishedAt.toUtc();
    if (_lastAcceptedPublishedAt == null ||
        newer.isAfter(_lastAcceptedPublishedAt!)) {
      _lastAcceptedPublishedAt = newer;
    }
    var didMutateSaved = false;
    final retractedNotes = <String, String>{};
    for (final c in payload.corrections) {
      if (c.actionKind == 'retract-story' || c.actionKind == 'retract-item') {
        retractedNotes[c.targetId] = c.publicNote;
      }
    }
    // Keep snapshots of older bookmarked stories while refreshing matching ones
    // (including retraction updates) when present in the new edition.
    for (final story in payload.stories) {
      if (story.retracted) {
        retractedNotes[story.id] =
            story.correctionNote ??
            retractedNotes[story.id] ??
            'Removed from active reading.';
      }
      if (_state.savedStoryIds.contains(story.id) ||
          _savedStoriesById.containsKey(story.id)) {
        final prev = _savedStoriesById[story.id];
        _savedStoriesById[story.id] = story;
        if (prev == null ||
            prev.retracted != story.retracted ||
            prev.correctionNote != story.correctionNote) {
          didMutateSaved = true;
        }
      }
    }
    for (final entry in retractedNotes.entries) {
      final storyId = entry.key;
      final note = entry.value;
      final existing = _savedStoriesById[storyId];
      if (existing != null &&
          (!existing.retracted || existing.correctionNote != note)) {
        _savedStoriesById[storyId] = ResearchStory(
          id: existing.id,
          badge: existing.badge,
          headline: existing.headline,
          whyItMatters: note,
          evidenceStage: existing.evidenceStage,
          takeaways: const [],
          howItWorks: '',
          whatsMissing: '',
          sourceUrl: existing.sourceUrl,
          sourceCredit: existing.sourceCredit,
          glossary: const [],
          topicTags: existing.topicTags,
          supportiveCare: existing.supportiveCare,
          caregiverRelevant: existing.caregiverRelevant,
          retracted: true,
          correctionNote: note,
          publishedDate: existing.publishedDate,
        );
        didMutateSaved = true;
      }
    }
    final retractedIds = <String>{
      ...payload.stories.where((s) => s.retracted).map((s) => s.id),
      ...retractedNotes.keys,
    };
    _state = _state.copyWith(
      activeEditionStoryIds: payload.stories
          .map((s) => s.id)
          .toList(growable: false),
      retractedStoryIds: retractedIds,
    );
    return didMutateSaved;
  }

  Future<void> _refreshEdition() async {
    final client = widget.editionClient;
    if (client == null || _refreshingEdition) return;
    _lastEditionRefreshAt = DateTime.now();
    setState(() {
      _refreshingEdition = true;
      _editionLoadFailed = false;
      _editionStatus = 'Checking signed edition...';
    });
    try {
      final result = await client.fetchLatestEditionIfModified(
        ifNoneMatch: _liveEdition != null ? _cachedEditionEtag : null,
        lastAcceptedPublishedAt: _lastAcceptedPublishedAt,
      );
      if (!mounted) return;
      if (result.isNotModified && _liveEdition != null) {
        final nextEtag = result.etag ?? _cachedEditionEtag;
        setState(() {
          _cachedEditionEtag = nextEtag;
          _refreshingEdition = false;
          _editionLoadFailed = false;
          _editionStatus =
              'Verified edition ${_editionDateFor(_liveEdition!)} (up to date).';
        });
        return;
      }
      final payload = result.payload!;
      final rawBytes = result.rawBytes!;
      setState(() {
        _cachedEditionEtag = result.etag;
        _applyEdition(payload);
        _refreshingEdition = false;
        _editionLoadFailed = false;
        _editionStatus = 'Verified edition ${_editionDateFor(payload)}.';
      });
      await _localStore?.saveCachedEditionBytes(rawBytes, etag: result.etag);
      await _persistState();
      await _scanCachedAudio();
    } on EditionVerificationException {
      if (!mounted) return;
      setState(() {
        _refreshingEdition = false;
        _editionLoadFailed = true;
        _editionStatus = _liveEdition != null
            ? 'Could not verify the newest edition. Showing cached edition ${_editionDateFor(_liveEdition!)}.'
            : 'Could not verify the latest edition. Showing built-in field guide.';
      });
    } on TimeoutException {
      if (!mounted) return;
      setState(() {
        _refreshingEdition = false;
        _editionLoadFailed = true;
        _editionStatus = _liveEdition != null
            ? 'Connection timed out. Showing verified cached edition ${_editionDateFor(_liveEdition!)}.'
            : 'Connection timed out. Showing built-in field guide.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _refreshingEdition = false;
        _editionLoadFailed = true;
        _editionStatus = _liveEdition != null
            ? 'Offline: showing verified cached edition ${_editionDateFor(_liveEdition!)}.'
            : 'Offline: showing built-in field guide.';
      });
    }
  }

  void _schedulePersistState() {
    _persistDebounce?.cancel();
    _persistDebounce = Timer(const Duration(milliseconds: 250), () {
      unawaited(_persistState());
    });
  }

  Future<void> _persistState() async {
    _persistDebounce?.cancel();
    _persistDebounce = null;
    final store = _localStore;
    if (store == null) return;
    final ok = await store.saveState(
      PersistedChairsideSnapshot(
        state: _state,
        checkedQuestionIndices: Set<int>.of(_checkedQuestionIndices),
        medsAndLogistics: _medsAndLogistics,
        paletteMode: _paletteMode.name,
        lastAcceptedPublishedAt: _lastAcceptedPublishedAt,
        savedStories: _resolvedSavedStories,
      ),
    );
    if (ok && mounted && _storageNotice != null) {
      setState(() => _storageNotice = null);
    }
  }

  void _toggleBookmarkStory(ResearchStory story) {
    setState(() {
      _state = _sm
          .toggleSavedStory(_state, story.id)
          .copyWith(focusedStoryId: story.id);
      if (_state.savedStoryIds.contains(story.id)) {
        _savedStoriesById[story.id] = story;
      } else {
        _savedStoriesById.remove(story.id);
      }
    });
    unawaited(_persistState());
  }

  void _focusStory(String storyId) {
    if (_state.focusedStoryId == storyId) return;
    setState(() => _state = _state.copyWith(focusedStoryId: storyId));
  }

  void _selectPillar(int nextIndex) {
    if (nextIndex == _pillarIndex) return;
    final leavingResets =
        _pillarIndex == 2 &&
        (_voicePlaying ||
            _hapticEnabled ||
            _pacerRunning ||
            _silentPacerActive);
    if (leavingResets) {
      unawaited(widget.hostBridge.audioStop());
      unawaited(widget.hostBridge.ttsStop());
      unawaited(widget.hostBridge.hapticStop());
    }
    setState(() {
      if (leavingResets) {
        _stopResetPlayback();
      }
      _pillarIndex = nextIndex;
    });
  }

  _PaletteMode _parsePaletteMode(String raw) {
    for (final mode in _PaletteMode.values) {
      if (mode.name == raw) return mode;
    }
    return _PaletteMode.auto;
  }

  int _effectiveResetSeconds(GroundedReset reset) =>
      reset.audio?.durationSeconds ?? reset.durationSeconds;

  void _syncPacerTimer(GroundedReset reset, bool reduceMotion) {
    final shouldTick =
        !reduceMotion && (_pacerRunning || _voicePlaying || _hapticEnabled);
    if (!shouldTick) {
      _pacerTimer?.cancel();
      _pacerTimer = null;
      return;
    }
    if (_pacerTimer != null) return;
    final totalMs = _effectiveResetSeconds(reset) * 1000;
    _pacerTimer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted) {
        _pacerTimer?.cancel();
        _pacerTimer = null;
        return;
      }
      final nextMs = _pacerElapsedMs.value + 100;
      if (nextMs >= totalMs) {
        _pacerElapsedMs.value = totalMs;
        _pacerTimer?.cancel();
        _pacerTimer = null;
        setState(() {
          _pacerRunning = false;
          _silentPacerActive = false;
        });
      } else {
        _pacerElapsedMs.value = nextMs;
      }
    });
  }

  void _stopResetPlayback({bool keepStatus = false}) {
    _pacerTimer?.cancel();
    _pacerTimer = null;
    _pacerElapsedMs.value = 0;
    _pacerRunning = false;
    _silentPacerActive = false;
    _voicePlaying = false;
    _voiceUsedAudioFile = false;
    _hapticEnabled = false;
    if (!keepStatus) _voiceStatus = null;
  }

  void _toggleSilentPacer(GroundedReset reset, bool reduceMotion) {
    final totalMs = _effectiveResetSeconds(reset) * 1000;
    if (_pacerRunning) {
      _pacerTimer?.cancel();
      _pacerTimer = null;
      setState(() {
        _pacerRunning = false;
        _silentPacerActive = false;
      });
      return;
    }
    if (_pacerElapsedMs.value >= totalMs) {
      _pacerElapsedMs.value = 0;
    }
    setState(() {
      _silentPacerActive = true;
      _pacerRunning = true;
    });
    _syncPacerTimer(reset, reduceMotion);
  }

  Future<void> _toggleResetVoice(GroundedReset reset, bool reduceMotion) async {
    if (_voicePlaying) {
      if (_voiceUsedAudioFile) {
        await widget.hostBridge.audioStop();
      } else {
        await widget.hostBridge.ttsStop();
      }
      if (!mounted) return;
      setState(() {
        _voicePlaying = false;
        _voiceUsedAudioFile = false;
        _voiceStatus = null;
        if (!_hapticEnabled && !_silentPacerActive) {
          _pacerRunning = false;
          _pacerElapsedMs.value = 0;
        }
      });
      _syncPacerTimer(reset, reduceMotion);
      return;
    }

    final requestedResetId = reset.id;
    var fellBackOffline = false;
    final audio = reset.audio;
    if (audio != null) {
      String? localPath;
      final store = _localStore;
      if (store != null) {
        localPath = await store.verifiedCachedAudioPath(
          asset: audio,
          verifier: _verifier,
        );
      }
      if (localPath == null && widget.editionClient != null) {
        if (mounted && _currentSelectedResetId == requestedResetId) {
          setState(() => _voiceStatus = 'Downloading verified audio...');
        }
        try {
          final bytes = await widget.editionClient!.fetchVerifiedAudio(
            url: audio.url,
            expectedSha256: audio.sha256,
          );
          if (store != null) {
            localPath = await store.saveVerifiedAudio(
              asset: audio,
              bytes: bytes,
            );
          }
          if (mounted) setState(() => _cachedAudioUrls.add(audio.url));
        } catch (_) {
          fellBackOffline = true;
        }
      } else if (localPath == null) {
        fellBackOffline = true;
      }
      if (!mounted || _currentSelectedResetId != requestedResetId) {
        return;
      }
      if (localPath != null) {
        final ok = await widget.hostBridge.audioPlay(
          path: localPath,
          title: reset.title,
        );
        if (!mounted || _currentSelectedResetId != requestedResetId) {
          if (ok) {
            unawaited(widget.hostBridge.audioStop());
          }
          return;
        }
        setState(() {
          _voicePlaying = ok;
          _voiceUsedAudioFile = ok;
          _voiceStatus = ok ? 'Playing verified audio.' : 'Muted for VoiceOver';
          if (ok) {
            _silentPacerActive = false;
            _pacerElapsedMs.value = 0;
            _pacerRunning = !reduceMotion;
          }
        });
        _syncPacerTimer(reset, reduceMotion);
        return;
      }
    }

    if (!mounted || _currentSelectedResetId != requestedResetId) {
      return;
    }
    final ok = await widget.hostBridge.ttsSpeak(reset.transcript);
    if (!mounted || _currentSelectedResetId != requestedResetId) {
      if (ok) {
        unawaited(widget.hostBridge.ttsStop());
      }
      return;
    }
    setState(() {
      _voicePlaying = ok;
      _voiceUsedAudioFile = false;
      _voiceStatus = ok
          ? (fellBackOffline
                ? 'Offline: reading transcript aloud.'
                : 'Reading transcript aloud.')
          : 'Muted for VoiceOver';
      if (ok) {
        _silentPacerActive = false;
        _pacerElapsedMs.value = 0;
        _pacerRunning = !reduceMotion;
      }
    });
    _syncPacerTimer(reset, reduceMotion);
  }

  Future<void> _toggleResetHaptic(
    GroundedReset reset,
    bool reduceMotion,
  ) async {
    final next = !_hapticEnabled;
    if (next) {
      final ok = await widget.hostBridge.hapticStart(
        pattern: reset.hapticPattern,
      );
      if (!mounted) return;
      final totalMs = _effectiveResetSeconds(reset) * 1000;
      setState(() {
        _hapticEnabled = ok;
        if (!ok) {
          _voiceStatus = 'Haptics unavailable with current device settings.';
        } else {
          if (_pacerElapsedMs.value >= totalMs) {
            _pacerElapsedMs.value = 0;
          }
          _pacerRunning = !reduceMotion;
        }
      });
    } else {
      await widget.hostBridge.hapticStop();
      if (!mounted) return;
      setState(() {
        _hapticEnabled = false;
        if (!_voicePlaying && !_silentPacerActive) {
          _pacerRunning = false;
        }
      });
    }
    _syncPacerTimer(reset, reduceMotion);
  }

  Future<void> _openExternal(String url) async {
    final ok = await widget.hostBridge.openUrl(url);
    if (!mounted) return;
    if (!ok && (url.startsWith('tel:') || url.startsWith('sms:'))) {
      final rawNum = url.substring(url.indexOf(':') + 1);
      final displayNum = rawNum == '8887939355' ? '888-793-9355' : rawNum;
      _dialFallbackController.text = displayNum;
      setState(() => _dialFallbackNumber = displayNum);
    } else if (!ok) {
      setState(() {
        _externalLinkUrl = url;
        _externalLinkNotice =
            'Could not open external link on this device: $url';
      });
    } else if (_dialFallbackNumber != null || _externalLinkNotice != null) {
      setState(() {
        _dialFallbackNumber = null;
        _externalLinkUrl = null;
        _externalLinkNotice = null;
      });
    }
  }

  Future<void> _exportVisitPrepPdf() async {
    if (_isExportingPdf) return;
    setState(() => _isExportingPdf = true);
    try {
      var fontData = _cachedPdfFontData;
      if (fontData == null) {
        try {
          fontData = await rootBundle.load(
            'assets/fonts/PlusJakartaSans-Variable.ttf',
          );
          _cachedPdfFontData = fontData;
        } catch (_) {
          fontData = null;
        }
      }
      final savedStories = _resolvedSavedStories;
      final questions = List<String>.of(_state.questions);
      final checked = Set<int>.of(_checkedQuestionIndices);
      final visitNotes = _state.visitNotes;
      final medsAndLogistics = _medsAndLogistics;
      final triage = _state.triage;
      final generatedAt = DateTime.now();
      final fontBytes = fontData != null
          ? Uint8List.fromList(
              fontData.buffer.asUint8List(
                fontData.offsetInBytes,
                fontData.lengthInBytes,
              ),
            )
          : null;

      final bytes = identical(Zone.current, Zone.root)
          ? await Isolate.run(
              () => VisitPrepPdfBuilder().buildPdf(
                savedStories: savedStories,
                questions: questions,
                checkedQuestionIndices: checked,
                visitNotes: visitNotes,
                medsAndLogistics: medsAndLogistics,
                triage: triage,
                generatedAt: generatedAt,
                fontData: fontBytes != null
                    ? ByteData.sublistView(fontBytes)
                    : null,
              ),
            )
          : await VisitPrepPdfBuilder().buildPdf(
              savedStories: savedStories,
              questions: questions,
              checkedQuestionIndices: checked,
              visitNotes: visitNotes,
              medsAndLogistics: medsAndLogistics,
              triage: triage,
              generatedAt: generatedAt,
              fontData: fontData,
            );

      final shared = await widget.hostBridge.sharePdf(
        bytes: bytes,
        filename: 'chairside-visit-prep.pdf',
      );
      if (!mounted) return;
      setState(
        () => _pdfStatus = shared
            ? 'Opened clinic visit PDF sheet.'
            : 'Prepared clinic visit PDF sheet.',
      );
    } finally {
      if (mounted) {
        setState(() => _isExportingPdf = false);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.hostBridge.setOnAudioFinished(null);
    if (_persistDebounce != null) {
      _persistDebounce!.cancel();
      _persistDebounce = null;
      unawaited(_persistState());
    }
    _pacerTimer?.cancel();
    _pacerElapsedMs.dispose();
    for (final controller in _pillarScrollControllers) {
      controller.dispose();
    }
    widget.editionClient?.close();
    _questionController.dispose();
    _visitNotesController.dispose();
    _medsController.dispose();
    _urgentOneController.dispose();
    _urgentTwoController.dispose();
    _delegateController.dispose();
    _leaveUndoneController.dispose();
    _nameTokenController.dispose();
    _partnerTokenController.dispose();
    _helperTokenController.dispose();
    _dayTokenController.dispose();
    _dialFallbackController.dispose();
    super.dispose();
  }

  double _borderWidth(
    ChairsidePalette palette, {
    double normal = 1.0,
    double high = 2.0,
  }) => palette.isHighContrast ? high : normal;

  ChairsidePalette _resolvePalette(BuildContext context) {
    final platformDark =
        MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    final platformHighContrast = MediaQuery.highContrastOf(context);
    final key = switch (_paletteMode) {
      _PaletteMode.auto =>
        platformDark
            ? (platformHighContrast ? 'evening_high_contrast' : 'evening')
            : (platformHighContrast ? 'daylight_high_contrast' : 'daylight'),
      _PaletteMode.daylight =>
        platformHighContrast ? 'daylight_high_contrast' : 'daylight',
      _PaletteMode.evening =>
        platformHighContrast ? 'evening_high_contrast' : 'evening',
      _PaletteMode.highContrast =>
        platformDark ? 'evening_high_contrast' : 'daylight_high_contrast',
      _PaletteMode.highContrastLight => 'daylight_high_contrast',
      _PaletteMode.highContrastDark => 'evening_high_contrast',
    };
    return widget.seedBundle.palettes[key] ??
        widget.seedBundle.palettes['daylight']!;
  }

  Color _hex(String raw) {
    final clean = raw.replaceFirst('#', '');
    return Color(int.parse('FF$clean', radix: 16));
  }

  double _clampedScale(BuildContext context) {
    final system = MediaQuery.textScalerOf(context).scale(16.0) / 16.0;
    final combined = system * _state.comfort.comfortScale;
    if (combined < 0.85) return 0.85;
    if (combined > 3.1) return 3.1;
    return combined;
  }

  bool _stackCompact(double width, double scale) => width < 360 || scale > 1.4;

  DateTime _toUsPacific(DateTime instant) =>
      EditionPayload.toUsPacific(instant);

  String _editionDateFor(EditionPayload payload) {
    final pt = _toUsPacific(payload.publishedAt);
    return '${pt.year.toString().padLeft(4, '0')}-'
        '${pt.month.toString().padLeft(2, '0')}-'
        '${pt.day.toString().padLeft(2, '0')}';
  }

  String _editionDateline() {
    final live = _liveEdition;
    if (live == null) return 'Offline library';
    return 'Edition ${_editionDateFor(live)}';
  }

  String _lifelineStatusLabel(LifelineLiveStatus status) => switch (status) {
    LifelineLiveStatus.open => 'Site checked: Active',
    LifelineLiveStatus.waitlistSeasonal => 'Waitlist / Seasonal',
    LifelineLiveStatus.paused => 'Paused',
    LifelineLiveStatus.verifyOnSite => 'Check fund on site',
  };

  @override
  Widget build(BuildContext context) {
    final palette = _resolvePalette(context);
    final clamped = _clampedScale(context);
    final canvas = _hex(palette.canvas);
    final ink = _hex(palette.primaryText);
    final brightness = palette.isDark ? Brightness.dark : Brightness.light;

    return CupertinoApp(
      title: AppCopy.appName,
      debugShowCheckedModeBanner: false,
      theme: CupertinoThemeData(
        brightness: brightness,
        scaffoldBackgroundColor: canvas,
        primaryColor: _hex(palette.accentPrimary),
        textTheme: CupertinoTextThemeData(
          textStyle: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            color: ink,
            fontSize: 16,
          ),
        ),
      ),
      home: MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(clamped)),
        child: _buildScaffold(context, palette, clamped),
      ),
    );
  }

  Widget _buildScaffold(
    BuildContext context,
    ChairsidePalette palette,
    double scale,
  ) {
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 840;
    final compact = _stackCompact(width, scale);
    final canvas = _hex(palette.canvas);

    final sheetOpen = _sheet != _UtilitySheet.none;
    final backgroundContent = isWide
        ? _buildIpadWorkbench(palette, scale, compact)
        : Column(
            children: [
              if (compact)
                _buildPinnedCompactEmergencyBar(palette)
              else
                _buildPhoneHeader(palette),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: _buildPillarScroll(
                      palette,
                      scale,
                      compact,
                      includeCompactMeta: compact,
                    ),
                  ),
                ),
              ),
              _buildBottomDock(palette),
            ],
          );

    return CupertinoPageScaffold(
      backgroundColor: canvas,
      child: SafeArea(
        child: Stack(
          children: [
            ExcludeSemantics(
              excluding: sheetOpen,
              child: IgnorePointer(
                ignoring: sheetOpen,
                child: backgroundContent,
              ),
            ),
            if (sheetOpen) _buildSheetOverlay(palette, compact),
          ],
        ),
      ),
    );
  }

  /// Pinned slim top bar on compact phones/high text scales so `988 & Support`
  /// and `About` remain permanently reachable without scrolling or overflow.
  Widget _buildPinnedCompactEmergencyBar(ChairsidePalette palette) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: _hex(palette.dock),
        border: Border(
          bottom: BorderSide(
            color: _hex(palette.controlBorder),
            width: _borderWidth(palette),
          ),
        ),
      ),
      child: Row(
        children: [
          Flexible(
            flex: 2,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                AppCopy.appName,
                maxLines: 1,
                style: TextStyle(
                  fontFamily: 'Newsreader',
                  fontSize: 20,
                  fontWeight: FontWeight.w500,
                  color: _hex(palette.primaryText),
                  height: 1.0,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            flex: 3,
            child: _compactChromeButton(
              palette: palette,
              label: '988 & Support',
              icon: CupertinoIcons.phone,
              onTap: () => setState(() => _sheet = _UtilitySheet.support),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            flex: 2,
            child: _compactChromeButton(
              palette: palette,
              label: 'About',
              icon: CupertinoIcons.book,
              onTap: () => setState(() => _sheet = _UtilitySheet.aboutComfort),
            ),
          ),
        ],
      ),
    );
  }

  Widget _compactChromeButton({
    required ChairsidePalette palette,
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: Container(
        height: 48,
        constraints: const BoxConstraints(minWidth: 48),
        decoration: BoxDecoration(
          color: _hex(palette.card),
          borderRadius: BorderRadius.circular(_radiusSm),
          border: Border.all(
            color: _hex(palette.controlBorder),
            width: _borderWidth(palette),
          ),
        ),
        child: CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          onPressed: onTap,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: _hex(palette.primaryText)),
                const SizedBox(width: 4),
                Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _hex(palette.primaryText),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIpadWorkbench(
    ChairsidePalette palette,
    double scale,
    bool compact,
  ) {
    final border = _hex(palette.controlBorder);
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildIpadLeftRail(palette, compact: compact),
        Container(width: _borderWidth(palette), color: border),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: _buildPillarScroll(palette, scale, compact),
            ),
          ),
        ),
        Container(width: _borderWidth(palette), color: border),
        _buildIpadMarginInspector(palette),
      ],
    );
    if (compact) {
      return Column(
        children: [
          _buildPinnedCompactEmergencyBar(palette),
          Expanded(child: row),
        ],
      );
    }
    return row;
  }

  Widget _buildIpadLeftRail(ChairsidePalette palette, {bool compact = false}) {
    const items = <(int, String, IconData, IconData)>[
      (0, AppCopy.pillarToday, CupertinoIcons.book, CupertinoIcons.book_fill),
      (
        1,
        AppCopy.pillarLifelines,
        CupertinoIcons.archivebox,
        CupertinoIcons.archivebox_fill,
      ),
      (
        2,
        AppCopy.pillarResets,
        CupertinoIcons.waveform_path,
        CupertinoIcons.waveform_path,
      ),
      (
        3,
        AppCopy.pillarPrepAndShield,
        CupertinoIcons.doc_text,
        CupertinoIcons.doc_text_fill,
      ),
    ];

    final brandBlock = Container(
      padding: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: _hex(palette.controlBorder),
            width: _borderWidth(palette),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppCopy.appName,
            style: TextStyle(
              fontFamily: 'Newsreader',
              fontSize: 30,
              fontWeight: FontWeight.w500,
              color: _hex(palette.primaryText),
              height: 1.0,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'For both chairs',
            style: TextStyle(
              fontFamily: 'Newsreader',
              fontStyle: FontStyle.italic,
              fontSize: 14,
              color: _hex(palette.secondaryText),
            ),
          ),
          const SizedBox(height: 10),
          _verifiedOfflineBadge(palette),
        ],
      ),
    );
    final navItems = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in items) ...[
          _railNavItem(
            palette: palette,
            label: item.$2,
            icon: _pillarIndex == item.$1 ? item.$4 : item.$3,
            selected: _pillarIndex == item.$1,
            onTap: () => _selectPillar(item.$1),
          ),
          const SizedBox(height: 6),
        ],
      ],
    );
    final footerBlock = Container(
      padding: const EdgeInsets.only(top: 14),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: _hex(palette.controlBorder),
            width: _borderWidth(palette),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!compact) ...[
            _outlinedActionButton(
              palette: palette,
              label: 'Reading Comfort',
              icon: CupertinoIcons.slider_horizontal_3,
              minHeight: 48,
              onTap: () => setState(() => _sheet = _UtilitySheet.aboutComfort),
            ),
            const SizedBox(height: 8),
            _outlinedActionButton(
              palette: palette,
              label: '988 & Support',
              icon: CupertinoIcons.phone,
              minHeight: 48,
              onTap: () => setState(() => _sheet = _UtilitySheet.support),
            ),
            const SizedBox(height: 10),
          ],
          Text(
            _editionDateline(),
            style: TextStyle(
              fontFamily: 'JetBrains Mono',
              fontSize: 12,
              color: _hex(palette.secondaryText),
            ),
          ),
        ],
      ),
    );

    return Container(
      width: 232,
      color: _hex(palette.dock),
      padding: const EdgeInsets.all(16),
      child: compact
          ? SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  brandBlock,
                  const SizedBox(height: 16),
                  navItems,
                  const SizedBox(height: 12),
                  footerBlock,
                ],
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                brandBlock,
                const SizedBox(height: 16),
                Expanded(child: SingleChildScrollView(child: navItems)),
                footerBlock,
              ],
            ),
    );
  }

  Widget _railNavItem({
    required ChairsidePalette palette,
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final fg = selected
        ? _hex(palette.accentPrimary)
        : _hex(palette.primaryText);
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        decoration: BoxDecoration(
          color: selected ? _hex(palette.card) : null,
          borderRadius: BorderRadius.circular(_radiusSm),
          border: Border.all(
            color: selected
                ? _hex(palette.controlBorder)
                : const Color(0x00000000),
            width: _borderWidth(palette),
          ),
        ),
        child: CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          alignment: Alignment.centerLeft,
          onPressed: onTap,
          child: Row(
            children: [
              Icon(icon, size: 19, color: fg),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIpadMarginInspector(ChairsidePalette palette) {
    final ordered = _sm.orderStoriesForLens(_activeStories, _state.lens);
    final focusedId = _state.focusedStoryId;
    ResearchStory? inspectedStory;
    if (ordered.isNotEmpty) {
      if (focusedId != null) {
        for (final candidate in ordered) {
          if (candidate.id == focusedId) {
            inspectedStory = candidate;
            break;
          }
        }
      }
      inspectedStory ??= ordered.first;
    }
    final inspectedRetracted =
        inspectedStory != null &&
        (inspectedStory.retracted ||
            _state.retractedStoryIds.contains(inspectedStory.id));
    final secondaryText = _hex(palette.secondaryText);
    final activeLifelines = _activeLifelines;
    final visibleLifelines = _sm.filterLifelines(
      _state,
      activeLifelines,
      category: _lifelineCategory,
    );
    final resets = _activeResets;
    final selectedReset = resets.isNotEmpty
        ? resets[_selectedResetIndex < resets.length ? _selectedResetIndex : 0]
        : null;

    return Container(
      width: 268,
      color: _hex(palette.sheet),
      padding: const EdgeInsets.all(20),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: _hex(palette.controlBorder),
                    width: _borderWidth(palette),
                  ),
                ),
              ),
              child: Text(
                'MARGIN INSPECTOR',
                style: TextStyle(
                  fontFamily: 'JetBrains Mono',
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: secondaryText,
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_pillarIndex == 0) ...[
              if (inspectedStory != null) ...[
                Text(
                  inspectedStory.headline,
                  style: TextStyle(
                    fontFamily: 'Newsreader',
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: _hex(palette.primaryText),
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (inspectedStory != null && inspectedRetracted) ...[
                _amberRuleInset(
                  palette: palette,
                  title: 'Retracted dispatch',
                  body: inspectedStory.correctionNote ?? 'This research summary was retracted and removed from active reading.',
                ),
                const SizedBox(height: 16),
              ] else if (inspectedStory != null) ...[
                _amberRuleInset(
                  palette: palette,
                  title: 'What is still missing',
                  body: inspectedStory.whatsMissing,
                ),
                const SizedBox(height: 16),
                Text(
                  'GLOSSARY TERMS',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                    color: _hex(palette.primaryText),
                  ),
                ),
                const SizedBox(height: 8),
                for (final g in inspectedStory.glossary)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: _hex(palette.card),
                      borderRadius: BorderRadius.circular(_radiusSm),
                      border: Border.all(
                        color: _hex(palette.controlBorder),
                        width: _borderWidth(palette),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          g.term,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _hex(palette.primaryText),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          g.definition,
                          style: TextStyle(fontSize: 13, color: secondaryText),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 8),
              ] else ...[
                _amberRuleInset(
                  palette: palette,
                  title: 'Offline field guide ready',
                  body:
                      '${activeLifelines.length} programs, ${resets.length} grounded resets, and ${widget.seedBundle.scripts.length} boundary scripts are stored on this device.',
                ),
                const SizedBox(height: 16),
              ],
            ] else if (_pillarIndex == 1) ...[
              _amberRuleInset(
                palette: palette,
                title: 'Lifelines index',
                body:
                    'Showing ${visibleLifelines.length} of ${activeLifelines.length} vetted US programs. Always verify fund openings directly on the official site before applying.',
              ),
              const SizedBox(height: 16),
            ] else if (_pillarIndex == 2) ...[
              _amberRuleInset(
                palette: palette,
                title: 'Quiet clinic pacer',
                body: selectedReset != null
                    ? '${selectedReset.title}. Use Start silent pacer in quiet rooms with no audio or haptics. ${_cadenceLabel(selectedReset.hapticPattern)}.'
                    : 'Use Start silent pacer in quiet rooms with no audio or haptics.',
              ),
              const SizedBox(height: 16),
            ] else ...[
              _amberRuleInset(
                palette: palette,
                title: 'Stored only on this device',
                body:
                    '${_resolvedSavedStories.length} saved dispatches, ${_state.questions.length} clinic questions, and ${widget.seedBundle.scripts.length} customizable boundary replies stay strictly local.',
              ),
              const SizedBox(height: 16),
            ],
            Container(
              padding: const EdgeInsets.only(top: 12),
              decoration: BoxDecoration(
                border: Border(
                  top: BorderSide(
                    color: _hex(palette.controlBorder),
                    width: _borderWidth(palette),
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'SAVED VISIT QUESTIONS (${_state.questions.length})',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.3,
                      color: _hex(palette.primaryText),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_state.questions.isEmpty)
                    Text(
                      'Tap Add question to Visit Prep on any dispatch or add notes inside Prep & Shield.',
                      style: TextStyle(fontSize: 13, color: secondaryText),
                    )
                  else
                    for (final q in _state.questions)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          '"$q"',
                          style: TextStyle(
                            fontSize: 13,
                            color: secondaryText,
                            height: 1.45,
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPhoneHeader(ChairsidePalette palette) {
    final (title, subtitleWidget) = switch (_pillarIndex) {
      0 => (
        AppCopy.appName,
        Text(
          _editionDateline(),
          style: TextStyle(
            fontFamily: 'JetBrains Mono',
            fontSize: 12,
            color: _hex(palette.secondaryText),
          ),
        ),
      ),
      1 => (
        'Pocket Index',
        Text(
          '${_activeLifelines.length} checked US programs',
          style: TextStyle(
            fontFamily: 'JetBrains Mono',
            fontSize: 12,
            color: _hex(palette.secondaryText),
          ),
        ),
      ),
      2 => (
        'Audio Pacer',
        Text(
          '${palette.label} palette - Offline ready',
          style: TextStyle(
            fontFamily: 'JetBrains Mono',
            fontSize: 12,
            color: _hex(palette.secondaryText),
          ),
        ),
      ),
      _ => (
        'Visit Prep',
        Wrap(
          spacing: 4,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(
              CupertinoIcons.lock_fill,
              size: 13,
              color: _hex(palette.accentSecondary),
            ),
            Text(
              'Stored only on this iPhone/iPad',
              style: TextStyle(
                fontFamily: 'JetBrains Mono',
                fontSize: 11,
                color: _hex(palette.accentSecondary),
              ),
            ),
          ],
        ),
      ),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      decoration: BoxDecoration(
        color: _hex(palette.dock),
        border: Border(
          bottom: BorderSide(
            color: _hex(palette.controlBorder),
            width: _borderWidth(palette),
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: 'Newsreader',
                        fontSize: 22,
                        fontWeight: FontWeight.w500,
                        color: _hex(palette.primaryText),
                        height: 1.05,
                      ),
                    ),
                    if (_pillarIndex == 0) _verifiedOfflineBadge(palette),
                  ],
                ),
                const SizedBox(height: 3),
                subtitleWidget,
              ],
            ),
          ),
          const SizedBox(width: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _headerButton(
                palette: palette,
                label: '988 & Support',
                icon: CupertinoIcons.phone,
                onTap: () => setState(() => _sheet = _UtilitySheet.support),
              ),
              _headerButton(
                palette: palette,
                label: 'About',
                icon: CupertinoIcons.book,
                onTap: () =>
                    setState(() => _sheet = _UtilitySheet.aboutComfort),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _verifiedOfflineBadge(ChairsidePalette palette) {
    final pine = _hex(palette.accentSecondary);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_radiusPill),
        border: Border.all(color: pine, width: _borderWidth(palette)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(CupertinoIcons.checkmark_seal, size: 13, color: pine),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              _hasVerifiedSignature ? 'Verified offline' : 'Offline seed',
              style: TextStyle(
                fontFamily: 'JetBrains Mono',
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: pine,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _headerButton({
    required ChairsidePalette palette,
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      label: label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
        decoration: BoxDecoration(
          color: _hex(palette.card),
          borderRadius: BorderRadius.circular(_radiusSm),
          border: Border.all(
            color: _hex(palette.controlBorder),
            width: _borderWidth(palette),
          ),
        ),
        child: CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          onPressed: onTap,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: _hex(palette.primaryText)),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _hex(palette.primaryText),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _correctionActionLabel(String actionKind) => switch (actionKind) {
    'retract-story' || 'retract-item' => 'Retraction',
    'correct-story' => 'Correction',
    'retire-lifeline' => 'Program retired',
    _ => 'Update',
  };

  Widget _buildPillarScroll(
    ChairsidePalette palette,
    double scale,
    bool compact, {
    bool includeCompactMeta = false,
  }) {
    final content = switch (_pillarIndex) {
      0 => _buildToday(palette, scale, compact),
      1 => _buildLifelines(palette, compact),
      2 => _buildResets(palette, compact),
      _ => _buildPrepAndShield(palette, compact),
    };
    return SingleChildScrollView(
      key: PageStorageKey<String>('pillar-scroll-$_pillarIndex'),
      controller: _pillarScrollControllers[_pillarIndex],
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (includeCompactMeta) ...[
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _verifiedOfflineBadge(palette),
                Text(
                  _editionDateline(),
                  style: TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontSize: 12,
                    color: _hex(palette.secondaryText),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          if (_storageNotice != null)
            _buildNoticeBanner(
              palette: palette,
              message: _storageNotice!,
              onDismiss: () => setState(() => _storageNotice = null),
            ),
          if (_externalLinkNotice != null && _sheet == _UtilitySheet.none)
            _buildNoticeBanner(
              palette: palette,
              message: _externalLinkNotice!,
              copyText: _externalLinkUrl,
              onDismiss: () => setState(() {
                _externalLinkNotice = null;
                _externalLinkUrl = null;
              }),
            ),
          content,
        ],
      ),
    );
  }

  Widget _buildToday(ChairsidePalette palette, double scale, bool compact) {
    final ordered = _sm.orderStoriesForLens(_activeStories, _state.lens);
    final rawTitleSize = 28.0 * scale;
    final cappedTitle = rawTitleSize > 52.0 ? 52.0 : rawTitleSize;
    final showLoadingState =
        ordered.isEmpty &&
        (_isHydrating || (_refreshingEdition && _liveEdition == null));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.noScaling),
          child: Text(
            'Morning Edition',
            style: TextStyle(
              fontFamily: 'Newsreader',
              fontSize: cappedTitle,
              fontWeight: FontWeight.w500,
              color: _hex(palette.primaryText),
              height: 1.15,
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (_liveEdition != null) ...[
          Text(
            'Edition ${_editionDateFor(_liveEdition!)} - Checked ${_liveEdition!.pacificCheckTimeLabel}',
            style: TextStyle(
              fontFamily: 'JetBrains Mono',
              fontSize: 12,
              color: _hex(palette.secondaryText),
            ),
          ),
          const SizedBox(height: 6),
        ],
        if (widget.editionClient != null) ...[
          _outlinedActionButton(
            palette: palette,
            label: _refreshingEdition
                ? 'Checking edition...'
                : 'Refresh edition',
            icon: CupertinoIcons.refresh,
            minHeight: 48,
            onTap: _refreshingEdition ? () {} : _refreshEdition,
          ),
          const SizedBox(height: 6),
        ],
        if (_editionStatus != null) ...[
          Text(
            _editionStatus!,
            style: TextStyle(
              fontFamily: 'JetBrains Mono',
              fontSize: 12,
              color: _hex(palette.secondaryText),
            ),
          ),
          if (_editionLoadFailed &&
              !_refreshingEdition &&
              widget.editionClient != null) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: _outlinedActionButton(
                palette: palette,
                label: 'Try again',
                icon: CupertinoIcons.refresh,
                minHeight: 44,
                onTap: _refreshEdition,
              ),
            ),
          ],
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 6),
        _buildLensSegmentedBar(palette, compact),
        const SizedBox(height: 18),
        if (showLoadingState)
          _paperCard(
            palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'PREPARING EDITION',
                  style: TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontSize: 12,
                    color: _hex(palette.accentSecondary),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Loading your reading room...',
                  style: TextStyle(
                    fontFamily: 'Newsreader',
                    fontSize: 22,
                    fontWeight: FontWeight.w500,
                    color: _hex(palette.primaryText),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Checking saved preferences and your local verified edition.',
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.55,
                    color: _hex(palette.secondaryText),
                  ),
                ),
              ],
            ),
          )
        else if (ordered.isEmpty)
          _paperCard(
            palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'QUIET RESEARCH DAY',
                  style: TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontSize: 12,
                    color: _hex(palette.accentSecondary),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'No active research dispatches in the current window.',
                  style: TextStyle(
                    fontFamily: 'Newsreader',
                    fontSize: 22,
                    fontWeight: FontWeight.w500,
                    color: _hex(palette.primaryText),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Vetted US lifelines (${_activeLifelines.length} programs), '
                  'grounded resets (${_activeResets.length} tracks), and '
                  '${widget.seedBundle.scripts.length} boundary scripts are ready offline right now.',
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.55,
                    color: _hex(palette.secondaryText),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _outlinedActionButton(
                      palette: palette,
                      label: 'Open Lifelines',
                      icon: CupertinoIcons.archivebox,
                      onTap: () => _selectPillar(1),
                    ),
                    _outlinedActionButton(
                      palette: palette,
                      label: 'Open Resets',
                      icon: CupertinoIcons.waveform_path,
                      onTap: () => _selectPillar(2),
                    ),
                  ],
                ),
              ],
            ),
          )
        else ...[
          if (_liveEdition != null && _liveEdition!.isCarryoverQuietDay)
            _paperCard(
              palette,
              inset: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "TODAY'S CHECK COMPLETE - ${_editionDateFor(_liveEdition!)}, ${_liveEdition!.pacificCheckTimeLabel}",
                    style: TextStyle(
                      fontFamily: 'JetBrains Mono',
                      fontSize: 12,
                      color: _hex(palette.accentSecondary),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Checked 17 primary medical and support sources this morning; no new trials or advisories met publication criteria today. Recent verified dispatches from the past 14 days remain below.',
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.5,
                      color: _hex(palette.primaryText),
                    ),
                  ),
                ],
              ),
            ),
          for (final story in ordered) _buildStoryCard(palette, story, compact),
        ],
        for (final drop in _activeDrops) _buildDropCard(palette, drop),
        if (_activeCorrections.isNotEmpty)
          _paperCard(
            palette,
            inset: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'CORRECTIONS LEDGER',
                  style: TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontSize: 12,
                    color: _hex(palette.accentPrimary),
                  ),
                ),
                const SizedBox(height: 8),
                for (final c in _activeCorrections.take(5))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '${c.targetTitle ?? c.targetId} (${_correctionActionLabel(c.actionKind)}): ${c.publicNote}',
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.45,
                        color: _hex(palette.primaryText),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        _paperCard(
          palette,
          inset: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'FINITE EDITION',
                style: TextStyle(
                  fontFamily: 'JetBrains Mono',
                  fontSize: 12,
                  color: _hex(palette.secondaryText),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                AppCopy.restingEndLine,
                style: TextStyle(
                  color: _hex(palette.primaryText),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLensSegmentedBar(ChairsidePalette palette, bool compact) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _hex(palette.inset),
        borderRadius: BorderRadius.circular(_radiusMd),
        border: Border.all(
          color: _hex(palette.controlBorder),
          width: _borderWidth(palette),
        ),
      ),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final lens in PerspectiveLens.values) ...[
                  _lensSegment(palette, lens),
                  if (lens != PerspectiveLens.values.last)
                    const SizedBox(height: 4),
                ],
              ],
            )
          : Row(
              children: [
                for (final lens in PerspectiveLens.values) ...[
                  Expanded(child: _lensSegment(palette, lens)),
                  if (lens != PerspectiveLens.values.last)
                    const SizedBox(width: 4),
                ],
              ],
            ),
    );
  }

  Widget _lensSegment(ChairsidePalette palette, PerspectiveLens lens) {
    final selected = _state.lens == lens;
    return Semantics(
      button: true,
      selected: selected,
      label: lens.label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        decoration: BoxDecoration(
          color: selected ? _hex(palette.accentPrimary) : null,
          borderRadius: BorderRadius.circular(_radiusSm),
        ),
        child: CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          onPressed: () {
            setState(() => _state = _sm.selectLens(_state, lens));
            unawaited(_persistState());
          },
          child: Text(
            lens.label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selected
                  ? _hex(palette.primaryCtaText)
                  : _hex(palette.primaryText),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStoryCard(
    ChairsidePalette palette,
    ResearchStory story,
    bool compact,
  ) {
    final expanded = _expandedStoryIds.contains(story.id);
    final saved = _state.savedStoryIds.contains(story.id);
    final isRetracted =
        story.retracted || _state.retractedStoryIds.contains(story.id);
    final defaultQuestion =
        'How does "${story.headline}" apply to our treatment plan?';
    final alreadyAdded = _state.questions.contains(defaultQuestion);
    final lensHighlightsStory = switch (_state.lens) {
      PerspectiveLens.bothChairs => false,
      PerspectiveLens.besideSomeone =>
        story.caregiverRelevant || story.supportiveCare,
      PerspectiveLens.inTreatment => !story.supportiveCare,
    };

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => _focusStory(story.id),
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: _hex(palette.card),
          borderRadius: BorderRadius.circular(_radiusXs),
          border: Border.all(
            color: _hex(palette.controlBorder),
            width: _borderWidth(palette),
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(_radiusXs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 2,
                color: isRetracted
                    ? _hex(palette.statusPaused)
                    : _hex(palette.primaryText),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _stampBadge(
                          label: isRetracted ? 'Retracted' : story.badge,
                          color: isRetracted
                              ? _hex(palette.statusPaused)
                              : _hex(palette.accentSecondary),
                          borderWidth: _borderWidth(palette),
                        ),
                        Text(
                          story.publishedDate != null
                              ? '${story.publishedDate} - STAGE ${story.evidenceStage.stepIndex}/4'
                              : 'STAGE ${story.evidenceStage.stepIndex} / 4',
                          style: TextStyle(
                            fontFamily: 'JetBrains Mono',
                            fontSize: 12,
                            color: _hex(palette.secondaryText),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      story.headline,
                      style: TextStyle(
                        fontFamily: 'Newsreader',
                        fontSize: 24,
                        fontWeight: FontWeight.w500,
                        color: _hex(palette.primaryText),
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (isRetracted) ...[
                      _amberRuleInset(
                        palette: palette,
                        title: 'Retraction notice',
                        body: story.correctionNote ?? 'This research summary was retracted and removed from active reading.',
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _outlinedActionButton(
                            palette: palette,
                            label: 'View source record',
                            icon: CupertinoIcons.arrow_up_right_square,
                            onTap: () => _openExternal(story.sourceUrl),
                          ),
                          if (saved)
                            _outlinedActionButton(
                              palette: palette,
                              label: 'Remove saved',
                              icon: CupertinoIcons.bookmark_fill,
                              onTap: () => _toggleBookmarkStory(story),
                            ),
                        ],
                      ),
                    ] else ...[
                      if (story.correctionNote != null &&
                          story.correctionNote!.isNotEmpty) ...[
                        _amberRuleInset(
                          palette: palette,
                          title: 'Correction note',
                          body: story.correctionNote!,
                        ),
                        const SizedBox(height: 12),
                      ],
                      _buildEvidenceMeter(palette, story.evidenceStage),
                      const SizedBox(height: 14),
                      Text(
                        story.whyItMatters,
                        style: TextStyle(
                          fontSize: 16,
                          height: 1.55,
                          color: _hex(palette.primaryText),
                        ),
                      ),
                      const SizedBox(height: 10),
                      for (final takeaway in story.takeaways)
                        Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: EdgeInsets.only(
                            left: lensHighlightsStory ? 10 : 0,
                          ),
                          decoration: lensHighlightsStory
                              ? BoxDecoration(
                                  border: Border(
                                    left: BorderSide(
                                      color:
                                          _state.lens ==
                                              PerspectiveLens.besideSomeone
                                          ? _hex(palette.accentSecondary)
                                          : _hex(palette.accentPrimary),
                                      width: 3,
                                    ),
                                  ),
                                )
                              : null,
                          child: Text(
                            '${takeaway.label}: ${takeaway.text}',
                            style: TextStyle(
                              color: _hex(palette.secondaryText),
                              fontSize: 14,
                              height: 1.5,
                            ),
                          ),
                        ),
                      const SizedBox(height: 10),
                      _amberRuleInset(
                        palette: palette,
                        title: 'What is still missing',
                        body: story.whatsMissing,
                      ),
                      const SizedBox(height: 12),
                      Container(
                        decoration: BoxDecoration(
                          color: _hex(palette.sheet),
                          borderRadius: BorderRadius.circular(_radiusSm),
                          border: Border.all(
                            color: _hex(palette.controlBorder),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            CupertinoButton(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              onPressed: () => setState(() {
                                _state = _state.copyWith(
                                  focusedStoryId: story.id,
                                );
                                if (!expanded) {
                                  _expandedStoryIds.add(story.id);
                                } else {
                                  _expandedStoryIds.remove(story.id);
                                }
                              }),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      expanded
                                          ? 'Hide study notes and glossary'
                                          : 'How it worked and glossary',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: _hex(palette.primaryText),
                                      ),
                                    ),
                                  ),
                                  Icon(
                                    expanded
                                        ? CupertinoIcons.chevron_up
                                        : CupertinoIcons.chevron_down,
                                    size: 16,
                                    color: _hex(palette.accentPrimary),
                                  ),
                                ],
                              ),
                            ),
                            if (expanded)
                              Container(
                                padding: const EdgeInsets.fromLTRB(
                                  14,
                                  10,
                                  14,
                                  14,
                                ),
                                decoration: BoxDecoration(
                                  border: Border(
                                    top: BorderSide(
                                      color: _hex(palette.controlBorder),
                                    ),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      story.howItWorks,
                                      style: TextStyle(
                                        fontSize: 14,
                                        color: _hex(palette.primaryText),
                                        height: 1.5,
                                      ),
                                    ),
                                    for (final g in story.glossary) ...[
                                      const SizedBox(height: 8),
                                      Text(
                                        '${g.term}: ${g.definition}',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: _hex(palette.secondaryText),
                                        ),
                                      ),
                                    ],
                                    if (story.sourceCredit.isNotEmpty) ...[
                                      const SizedBox(height: 8),
                                      Text(
                                        story.sourceCredit,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: _hex(palette.secondaryText),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      _outlinedActionButton(
                        palette: palette,
                        label: 'Read primary source',
                        icon: CupertinoIcons.arrow_up_right_square,
                        onTap: () => _openExternal(story.sourceUrl),
                      ),
                      const SizedBox(height: 10),
                      if (compact)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _primaryActionButton(
                              palette: palette,
                              label: alreadyAdded
                                  ? 'Added to Visit Prep'
                                  : 'Add question to Visit Prep',
                              icon: CupertinoIcons.bookmark,
                              onTap: () {
                                _focusStory(story.id);
                                if (alreadyAdded ||
                                    defaultQuestion.runes.length >
                                        ChairsideState.maxQuestionRunes) {
                                  return;
                                }
                                setState(
                                  () => _state = _sm
                                      .addQuestion(_state, defaultQuestion)
                                      .copyWith(focusedStoryId: story.id),
                                );
                                unawaited(_persistState());
                              },
                            ),
                            const SizedBox(height: 8),
                            _outlinedActionButton(
                              palette: palette,
                              label: saved ? 'Saved' : 'Save',
                              icon: saved
                                  ? CupertinoIcons.bookmark_fill
                                  : CupertinoIcons.bookmark,
                              onTap: () => _toggleBookmarkStory(story),
                            ),
                          ],
                        )
                      else
                        Row(
                          children: [
                            Expanded(
                              child: _primaryActionButton(
                                palette: palette,
                                label: alreadyAdded
                                    ? 'Added to Visit Prep'
                                    : 'Add question to Visit Prep',
                                icon: CupertinoIcons.bookmark,
                                onTap: () {
                                  _focusStory(story.id);
                                  if (alreadyAdded ||
                                      defaultQuestion.runes.length >
                                          ChairsideState.maxQuestionRunes) {
                                    return;
                                  }
                                  setState(
                                    () => _state = _sm
                                        .addQuestion(_state, defaultQuestion)
                                        .copyWith(focusedStoryId: story.id),
                                  );
                                  unawaited(_persistState());
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            _outlinedActionButton(
                              palette: palette,
                              label: saved ? 'Saved' : 'Save',
                              icon: saved
                                  ? CupertinoIcons.bookmark_fill
                                  : CupertinoIcons.bookmark,
                              onTap: () => _toggleBookmarkStory(story),
                            ),
                          ],
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEvidenceMeter(ChairsidePalette palette, EvidenceStage stage) {
    return Semantics(
      label: 'Evidence stage step ${stage.stepIndex} of 4: ${stage.label}',
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: _hex(palette.inset),
          borderRadius: BorderRadius.circular(_radiusSm),
          border: Border.all(
            color: _hex(palette.controlBorder),
            width: _borderWidth(palette),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                for (var i = 1; i <= 4; i++)
                  Expanded(
                    child: Container(
                      height: 8,
                      margin: EdgeInsets.only(right: i < 4 ? 4 : 0),
                      decoration: BoxDecoration(
                        color: i <= stage.stepIndex
                            ? _hex(palette.accentSecondary)
                            : _hex(palette.card),
                        borderRadius: BorderRadius.circular(_radiusXs),
                        border: Border.all(
                          color: i <= stage.stepIndex
                              ? _hex(palette.accentSecondary)
                              : _hex(palette.controlBorder),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 2,
              children: [
                Text(
                  'Stage ${stage.stepIndex} of 4',
                  style: TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontSize: 12,
                    color: _hex(palette.secondaryText),
                  ),
                ),
                Text(
                  stage.label,
                  style: TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: _hex(palette.accentSecondary),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDropCard(ChairsidePalette palette, PracticalDrop drop) {
    if (drop.retracted) {
      return _paperCard(
        palette,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: _stampBadge(
                label: 'Retracted',
                color: _hex(palette.statusPaused),
                borderWidth: _borderWidth(palette),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              drop.headline,
              style: TextStyle(
                fontFamily: 'Newsreader',
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: _hex(palette.primaryText),
              ),
            ),
            const SizedBox(height: 10),
            _amberRuleInset(
              palette: palette,
              title: 'Retraction notice',
              body:
                  (drop.correctionNote != null &&
                      drop.correctionNote!.trim().isNotEmpty)
                  ? drop.correctionNote!
                  : 'This item has been retracted.',
            ),
          ],
        ),
      );
    }
    return _paperCard(
      palette,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: _stampBadge(
              label: drop.badge,
              color: _hex(palette.accentSecondary),
              borderWidth: _borderWidth(palette),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            drop.headline,
            style: TextStyle(
              fontFamily: 'Newsreader',
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: _hex(palette.primaryText),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            drop.body,
            style: TextStyle(
              fontSize: 15,
              height: 1.55,
              color: _hex(palette.primaryText),
            ),
          ),
          const SizedBox(height: 10),
          _amberRuleInset(
            palette: palette,
            title: 'Skeptic note',
            body: drop.skepticNote,
          ),
          const SizedBox(height: 10),
          _outlinedActionButton(
            palette: palette,
            label: 'Read source',
            icon: CupertinoIcons.arrow_up_right_square,
            onTap: () => _openExternal(drop.sourceUrl),
          ),
        ],
      ),
    );
  }

  Widget _buildLifelines(ChairsidePalette palette, bool compact) {
    final all = _activeLifelines;
    final kidsCount = all
        .where((item) => item.kidsOnly || item.category == 'kids_at_home')
        .length;
    final eligibleAllCount = _sm.filterLifelines(_state, all).length;
    final visible = _sm.filterLifelines(
      _state,
      all,
      category: _lifelineCategory,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Practical Index',
          style: TextStyle(
            fontFamily: 'Newsreader',
            fontSize: 28,
            fontWeight: FontWeight.w500,
            color: _hex(palette.primaryText),
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final cat in _lifelineCategories) ...[
                _pillButton(
                  palette: palette,
                  label: switch (cat.$1) {
                    'all' => 'All ($eligibleAllCount)',
                    'kids_at_home' => 'Kids at home ($kidsCount)',
                    _ => cat.$2,
                  },
                  selected: _lifelineCategory == cat.$1,
                  onTap: () {
                    var shouldPersist = false;
                    setState(() {
                      _lifelineCategory = cat.$1;
                      if (cat.$1 == 'kids_at_home' &&
                          !_state.includeKidsPrograms) {
                        _state = _sm.setIncludeKidsPrograms(_state, true);
                        shouldPersist = true;
                      }
                    });
                    if (shouldPersist) {
                      unawaited(_persistState());
                    }
                  },
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 10),
        Semantics(
          button: true,
          toggled: _state.includeKidsPrograms,
          label: AppCopy.kidsToggleLabel,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            decoration: BoxDecoration(
              color: _state.includeKidsPrograms
                  ? _hex(palette.accentSecondary)
                  : _hex(palette.card),
              borderRadius: BorderRadius.circular(_radiusSm),
              border: Border.all(color: _hex(palette.accentSecondary)),
            ),
            child: CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              onPressed: () {
                final nextEnabled = !_state.includeKidsPrograms;
                setState(() {
                  _state = _sm.setIncludeKidsPrograms(_state, nextEnabled);
                  if (!nextEnabled && _lifelineCategory == 'kids_at_home') {
                    _lifelineCategory = 'all';
                  }
                });
                unawaited(_persistState());
              },
              child: Row(
                children: [
                  Icon(
                    CupertinoIcons.person_2,
                    size: 18,
                    color: _state.includeKidsPrograms
                        ? _hex(palette.primaryCtaText)
                        : _hex(palette.accentSecondary),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      compact
                          ? 'Include kids programs'
                          : AppCopy.kidsToggleLabel,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _state.includeKidsPrograms
                            ? _hex(palette.primaryCtaText)
                            : _hex(palette.accentSecondary),
                      ),
                    ),
                  ),
                  Text(
                    _state.includeKidsPrograms ? 'ON' : 'OFF',
                    style: TextStyle(
                      fontFamily: 'JetBrains Mono',
                      fontSize: 12,
                      color: _state.includeKidsPrograms
                          ? _hex(palette.primaryCtaText)
                          : _hex(palette.accentSecondary),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${all.length} vetted US programs total ($kidsCount kids-at-home).',
          style: TextStyle(
            fontFamily: 'JetBrains Mono',
            fontSize: 12,
            color: _hex(palette.secondaryText),
          ),
        ),
        const SizedBox(height: 12),
        for (final item in visible) _buildLifelineCard(palette, item),
      ],
    );
  }

  Widget _buildLifelineCard(ChairsidePalette palette, LifelineProgram item) {
    final color = switch (item.liveStatus) {
      LifelineLiveStatus.open => _hex(palette.statusOpen),
      LifelineLiveStatus.waitlistSeasonal => _hex(palette.statusWaitlist),
      LifelineLiveStatus.paused => _hex(palette.statusPaused),
      LifelineLiveStatus.verifyOnSite => _hex(palette.statusVerify),
    };
    return _paperCard(
      palette,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: _hex(palette.controlBorder),
                  width: _borderWidth(palette),
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    _stampBadge(
                      label: _lifelineStatusLabel(item.liveStatus),
                      color: color,
                      borderWidth: _borderWidth(palette),
                    ),
                    Text(
                      '~${item.applyMinutes} min apply',
                      style: TextStyle(
                        fontFamily: 'JetBrains Mono',
                        fontSize: 12,
                        color: _hex(palette.secondaryText),
                      ),
                    ),
                  ],
                ),
                if (item.statusNote.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    item.statusNote,
                    style: TextStyle(
                      fontSize: 12,
                      color: _hex(palette.secondaryText),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  item.name,
                  style: TextStyle(
                    fontFamily: 'Newsreader',
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: _hex(palette.primaryText),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          _labeledLine(palette, 'What it actually is', item.whatItActuallyIs),
          const SizedBox(height: 8),
          _labeledLine(
            palette,
            'Who really qualifies',
            item.whoReallyQualifies,
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _hex(palette.inset),
              borderRadius: BorderRadius.circular(_radiusSm),
              border: Border.all(
                color: _hex(palette.controlBorder),
                width: _borderWidth(palette),
              ),
            ),
            child: _labeledLine(
              palette,
              'The catch',
              item.theCatch,
              labelColor: _hex(palette.accentPrimary),
            ),
          ),
          const SizedBox(height: 10),
          _outlinedActionButton(
            palette: palette,
            label: 'Open official program site',
            icon: CupertinoIcons.arrow_up_right_square,
            onTap: () => _openExternal(item.url),
          ),
        ],
      ),
    );
  }

  Widget _buildResets(ChairsidePalette palette, bool compact) {
    final resets = _activeResets;
    final idx = _selectedResetIndex < resets.length ? _selectedResetIndex : 0;
    final reset = resets[idx];
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final durLabel = _formatDuration(_effectiveResetSeconds(reset));
    final trackLabel = 'TRACK ${(idx + 1).toString().padLeft(2, '0')}';
    final hasAudio = reset.audio != null;
    final isCached = hasAudio && _cachedAudioUrls.contains(reset.audio!.url);
    final audioBadge = isCached
        ? 'Audio cached offline'
        : (hasAudio ? 'Audio downloads on tap' : 'On-device voice reading');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Grounded Resets',
          style: TextStyle(
            fontFamily: 'Newsreader',
            fontSize: 28,
            fontWeight: FontWeight.w500,
            color: _hex(palette.primaryText),
          ),
        ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < resets.length; i++) ...[
                _pillButton(
                  palette: palette,
                  label: _situationLabel(resets[i].situation),
                  selected: i == idx,
                  onTap: () {
                    unawaited(widget.hostBridge.audioStop());
                    unawaited(widget.hostBridge.ttsStop());
                    unawaited(widget.hostBridge.hapticStop());
                    setState(() {
                      _selectedResetIndex = i;
                      _stopResetPlayback();
                    });
                  },
                ),
                if (i != resets.length - 1) const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: _hex(palette.card),
            borderRadius: BorderRadius.circular(_radiusMd),
            border: Border.all(
              color: _hex(palette.controlBorder),
              width: _borderWidth(palette),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: _hex(palette.controlBorder),
                      width: _borderWidth(palette),
                    ),
                  ),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.start,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$trackLabel - $durLabel',
                          style: TextStyle(
                            fontFamily: 'JetBrains Mono',
                            fontSize: 12,
                            color: _hex(palette.secondaryText),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          reset.title,
                          style: TextStyle(
                            fontFamily: 'Newsreader',
                            fontSize: 22,
                            fontWeight: FontWeight.w600,
                            color: _hex(palette.primaryText),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          audioBadge,
                          style: TextStyle(
                            fontFamily: 'JetBrains Mono',
                            fontSize: 11,
                            color: _hex(palette.accentSecondary),
                          ),
                        ),
                      ],
                    ),
                    _stampBadge(
                      label: _mechanismLabel(reset.evidenceMechanism),
                      color: _hex(palette.accentSecondary),
                      borderWidth: _borderWidth(palette),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _hex(palette.inset),
                  borderRadius: BorderRadius.circular(_radiusSm),
                  border: Border.all(
                    color: _hex(palette.controlBorder),
                    width: _borderWidth(palette),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (compact)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _primaryActionButton(
                            palette: palette,
                            label: _voicePlaying ? 'Stop voice' : 'Play voice',
                            icon: _voicePlaying
                                ? CupertinoIcons.pause_fill
                                : CupertinoIcons.play_fill,
                            onTap: () => _toggleResetVoice(reset, reduceMotion),
                          ),
                          const SizedBox(height: 8),
                          _outlinedActionButton(
                            palette: palette,
                            label: _hapticEnabled
                                ? 'Haptic pulse ON'
                                : 'Haptic pulse OFF',
                            icon: CupertinoIcons.radiowaves_right,
                            onTap: () =>
                                _toggleResetHaptic(reset, reduceMotion),
                          ),
                        ],
                      )
                    else
                      Row(
                        children: [
                          Expanded(
                            child: _primaryActionButton(
                              palette: palette,
                              label: _voicePlaying
                                  ? 'Stop voice'
                                  : 'Play voice',
                              icon: _voicePlaying
                                  ? CupertinoIcons.pause_fill
                                  : CupertinoIcons.play_fill,
                              onTap: () =>
                                  _toggleResetVoice(reset, reduceMotion),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _outlinedActionButton(
                              palette: palette,
                              label: _hapticEnabled
                                  ? 'Haptic pulse ON'
                                  : 'Haptic pulse OFF',
                              icon: CupertinoIcons.radiowaves_right,
                              onTap: () =>
                                  _toggleResetHaptic(reset, reduceMotion),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 8),
                    _outlinedActionButton(
                      palette: palette,
                      label: _pacerRunning
                          ? 'Pause pacer'
                          : 'Start silent pacer',
                      icon: _pacerRunning
                          ? CupertinoIcons.pause_circle
                          : CupertinoIcons.waveform_path,
                      onTap: () => _toggleSilentPacer(reset, reduceMotion),
                    ),
                    if (_voiceStatus != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _voiceStatus!,
                        style: TextStyle(
                          fontFamily: 'JetBrains Mono',
                          fontSize: 12,
                          color: _hex(palette.accentPrimary),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    HorizonPacerBar(
                      reset: reset,
                      elapsedMs: _pacerElapsedMs,
                      isActive:
                          _pacerRunning || _voicePlaying || _hapticEnabled,
                      reduceMotion: reduceMotion,
                      cadenceLabel: _cadenceLabel(reset.hapticPattern),
                      durationLabel: durLabel,
                      trackColor: _hex(palette.canvas),
                      borderColor: _hex(palette.controlBorder),
                      fillColor: _hex(palette.accentSecondary),
                      labelColor: _hex(palette.secondaryText),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'TRANSCRIPT (READABLE MUTED)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                  color: _hex(palette.secondaryText),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                reset.transcript,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.6,
                  color: _hex(palette.primaryText),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: _hex(palette.inset),
                  borderRadius: BorderRadius.circular(_radiusSm),
                ),
                child: _labeledLine(
                  palette,
                  'Physiological mechanism',
                  '${_mechanismLabel(reset.evidenceMechanism)}. ${reset.subtitle}.',
                  labelColor: _hex(palette.accentSecondary),
                ),
              ),
              const SizedBox(height: 10),
              _amberRuleInset(
                palette: palette,
                title: 'Skeptic note',
                body: reset.skepticNote,
              ),
              const SizedBox(height: 10),
              _outlinedActionButton(
                palette: palette,
                label: 'View cited study',
                icon: CupertinoIcons.arrow_up_right_square,
                onTap: () => _openExternal(reset.citationUrl),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPrepAndShield(ChairsidePalette palette, bool compact) {
    final scripts = widget.seedBundle.scripts;
    final prompts = widget.seedBundle.stillUsPrompts;
    final stillUs = prompts[_stillUsIndex % prompts.length];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _paperCard(
          palette,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Clinic Visit Checklist',
                style: TextStyle(
                  fontFamily: 'Newsreader',
                  fontSize: 24,
                  fontWeight: FontWeight.w500,
                  color: _hex(palette.primaryText),
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 5,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(
                    CupertinoIcons.lock_fill,
                    size: 13,
                    color: _hex(palette.accentSecondary),
                  ),
                  Text(
                    'Stored only on this iPhone/iPad',
                    style: TextStyle(
                      fontFamily: 'JetBrains Mono',
                      fontSize: 12,
                      color: _hex(palette.accentSecondary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (_resolvedSavedStories.isNotEmpty) ...[
                _notebookSection(
                  palette: palette,
                  heading: 'Saved dispatches (${_resolvedSavedStories.length})',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final savedStory in _resolvedSavedStories)
                        Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: _hex(palette.canvas),
                            borderRadius: BorderRadius.circular(_radiusSm),
                            border: Border.all(
                              color: _hex(palette.controlBorder),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (savedStory.retracted ||
                                  _state.retractedStoryIds.contains(
                                    savedStory.id,
                                  )) ...[
                                _stampBadge(
                                  label: 'Retracted',
                                  color: _hex(palette.statusPaused),
                                  borderWidth: _borderWidth(palette),
                                ),
                                const SizedBox(height: 6),
                              ],
                              Text(
                                savedStory.headline,
                                style: TextStyle(
                                  fontFamily: 'Newsreader',
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                  color: _hex(palette.primaryText),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                (savedStory.retracted ||
                                        _state.retractedStoryIds.contains(
                                          savedStory.id,
                                        ))
                                    ? (savedStory.correctionNote ??
                                          'Retracted dispatch.')
                                    : savedStory.whyItMatters,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: _hex(palette.secondaryText),
                                ),
                              ),
                              const SizedBox(height: 6),
                              _outlinedActionButton(
                                palette: palette,
                                label: 'Remove saved',
                                icon: CupertinoIcons.bookmark_fill,
                                minHeight: 44,
                                onTap: () => _toggleBookmarkStory(savedStory),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              _notebookSection(
                palette: palette,
                heading: 'Questions for the oncologist',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_state.questions.isEmpty)
                      Text(
                        'No saved questions yet. Add one below or tap Add question to Visit Prep on any dispatch.',
                        style: TextStyle(
                          fontSize: 14,
                          color: _hex(palette.secondaryText),
                        ),
                      )
                    else
                      for (var i = 0; i < _state.questions.length; i++)
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: _hex(palette.controlBorder)
                                    .withValues(alpha: 0.35),
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              CupertinoButton(
                                padding: const EdgeInsets.all(6),
                                minimumSize: const Size(44, 44),
                                onPressed: () {
                                  setState(() {
                                    if (!_checkedQuestionIndices.add(i)) {
                                      _checkedQuestionIndices.remove(i);
                                    }
                                  });
                                  unawaited(_persistState());
                                },
                                child: Icon(
                                  _checkedQuestionIndices.contains(i)
                                      ? CupertinoIcons.checkmark_circle_fill
                                      : CupertinoIcons.circle,
                                  size: 20,
                                  color: _hex(palette.accentSecondary),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  _state.questions[i],
                                  style: TextStyle(
                                    fontSize: 14,
                                    decoration:
                                        _checkedQuestionIndices.contains(i)
                                        ? TextDecoration.lineThrough
                                        : null,
                                    color: _hex(palette.primaryText),
                                  ),
                                ),
                              ),
                              Semantics(
                                button: true,
                                label: 'Remove question ${i + 1}',
                                child: CupertinoButton(
                                  padding: const EdgeInsets.all(6),
                                  minimumSize: const Size(44, 44),
                                  onPressed: () {
                                    setState(() {
                                      _state = _sm.removeQuestionAt(_state, i);
                                      final updatedChecked = <int>{};
                                      for (final idx
                                          in _checkedQuestionIndices) {
                                        if (idx < i) updatedChecked.add(idx);
                                        if (idx > i) {
                                          updatedChecked.add(idx - 1);
                                        }
                                      }
                                      _checkedQuestionIndices
                                        ..clear()
                                        ..addAll(updatedChecked);
                                    });
                                    unawaited(_persistState());
                                  },
                                  child: Icon(
                                    CupertinoIcons.trash,
                                    size: 18,
                                    color: _hex(palette.secondaryText),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    const SizedBox(height: 10),
                    CupertinoTextField(
                      controller: _questionController,
                      maxLength: ChairsideState.maxQuestionRunes,
                      placeholder: 'Add one question (max 280 chars)',
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _hex(palette.canvas),
                        borderRadius: BorderRadius.circular(_radiusSm),
                        border: Border.all(
                          color: _hex(palette.controlBorder),
                          width: _borderWidth(palette),
                        ),
                      ),
                      style: TextStyle(color: _hex(palette.primaryText)),
                    ),
                    const SizedBox(height: 8),
                    _outlinedActionButton(
                      palette: palette,
                      label: 'Save question',
                      icon: CupertinoIcons.plus_circle,
                      onTap: () {
                        final text = _questionController.text.trim();
                        if (text.isEmpty ||
                            text.runes.length >
                                ChairsideState.maxQuestionRunes) {
                          return;
                        }
                        setState(() {
                          _state = _sm.addQuestion(_state, text);
                          _questionController.clear();
                        });
                        unawaited(_persistState());
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              _notebookSection(
                palette: palette,
                heading: 'Symptoms and dates since last visit',
                child: CupertinoTextField(
                  controller: _visitNotesController,
                  minLines: 2,
                  maxLines: 5,
                  placeholder: 'Note mild symptoms, fever readings, or dates before clinic morning.',
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _hex(palette.canvas),
                    borderRadius: BorderRadius.circular(_radiusSm),
                    border: Border.all(
                      color: _hex(palette.controlBorder),
                      width: _borderWidth(palette),
                    ),
                  ),
                  style: TextStyle(
                    fontSize: 14,
                    color: _hex(palette.primaryText),
                  ),
                  onChanged: (value) {
                    _state = _state.copyWith(visitNotes: value);
                    _schedulePersistState();
                  },
                ),
              ),
              const SizedBox(height: 12),
              _notebookSection(
                palette: palette,
                heading: 'Meds and logistics to ask about',
                child: CupertinoTextField(
                  controller: _medsController,
                  minLines: 2,
                  maxLines: 5,
                  placeholder: 'Clinic signatures for forms, refill dates, pharmacy delays, or parking passes.',
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _hex(palette.canvas),
                    borderRadius: BorderRadius.circular(_radiusSm),
                    border: Border.all(
                      color: _hex(palette.controlBorder),
                      width: _borderWidth(palette),
                    ),
                  ),
                  style: TextStyle(
                    fontSize: 14,
                    color: _hex(palette.primaryText),
                  ),
                  onChanged: (value) {
                    _medsAndLogistics = value;
                    _schedulePersistState();
                  },
                ),
              ),
              const SizedBox(height: 12),
              _notebookSection(
                palette: palette,
                heading: 'Two things today',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CupertinoTextField(
                      controller: _urgentOneController,
                      placeholder: 'Urgent item 1 (optional)',
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _hex(palette.canvas),
                        borderRadius: BorderRadius.circular(_radiusSm),
                        border: Border.all(
                          color: _hex(palette.controlBorder),
                          width: _borderWidth(palette),
                        ),
                      ),
                      style: TextStyle(
                        fontSize: 14,
                        color: _hex(palette.primaryText),
                      ),
                      onChanged: (_) => _updateTriageFromControllers(),
                    ),
                    const SizedBox(height: 8),
                    CupertinoTextField(
                      controller: _urgentTwoController,
                      placeholder: 'Urgent item 2 (optional)',
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _hex(palette.canvas),
                        borderRadius: BorderRadius.circular(_radiusSm),
                        border: Border.all(
                          color: _hex(palette.controlBorder),
                          width: _borderWidth(palette),
                        ),
                      ),
                      style: TextStyle(
                        fontSize: 14,
                        color: _hex(palette.primaryText),
                      ),
                      onChanged: (_) => _updateTriageFromControllers(),
                    ),
                    const SizedBox(height: 8),
                    CupertinoTextField(
                      controller: _delegateController,
                      placeholder: 'Delegate to someone else (optional)',
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _hex(palette.canvas),
                        borderRadius: BorderRadius.circular(_radiusSm),
                        border: Border.all(
                          color: _hex(palette.controlBorder),
                          width: _borderWidth(palette),
                        ),
                      ),
                      style: TextStyle(
                        fontSize: 14,
                        color: _hex(palette.primaryText),
                      ),
                      onChanged: (_) => _updateTriageFromControllers(),
                    ),
                    const SizedBox(height: 8),
                    CupertinoTextField(
                      controller: _leaveUndoneController,
                      placeholder: AppCopy.leaveUndoneLabel,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _hex(palette.canvas),
                        borderRadius: BorderRadius.circular(_radiusSm),
                        border: Border.all(
                          color: _hex(palette.controlBorder),
                          width: _borderWidth(palette),
                        ),
                      ),
                      style: TextStyle(
                        fontSize: 14,
                        color: _hex(palette.primaryText),
                      ),
                      onChanged: (_) => _updateTriageFromControllers(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _primaryActionButton(
                palette: palette,
                label: _isExportingPdf
                    ? 'Preparing PDF...'
                    : 'Export 1-page print PDF',
                icon: CupertinoIcons.printer,
                onTap: _isExportingPdf ? () {} : _exportVisitPrepPdf,
              ),
              if (_pdfStatus != null) ...[
                const SizedBox(height: 8),
                Text(
                  _pdfStatus!,
                  style: TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontSize: 12,
                    color: _hex(palette.secondaryText),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Boundary Shield',
          style: TextStyle(
            fontFamily: 'Newsreader',
            fontSize: 24,
            fontWeight: FontWeight.w500,
            color: _hex(palette.primaryText),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Ready-to-send text replies for fielding group texts without guilt. '
          'Customize placeholders locally below.',
          style: TextStyle(fontSize: 14, color: _hex(palette.secondaryText)),
        ),
        const SizedBox(height: 10),
        _paperCard(
          palette,
          inset: true,
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _tokenField(
                      palette,
                      'Name',
                      _nameTokenController,
                      placeholder: 'Recipient',
                    ),
                    const SizedBox(height: 8),
                    _tokenField(palette, 'Partner', _partnerTokenController),
                    const SizedBox(height: 8),
                    _tokenField(
                      palette,
                      'Helper',
                      _helperTokenController,
                      placeholder: 'Point person',
                    ),
                    const SizedBox(height: 8),
                    _tokenField(palette, 'Day', _dayTokenController),
                  ],
                )
              : Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _tokenField(
                            palette,
                            'Name',
                            _nameTokenController,
                            placeholder: 'Recipient',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _tokenField(
                            palette,
                            'Partner',
                            _partnerTokenController,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _tokenField(
                            palette,
                            'Helper',
                            _helperTokenController,
                            placeholder: 'Point person',
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _tokenField(
                            palette,
                            'Day',
                            _dayTokenController,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
        ),
        for (final script in scripts) ...[
          _paperCard(
            palette,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  script.title,
                  style: TextStyle(
                    fontFamily: 'Newsreader',
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: _hex(palette.primaryText),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: _hex(palette.inset),
                    borderRadius: BorderRadius.circular(_radiusSm),
                  ),
                  child: Text(
                    _sm.interpolateScript(_state, script.body),
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: _hex(palette.primaryText),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                if (compact)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _outlinedActionButton(
                        palette: palette,
                        label: _copiedScriptIds.contains(script.id)
                            ? 'Copied reply'
                            : 'Copy text reply',
                        icon: CupertinoIcons.doc_on_doc,
                        onTap: () async {
                          final text = _sm.interpolateScript(
                            _state,
                            script.body,
                          );
                          await Clipboard.setData(ClipboardData(text: text));
                          if (mounted) {
                            setState(() {
                              _copiedScriptIds.add(script.id);
                              _copiedNoticeScriptId = script.id;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 8),
                      _outlinedActionButton(
                        palette: palette,
                        label: 'Share...',
                        icon: CupertinoIcons.share,
                        onTap: () async {
                          final text = _sm.interpolateScript(
                            _state,
                            script.body,
                          );
                          await widget.hostBridge.share(text);
                        },
                      ),
                    ],
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: _outlinedActionButton(
                          palette: palette,
                          label: _copiedScriptIds.contains(script.id)
                              ? 'Copied reply'
                              : 'Copy text reply',
                          icon: CupertinoIcons.doc_on_doc,
                          onTap: () async {
                            final text = _sm.interpolateScript(
                              _state,
                              script.body,
                            );
                            await Clipboard.setData(ClipboardData(text: text));
                            if (mounted) {
                              setState(() {
                                _copiedScriptIds.add(script.id);
                                _copiedNoticeScriptId = script.id;
                              });
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      _outlinedActionButton(
                        palette: palette,
                        label: 'Share...',
                        icon: CupertinoIcons.share,
                        onTap: () async {
                          final text = _sm.interpolateScript(
                            _state,
                            script.body,
                          );
                          await widget.hostBridge.share(text);
                        },
                      ),
                    ],
                  ),
                if (_copiedNoticeScriptId == script.id) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Copied to clipboard.',
                    style: TextStyle(
                      fontFamily: 'JetBrains Mono',
                      fontSize: 12,
                      color: _hex(palette.accentSecondary),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        _paperCard(
          palette,
          inset: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'STILL US - ${stillUs.minutes} MIN (${_stillUsIndex + 1}/${prompts.length})',
                style: TextStyle(
                  fontFamily: 'JetBrains Mono',
                  fontSize: 12,
                  color: _hex(palette.accentPrimary),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                stillUs.title,
                style: TextStyle(
                  fontFamily: 'Newsreader',
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                  color: _hex(palette.primaryText),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                stillUs.body,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: _hex(palette.primaryText),
                ),
              ),
              const SizedBox(height: 10),
              _outlinedActionButton(
                palette: palette,
                label: 'Next prompt',
                icon: CupertinoIcons.arrow_right,
                onTap: () => setState(
                  () => _stillUsIndex = (_stillUsIndex + 1) % prompts.length,
                ),
              ),
            ],
          ),
        ),
        if (compact) const SizedBox(height: 8),
      ],
    );
  }

  Widget _tokenField(
    ChairsidePalette palette,
    String keyName,
    TextEditingController controller, {
    String? placeholder,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '[$keyName]',
          style: TextStyle(
            fontFamily: 'JetBrains Mono',
            fontSize: 12,
            color: _hex(palette.secondaryText),
          ),
        ),
        const SizedBox(height: 4),
        CupertinoTextField(
          controller: controller,
          placeholder: placeholder ?? keyName,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: _hex(palette.canvas),
            borderRadius: BorderRadius.circular(_radiusSm),
            border: Border.all(
              color: _hex(palette.controlBorder),
              width: _borderWidth(palette),
            ),
          ),
          style: TextStyle(fontSize: 14, color: _hex(palette.primaryText)),
          onChanged: (value) {
            setState(() {
              _state = _sm.updateScriptToken(_state, keyName, value);
              _copiedScriptIds.clear();
              _copiedNoticeScriptId = null;
            });
            _schedulePersistState();
          },
        ),
      ],
    );
  }

  Widget _buildBottomDock(ChairsidePalette palette) {
    const items = <(int, String, IconData, IconData)>[
      (0, AppCopy.pillarToday, CupertinoIcons.book, CupertinoIcons.book_fill),
      (
        1,
        AppCopy.pillarLifelines,
        CupertinoIcons.archivebox,
        CupertinoIcons.archivebox_fill,
      ),
      (
        2,
        AppCopy.pillarResets,
        CupertinoIcons.waveform_path,
        CupertinoIcons.waveform_path,
      ),
      (
        3,
        AppCopy.pillarPrepAndShield,
        CupertinoIcons.doc_text,
        CupertinoIcons.doc_text_fill,
      ),
    ];
    final orderedIndices = _state.comfort.dockHandedness == DockHandedness.right
        ? const [0, 1, 2, 3]
        : const [3, 2, 1, 0];

    return Container(
      decoration: BoxDecoration(
        color: _hex(palette.dock),
        border: Border(
          top: BorderSide(
            color: _hex(palette.controlBorder),
            width: _borderWidth(palette),
          ),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(
        children: [
          for (final idx in orderedIndices)
            Expanded(
              child: Semantics(
                button: true,
                selected: _pillarIndex == idx,
                label: items[idx].$2,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: 56,
                    minWidth: 56,
                  ),
                  child: CupertinoButton(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 6,
                    ),
                    onPressed: () => _selectPillar(idx),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _pillarIndex == idx ? items[idx].$4 : items[idx].$3,
                          size: 20,
                          color: _pillarIndex == idx
                              ? _hex(palette.accentPrimary)
                              : _hex(palette.secondaryText),
                        ),
                        const SizedBox(height: 3),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            items[idx].$2,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: _pillarIndex == idx
                                  ? _hex(palette.accentPrimary)
                                  : _hex(palette.secondaryText),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildNoticeBanner({
    required ChairsidePalette palette,
    required String message,
    String? copyText,
    required VoidCallback onDismiss,
  }) {
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _hex(palette.inset),
          borderRadius: BorderRadius.circular(_radiusSm),
          border: Border.all(color: _hex(palette.accentPrimary), width: 1.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              message,
              style: TextStyle(
                fontSize: 13,
                color: _hex(palette.primaryText),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (copyText != null)
                  _outlinedActionButton(
                    palette: palette,
                    label: 'Copy link',
                    icon: CupertinoIcons.doc_on_clipboard,
                    minHeight: 44,
                    onTap: () => unawaited(
                      Clipboard.setData(ClipboardData(text: copyText)),
                    ),
                  ),
                _outlinedActionButton(
                  palette: palette,
                  label: 'Dismiss',
                  minHeight: 44,
                  onTap: onDismiss,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSheetOverlay(ChairsidePalette palette, bool compact) {
    final isAbout = _sheet == _UtilitySheet.aboutComfort;
    final viewInsetsBottom = MediaQuery.viewInsetsOf(context).bottom;
    void closeSheet() => setState(() => _sheet = _UtilitySheet.none);
    return Stack(
      children: [
        Positioned.fill(
          child: Semantics(
            button: true,
            label: 'Close sheet',
            onTap: closeSheet,
            child: GestureDetector(
              key: const ValueKey<String>('sheet-backdrop'),
              behavior: HitTestBehavior.opaque,
              onTap: closeSheet,
              child: const ColoredBox(color: Color(0x88000000)),
            ),
          ),
        ),
        SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SingleChildScrollView(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: closeSheet,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      16,
                      16,
                      16 + viewInsetsBottom,
                    ),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {},
                      child: Semantics(
                        scopesRoute: true,
                        explicitChildNodes: true,
                        child: Container(
                          decoration: BoxDecoration(
                            color: _hex(palette.sheet),
                            borderRadius: BorderRadius.circular(_radiusMd),
                            border: Border.all(
                              color: _hex(palette.controlBorder),
                              width: _borderWidth(palette),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Container(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  12,
                                  12,
                                  12,
                                ),
                                decoration: BoxDecoration(
                                  color: _hex(palette.dock),
                                  borderRadius: const BorderRadius.only(
                                    topLeft: Radius.circular(_radiusMd),
                                    topRight: Radius.circular(_radiusMd),
                                  ),
                                  border: Border(
                                    bottom: BorderSide(
                                      color: _hex(palette.controlBorder),
                                      width: _borderWidth(palette),
                                    ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        isAbout
                                            ? 'About & Reading Comfort'
                                            : '988 & Support',
                                        style: TextStyle(
                                          fontFamily: 'Newsreader',
                                          fontSize: 20,
                                          fontWeight: FontWeight.w600,
                                          color: _hex(palette.primaryText),
                                        ),
                                      ),
                                    ),
                                    Semantics(
                                      button: true,
                                      label: 'Close sheet',
                                      child: Container(
                                        constraints: const BoxConstraints(
                                          minHeight: 48,
                                          minWidth: 48,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _hex(palette.card),
                                          borderRadius: BorderRadius.circular(
                                            _radiusSm,
                                          ),
                                          border: Border.all(
                                            color: _hex(palette.controlBorder),
                                            width: _borderWidth(palette),
                                          ),
                                        ),
                                        child: CupertinoButton(
                                          padding: EdgeInsets.zero,
                                          onPressed: closeSheet,
                                          child: Icon(
                                            CupertinoIcons.xmark,
                                            size: 20,
                                            color: _hex(palette.primaryText),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    if (_externalLinkNotice != null)
                                      _buildNoticeBanner(
                                        palette: palette,
                                        message: _externalLinkNotice!,
                                        copyText: _externalLinkUrl,
                                        onDismiss: () => setState(() {
                                          _externalLinkNotice = null;
                                          _externalLinkUrl = null;
                                        }),
                                      ),
                                    if (isAbout)
                                      ..._aboutComfortBody(palette, compact)
                                    else
                                      ..._supportSheetBody(palette),
                                    const SizedBox(height: 16),
                                    _primaryActionButton(
                                      palette: palette,
                                      label: 'Close',
                                      onTap: closeSheet,
                                    ),
                                  ],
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
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _aboutComfortBody(ChairsidePalette palette, bool compact) {
    return [
      Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: _hex(palette.card),
          borderRadius: BorderRadius.circular(_radiusXs),
          border: Border.all(
            color: _hex(palette.controlBorder),
            width: _borderWidth(palette),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          decoration: BoxDecoration(
            border: Border.all(
              color: _hex(palette.controlBorder),
              width: _borderWidth(palette),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                'EX LIBRIS - CHAIRSIDE',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'JetBrains Mono',
                  fontSize: 11,
                  letterSpacing: 0.8,
                  color: _hex(palette.secondaryText),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                AppCopy.dedicationHeading,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Newsreader',
                  fontStyle: FontStyle.italic,
                  fontSize: 22,
                  fontWeight: FontWeight.w500,
                  color: _hex(palette.primaryText),
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                width: 48,
                height: 1,
                color: _hex(palette.accentPrimary),
              ),
              const SizedBox(height: 12),
              Text(
                AppCopy.dedicationParagraphOne,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.55,
                  color: _hex(palette.primaryText),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                AppCopy.dedicationParagraphTwo,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.55,
                  color: _hex(palette.secondaryText),
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 18),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 8,
        runSpacing: 2,
        children: [
          Text(
            'COMFORT TEXT SCALE',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
              color: _hex(palette.primaryText),
            ),
          ),
          Text(
            'Dynamic Type up to 3.1x',
            style: TextStyle(
              fontFamily: 'JetBrains Mono',
              fontSize: 12,
              color: _hex(palette.secondaryText),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      _buildScaleSelector(palette, compact),
      const SizedBox(height: 16),
      Text(
        'PALETTE OVERRIDE',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
          color: _hex(palette.primaryText),
        ),
      ),
      const SizedBox(height: 8),
      _buildPaletteSelector(palette, compact),
      const SizedBox(height: 16),
      Text(
        'DOCK HANDEDNESS',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
          color: _hex(palette.primaryText),
        ),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _optionButton(
            palette: palette,
            label: 'Right thumb',
            selected: _state.comfort.dockHandedness == DockHandedness.right,
            onTap: () {
              setState(
                () => _state = _sm.updateComfort(
                  _state,
                  _state.comfort.copyWith(dockHandedness: DockHandedness.right),
                ),
              );
              unawaited(_persistState());
            },
          ),
          _optionButton(
            palette: palette,
            label: 'Left thumb',
            selected: _state.comfort.dockHandedness == DockHandedness.left,
            onTap: () {
              setState(
                () => _state = _sm.updateComfort(
                  _state,
                  _state.comfort.copyWith(dockHandedness: DockHandedness.left),
                ),
              );
              unawaited(_persistState());
            },
          ),
        ],
      ),
      const SizedBox(height: 16),
      _paperCard(
        palette,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Quiet, direct support',
              style: TextStyle(
                fontFamily: 'Newsreader',
                fontSize: 19,
                fontWeight: FontWeight.w600,
                color: _hex(palette.primaryText),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${AppCopy.crisis988Label}: ${AppCopy.crisis988Number} (24/7, free, confidential)',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: _hex(palette.primaryText),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${AppCopy.cancerHelplineLabel}: ${AppCopy.cancerHelplineNumber}',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: _hex(palette.primaryText),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              AppCopy.cancerHelplineHours,
              style: TextStyle(
                fontSize: 13,
                color: _hex(palette.secondaryText),
              ),
            ),
          ],
        ),
      ),
      Text(
        AppCopy.nonMedicalDisclaimer,
        style: TextStyle(
          fontSize: 13,
          color: _hex(palette.secondaryText),
          height: 1.5,
        ),
      ),
    ];
  }

  Widget _buildScaleSelector(ChairsidePalette palette, bool compact) {
    const scales = [1.0, 1.2, 1.4];
    void select(double s) {
      setState(
        () => _state = _sm.updateComfort(
          _state,
          _state.comfort.copyWith(comfortScale: s),
        ),
      );
      unawaited(_persistState());
    }

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final s in scales) ...[
            _optionButton(
              palette: palette,
              label: '${s.toStringAsFixed(1)}x',
              mono: true,
              selected: _state.comfort.comfortScale == s,
              onTap: () => select(s),
            ),
            if (s != scales.last) const SizedBox(height: 8),
          ],
        ],
      );
    }
    return Row(
      children: [
        for (final s in scales) ...[
          Expanded(
            child: _optionButton(
              palette: palette,
              label: '${s.toStringAsFixed(1)}x',
              mono: true,
              selected: _state.comfort.comfortScale == s,
              onTap: () => select(s),
            ),
          ),
          if (s != scales.last) const SizedBox(width: 8),
        ],
      ],
    );
  }

  Widget _buildPaletteSelector(ChairsidePalette palette, bool compact) {
    const modes = <(_PaletteMode, String)>[
      (_PaletteMode.auto, 'Auto'),
      (_PaletteMode.daylight, 'Daylight'),
      (_PaletteMode.evening, 'Evening'),
      (_PaletteMode.highContrast, 'High Contrast'),
      (_PaletteMode.highContrastLight, 'High Contrast Light'),
      (_PaletteMode.highContrastDark, 'High Contrast Dark'),
    ];
    void select(_PaletteMode mode) {
      setState(() => _paletteMode = mode);
      unawaited(_persistState());
    }

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final m in modes) ...[
            _optionButton(
              palette: palette,
              label: m.$2,
              selected: _paletteMode == m.$1,
              onTap: () => select(m.$1),
            ),
            if (m != modes.last) const SizedBox(height: 8),
          ],
        ],
      );
    }
    return Column(
      children: [
        for (var i = 0; i < modes.length; i += 2) ...[
          Row(
            children: [
              Expanded(
                child: _optionButton(
                  palette: palette,
                  label: modes[i].$2,
                  selected: _paletteMode == modes[i].$1,
                  onTap: () => select(modes[i].$1),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _optionButton(
                  palette: palette,
                  label: modes[i + 1].$2,
                  selected: _paletteMode == modes[i + 1].$1,
                  onTap: () => select(modes[i + 1].$1),
                ),
              ),
            ],
          ),
          if (i + 2 < modes.length) const SizedBox(height: 8),
        ],
      ],
    );
  }

  List<Widget> _supportSheetBody(ChairsidePalette palette) {
    return [
      _amberRuleInset(
        palette: palette,
        title: 'Urgent medical symptoms',
        body: AppCopy.urgentMedicalGuidance,
      ),
      if (_dialFallbackNumber != null) ...[
        const SizedBox(height: 12),
        Semantics(
          liveRegion: true,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _hex(palette.inset),
              borderRadius: BorderRadius.circular(_radiusSm),
              border: Border.all(
                color: _hex(palette.accentPrimary),
                width: 1.5,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Direct dialing is unavailable on this device. Copy or dial this number:',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: _hex(palette.primaryText),
                  ),
                ),
                const SizedBox(height: 8),
                CupertinoTextField(
                  controller: _dialFallbackController,
                  readOnly: true,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: _hex(palette.canvas),
                    borderRadius: BorderRadius.circular(_radiusSm),
                    border: Border.all(
                      color: _hex(palette.controlBorder),
                      width: _borderWidth(palette),
                    ),
                  ),
                  style: TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: _hex(palette.primaryText),
                  ),
                ),
                const SizedBox(height: 8),
                _outlinedActionButton(
                  palette: palette,
                  label: 'Copy number',
                  icon: CupertinoIcons.doc_on_clipboard,
                  onTap: () {
                    final number = _dialFallbackNumber;
                    if (number != null) {
                      unawaited(Clipboard.setData(ClipboardData(text: number)));
                    }
                  },
                ),
              ],
            ),
          ),
        ),
      ],
      const SizedBox(height: 12),
      _paperCard(
        palette,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '24/7 - CALL OR TEXT',
              style: TextStyle(
                fontFamily: 'JetBrains Mono',
                fontSize: 12,
                color: _hex(palette.accentSecondary),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              AppCopy.crisis988Label,
              style: TextStyle(
                fontFamily: 'Newsreader',
                fontSize: 22,
                fontWeight: FontWeight.w500,
                color: _hex(palette.primaryText),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Free, confidential 24/7 support from a trained counselor. Call or text ${AppCopy.crisis988Number}.',
              style: TextStyle(
                fontSize: 14,
                color: _hex(palette.secondaryText),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _primaryActionButton(
                  palette: palette,
                  label: 'Call 988',
                  icon: CupertinoIcons.phone_fill,
                  onTap: () => _openExternal('tel:988'),
                ),
                _outlinedActionButton(
                  palette: palette,
                  label: 'Text 988',
                  icon: CupertinoIcons.chat_bubble_text,
                  onTap: () => _openExternal('sms:988'),
                ),
              ],
            ),
          ],
        ),
      ),
      _paperCard(
        palette,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'ONCOLOGY SOCIAL WORKERS',
              style: TextStyle(
                fontFamily: 'JetBrains Mono',
                fontSize: 12,
                color: _hex(palette.accentPrimary),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              AppCopy.cancerHelplineLabel,
              style: TextStyle(
                fontFamily: 'Newsreader',
                fontSize: 22,
                fontWeight: FontWeight.w500,
                color: _hex(palette.primaryText),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Call ${AppCopy.cancerHelplineNumber} for navigation and emotional support for either chair. '
              '${AppCopy.cancerHelplineHours}',
              style: TextStyle(
                fontSize: 14,
                color: _hex(palette.secondaryText),
              ),
            ),
            const SizedBox(height: 10),
            _outlinedActionButton(
              palette: palette,
              label: 'Call 888-793-9355',
              icon: CupertinoIcons.phone,
              onTap: () => _openExternal('tel:8887939355'),
            ),
          ],
        ),
      ),
      Text(
        AppCopy.nonMedicalDisclaimer,
        style: TextStyle(
          fontSize: 13,
          color: _hex(palette.secondaryText),
          height: 1.5,
        ),
      ),
    ];
  }

  Widget _paperCard(
    ChairsidePalette palette, {
    required Widget child,
    bool inset = false,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: inset ? _hex(palette.inset) : _hex(palette.card),
        borderRadius: BorderRadius.circular(_radiusSm),
        border: Border.all(
          color: _hex(palette.controlBorder),
          width: _borderWidth(palette),
        ),
      ),
      child: child,
    );
  }

  Widget _amberRuleInset({
    required ChairsidePalette palette,
    required String title,
    required String body,
  }) {
    return ClipRRect(
      borderRadius: const BorderRadius.only(
        topRight: Radius.circular(_radiusSm),
        bottomRight: Radius.circular(_radiusSm),
      ),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _hex(palette.inset),
          border: Border(
            left: BorderSide(color: _hex(palette.accentPrimary), width: 3),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title.toUpperCase(),
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.4,
                color: _hex(palette.accentPrimary),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              body,
              style: TextStyle(
                fontSize: 14,
                height: 1.5,
                color: _hex(palette.primaryText),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _notebookSection({
    required ChairsidePalette palette,
    required String heading,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: _hex(palette.controlBorder).withValues(alpha: 0.55),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            heading.toUpperCase(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.4,
              color: _hex(palette.accentPrimary),
            ),
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }

  Widget _labeledLine(
    ChairsidePalette palette,
    String label,
    String body, {
    Color? labelColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
            color: labelColor ?? _hex(palette.secondaryText),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          body,
          style: TextStyle(
            fontSize: 14,
            height: 1.5,
            color: _hex(palette.primaryText),
          ),
        ),
      ],
    );
  }

  Widget _stampBadge({
    required String label,
    required Color color,
    double borderWidth = 1.0,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(_radiusPill),
        border: Border.all(color: color, width: borderWidth),
      ),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.5,
          color: color,
        ),
      ),
    );
  }

  Widget _pillButton({
    required ChairsidePalette palette,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        decoration: BoxDecoration(
          color: selected ? _hex(palette.accentPrimary) : _hex(palette.card),
          borderRadius: BorderRadius.circular(_radiusPill),
          border: Border.all(
            color: selected
                ? _hex(palette.accentPrimary)
                : _hex(palette.controlBorder),
            width: _borderWidth(palette),
          ),
        ),
        child: CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          onPressed: onTap,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: selected
                  ? _hex(palette.primaryCtaText)
                  : _hex(palette.primaryText),
            ),
          ),
        ),
      ),
    );
  }

  Widget _optionButton({
    required ChairsidePalette palette,
    required String label,
    required bool selected,
    required VoidCallback onTap,
    bool mono = false,
  }) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        decoration: BoxDecoration(
          color: selected ? _hex(palette.accentPrimary) : _hex(palette.card),
          borderRadius: BorderRadius.circular(_radiusSm),
          border: Border.all(
            color: selected
                ? _hex(palette.accentPrimary)
                : _hex(palette.controlBorder),
            width: _borderWidth(palette),
          ),
        ),
        child: CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          onPressed: onTap,
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: mono ? 'JetBrains Mono' : 'Plus Jakarta Sans',
              fontSize: mono ? 14 : 13,
              fontWeight: FontWeight.w600,
              color: selected
                  ? _hex(palette.primaryCtaText)
                  : _hex(palette.primaryText),
            ),
          ),
        ),
      ),
    );
  }

  Widget _primaryActionButton({
    required ChairsidePalette palette,
    required String label,
    required VoidCallback onTap,
    IconData? icon,
  }) {
    final fg = _hex(palette.primaryCtaText);
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      decoration: BoxDecoration(
        color: _hex(palette.accentPrimary),
        borderRadius: BorderRadius.circular(_radiusMd),
      ),
      child: CupertinoButton(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onPressed: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _outlinedActionButton({
    required ChairsidePalette palette,
    required String label,
    required VoidCallback onTap,
    IconData? icon,
    double minHeight = 52,
  }) {
    final fg = _hex(palette.primaryText);
    return Container(
      constraints: BoxConstraints(minHeight: minHeight),
      decoration: BoxDecoration(
        color: _hex(palette.card),
        borderRadius: BorderRadius.circular(_radiusSm),
        border: Border.all(
          color: _hex(palette.controlBorder),
          width: _borderWidth(palette),
        ),
      ),
      child: CupertinoButton(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        onPressed: onTap,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 17, color: _hex(palette.accentPrimary)),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _situationLabel(String slug) => switch (slug) {
    'parked_car_before_clinic' => 'Car before walking in',
    'waiting_on_scan_results' => 'Waiting on scan results',
    'snapped_over_dishes' => 'Snapped over dishes',
    'two_forty_am_doomscroll' => '2:40 AM doomscroll',
    'insurance_hold_music' => 'Insurance hold music',
    'after_bad_news' => 'After hard news',
    'infusion_bay_restless' => 'Infusion chair',
    'guilt_about_taking_a_break' => 'Guilt on a break',
    'sunday_dread' => 'Sunday dread',
    'before_sleep' => 'Before sleep',
    'unsolicited_advice_rage' => 'Unsolicited advice',
    'first_day_home_from_hospital' => 'First day home',
    _ => slug.replaceAll('_', ' '),
  };

  String _mechanismLabel(String wire) => switch (wire) {
    'cyclic_sighing_rct' => 'Cyclic sighing',
    'act_cognitive_defusion' => 'Cognitive defusion',
    'threat_system_compassion' => 'Threat-system reset',
    'cbt_i_stimulus_control' => 'Sleep stimulus control',
    'evening_downshift' => 'Evening downshift',
    'somatic_pmr' => 'Muscle release',
    'dyadic_coping' => 'Partner grounding',
    _ => wire.replaceAll('_', ' '),
  };

  String _fmtSec(int ms) {
    final sec = ms / 1000.0;
    if (sec == sec.roundToDouble()) return '${sec.round()}s';
    return '${sec.toStringAsFixed(1)}s';
  }

  String _cadenceLabel(HapticPattern p) {
    final inLabel = _fmtSec(p.inhaleMs);
    final topLabel = _fmtSec(p.topUpInhaleMs);
    final exLabel = _fmtSec(p.exhaleMs);
    if (p.topUpInhaleMs > 0) {
      return 'HORIZON PACER - $inLabel+$topLabel IN - $exLabel OUT';
    }
    if (p.holdMs > 0) {
      return 'HORIZON PACER - $inLabel IN - ${_fmtSec(p.holdMs)} HOLD - $exLabel OUT';
    }
    return 'HORIZON PACER - $inLabel IN - $exLabel OUT';
  }

  String _formatDuration(int totalSeconds) {
    final mins = totalSeconds ~/ 60;
    final secs = totalSeconds % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }
}

/// Isolated breathing pacer header and bar updated at 10 Hz via [elapsedMs].
final class HorizonPacerBar extends StatelessWidget {
  /// Creates a breathing pacer bar for [reset].
  const HorizonPacerBar({
    required this.reset,
    required this.elapsedMs,
    required this.isActive,
    required this.reduceMotion,
    required this.cadenceLabel,
    required this.durationLabel,
    required this.trackColor,
    required this.borderColor,
    required this.fillColor,
    required this.labelColor,
    super.key,
  });

  /// Selected grounded reset containing the haptic cadence timings.
  final GroundedReset reset;

  /// Elapsed pacer time in milliseconds updated by a 10 Hz timer.
  final ValueNotifier<int> elapsedMs;

  /// Whether voice playback, haptics, or silent pacing is currently active.
  final bool isActive;

  /// Whether reduced-motion accessibility mode is enabled.
  final bool reduceMotion;

  /// Formatted cadence label (for example `HORIZON PACER - 2s+1s IN - 6s OUT`).
  final String cadenceLabel;

  /// Formatted total duration string (`MM:SS`).
  final String durationLabel;

  /// Track background color.
  final Color trackColor;

  /// Track border color.
  final Color borderColor;

  /// Active fill bar color.
  final Color fillColor;

  /// Monospace label color.
  final Color labelColor;

  double _widthFactor(int elapsed) {
    if (reduceMotion) return 0.5;
    if (!isActive) return 0.4;
    final p = reset.hapticPattern;
    final cycleMs =
        p.inhaleMs + p.topUpInhaleMs + p.holdMs + p.exhaleMs + p.pauseMs;
    if (cycleMs <= 0) return 0.5;
    final t = elapsed % cycleMs;
    if (p.topUpInhaleMs > 0) {
      if (t < p.inhaleMs) {
        return 0.28 + 0.46 * (t / p.inhaleMs);
      }
      final afterInhale = t - p.inhaleMs;
      if (afterInhale < p.topUpInhaleMs) {
        final shelfMs = p.topUpInhaleMs * 0.22;
        if (afterInhale < shelfMs) {
          return 0.74;
        }
        final rampSpan = p.topUpInhaleMs - shelfMs;
        return 0.74 + 0.21 * ((afterInhale - shelfMs) / rampSpan);
      }
      final afterTopUp = afterInhale - p.topUpInhaleMs;
      if (afterTopUp < p.holdMs) {
        return 0.95;
      }
      final afterHold = afterTopUp - p.holdMs;
      if (afterHold < p.exhaleMs) {
        return 0.95 - (0.95 - 0.28) * (afterHold / p.exhaleMs);
      }
      return 0.28;
    }
    if (t < p.inhaleMs) {
      return 0.28 + 0.66 * (t / p.inhaleMs);
    }
    final afterInhale = t - p.inhaleMs;
    if (afterInhale < p.holdMs) {
      return 0.94;
    }
    final afterHold = afterInhale - p.holdMs;
    if (afterHold < p.exhaleMs) {
      return 0.94 - (0.94 - 0.28) * (afterHold / p.exhaleMs);
    }
    return 0.28;
  }

  String _formatClock(int totalSeconds) {
    final mins = totalSeconds ~/ 60;
    final secs = totalSeconds % 60;
    return '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: elapsedMs,
      builder: (context, elapsed, _) {
        final elapsedLabel = _formatClock(elapsed ~/ 1000);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              runSpacing: 2,
              children: [
                Text(
                  cadenceLabel,
                  style: TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontSize: 12,
                    color: labelColor,
                  ),
                ),
                Text(
                  '$elapsedLabel / $durationLabel',
                  style: TextStyle(
                    fontFamily: 'JetBrains Mono',
                    fontSize: 12,
                    color: labelColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Semantics(
              label: reduceMotion
                  ? 'Static Horizon Pacer bar for reduced motion'
                  : 'Horizon Pacer breathing bar',
              child: Container(
                height: 12,
                width: double.infinity,
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: trackColor,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: borderColor),
                ),
                child: FractionallySizedBox(
                  widthFactor: _widthFactor(elapsed),
                  child: Container(
                    decoration: BoxDecoration(
                      color: fillColor,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
