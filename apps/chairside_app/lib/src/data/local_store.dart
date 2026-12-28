import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:chairside_core/chairside_core.dart';

/// Persisted on-device user state stored inside the backup-excluded support dir.
final class PersistedChairsideSnapshot {
  /// Creates a persisted snapshot.
  const PersistedChairsideSnapshot({
    required this.state,
    required this.checkedQuestionIndices,
    required this.medsAndLogistics,
    required this.paletteMode,
    this.lastAcceptedPublishedAt,
    this.savedStories = const [],
  });

  /// Canonical state machine snapshot.
  final ChairsideState state;

  /// Indices of checked-off clinic visit questions.
  final Set<int> checkedQuestionIndices;

  /// Free-text meds and logistics notes for clinic day.
  final String medsAndLogistics;

  /// Palette override wire value (`auto`, `daylight`, `evening`, `highContrast`).
  final String paletteMode;

  /// Monotonic anti-rollback watermark of the last verified signed edition.
  final DateTime? lastAcceptedPublishedAt;

  /// Full snapshots of bookmarked stories so saves survive past the 14-day window.
  final List<ResearchStory> savedStories;
}

/// Manages backup-excluded JSON state, cached signed edition, and audio files.
final class ChairsideLocalStore {
  /// Creates a local store rooted at [supportDir] and [cachesDir].
  ChairsideLocalStore({required this.supportDir, required this.cachesDir});

  static const String _stateFilename = 'visit_prep_state.json';
  static const String _editionFilename = 'cached_edition.json';
  static final RegExp _audioFilenamePattern = RegExp(
    r'^[a-z0-9-]+\.[0-9a-f]{12}\.m4a$',
  );

  /// Backup-excluded Application Support subdirectory path.
  final String supportDir;

  /// Backup-excluded Caches subdirectory path.
  final String cachesDir;

  Future<void> _writeChain = Future<void>.value();
  int _tmpSeq = 0;

  File get _stateFile => File('$supportDir/$_stateFilename');
  File get _stateBackupFile => File('$supportDir/$_stateFilename.bak');
  File get _editionFile => File('$supportDir/$_editionFilename');
  Directory get _audioDir => Directory('$cachesDir/audio');

  Future<T> _enqueueWrite<T>(Future<T> Function() op) {
    final next = _writeChain.then((_) => op());
    _writeChain = next.then((_) {}, onError: (_) {});
    return next;
  }

  /// Loads persisted Visit Prep, comfort, and token state, falling back to `.bak` on parse error.
  Future<PersistedChairsideSnapshot?> loadState(
    ChairsideState baseState,
  ) async {
    final primary = await _tryParseSnapshot(_stateFile, baseState);
    if (primary != null) {
      return primary;
    }
    return _tryParseSnapshot(_stateBackupFile, baseState);
  }

  Future<PersistedChairsideSnapshot?> _tryParseSnapshot(
    File file,
    ChairsideState baseState,
  ) async {
    try {
      if (!await file.exists()) return null;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, Object?>) return null;

      final questions = (decoded['questions'] as List<Object?>? ?? const [])
          .whereType<String>()
          .where((q) => q.trim().isNotEmpty)
          .toList(growable: false);
      final checked =
          (decoded['checked_question_indices'] as List<Object?>? ?? const [])
              .whereType<num>()
              .map((n) => n.toInt())
              .where((i) => i >= 0 && i < questions.length)
              .toSet();
      final savedStoriesIds =
          (decoded['saved_story_ids'] as List<Object?>? ?? const [])
              .whereType<String>()
              .toSet();
      final savedStories = <ResearchStory>[];
      final rawSavedSnapshots = decoded['saved_stories'];
      if (rawSavedSnapshots is List<Object?>) {
        for (final raw in rawSavedSnapshots) {
          if (raw is Map<Object?, Object?>) {
            try {
              savedStories.add(
                ResearchStory.fromJson(Map<String, Object?>.from(raw)),
              );
            } catch (_) {
              // Skip individual malformed snapshot entries while preserving user state.
            }
          }
        }
      }
      final savedLifelines =
          (decoded['saved_lifeline_ids'] as List<Object?>? ?? const [])
              .whereType<String>()
              .toSet();
      final rawTokens = decoded['token_values'];
      final tokens = <String, String>{...baseState.tokenValues};
      if (rawTokens is Map<Object?, Object?>) {
        for (final key in const ['Name', 'Partner', 'Day']) {
          final v = rawTokens[key];
          if (v is String) tokens[key] = v;
        }
      }
      final rawScale = (decoded['comfort_scale'] as num?)?.toDouble() ?? 1.0;
      const allowedScales = [1.0, 1.2, 1.4];
      final scale = allowedScales.contains(rawScale) ? rawScale : 1.0;
      final handWire = decoded['dock_handedness'] as String? ?? 'right';
      final handedness = handWire == 'left'
          ? DockHandedness.left
          : DockHandedness.right;
      final paletteMode = decoded['palette_mode'] as String? ?? 'auto';
      final lens = PerspectiveLens.fromWire(decoded['lens'] as String?);
      final includeKids = decoded['include_kids_programs'] as bool? ?? false;
      final visitNotes = decoded['visit_notes'] as String? ?? '';
      final medsAndLogistics = decoded['meds_and_logistics'] as String? ?? '';
      final rawPublished = decoded['last_accepted_published_at'] as String?;
      final lastAccepted = rawPublished != null
          ? DateTime.tryParse(rawPublished)?.toUtc()
          : null;

      return PersistedChairsideSnapshot(
        state: baseState.copyWith(
          lens: lens,
          includeKidsPrograms: includeKids,
          savedStoryIds: savedStoriesIds,
          savedLifelineIds: savedLifelines,
          questions: questions,
          visitNotes: visitNotes,
          tokenValues: tokens,
          comfort: baseState.comfort.copyWith(
            comfortScale: scale,
            dockHandedness: handedness,
          ),
        ),
        checkedQuestionIndices: checked,
        medsAndLogistics: medsAndLogistics,
        paletteMode: paletteMode,
        lastAcceptedPublishedAt: lastAccepted,
        savedStories: savedStories,
      );
    } catch (_) {
      return null;
    }
  }

  /// Atomically writes user state inside the backup-excluded support folder via FIFO queue.
  Future<void> saveState(PersistedChairsideSnapshot snapshot) =>
      _enqueueWrite(() async {
        try {
          final payload = <String, Object?>{
            'questions': snapshot.state.questions,
            'checked_question_indices': snapshot.checkedQuestionIndices.toList()
              ..sort(),
            'visit_notes': snapshot.state.visitNotes,
            'meds_and_logistics': snapshot.medsAndLogistics,
            'saved_story_ids': snapshot.state.savedStoryIds.toList()..sort(),
            'saved_stories': snapshot.savedStories
                .map((s) => s.toJson())
                .toList(growable: false),
            'saved_lifeline_ids': snapshot.state.savedLifelineIds.toList()
              ..sort(),
            'token_values': snapshot.state.tokenValues,
            'lens': snapshot.state.lens.wireValue,
            'include_kids_programs': snapshot.state.includeKidsPrograms,
            'palette_mode': snapshot.paletteMode,
            'comfort_scale': snapshot.state.comfort.comfortScale,
            'dock_handedness': snapshot.state.comfort.dockHandedness.name,
            if (snapshot.lastAcceptedPublishedAt != null)
              'last_accepted_published_at': snapshot.lastAcceptedPublishedAt!
                  .toUtc()
                  .toIso8601String(),
          };
          await _writeAtomic(
            _stateFile,
            utf8.encode(jsonEncode(payload)),
            keepBackup: true,
          );
        } catch (_) {
          // Best-effort local persistence in read-only or sandboxed test runs.
        }
      });

  /// Loads and Ed25519-verifies the cached edition envelope from disk.
  Future<EditionPayload?> loadCachedEdition(EditionVerifier verifier) async {
    try {
      if (!await _editionFile.exists()) return null;
      final bytes = await _editionFile.readAsBytes();
      return await verifier.verifyAndDecode(rawEnvelopeBytes: bytes);
    } catch (_) {
      return null;
    }
  }

  /// Atomically caches verified signed edition envelope bytes.
  Future<void> saveCachedEditionBytes(Uint8List rawEnvelopeBytes) =>
      _enqueueWrite(() async {
        try {
          await _writeAtomic(_editionFile, rawEnvelopeBytes);
        } catch (_) {
          // Ignore write failures cleanly when local storage is unavailable.
        }
      });

  /// Extracts a safe allowlisted audio filename from an `/audio/v1/...` URL.
  String? audioFilenameForUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.pathSegments.isEmpty) return null;
    final name = uri.pathSegments.last;
    return _audioFilenamePattern.hasMatch(name) ? name : null;
  }

  /// Returns a cached `.m4a` path if present and its SHA-256 matches.
  Future<String?> verifiedCachedAudioPath({
    required ResetAudioAsset asset,
    required EditionVerifier verifier,
  }) async {
    try {
      final filename = audioFilenameForUrl(asset.url);
      if (filename == null) return null;
      final file = File('${_audioDir.path}/$filename');
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      final ok = await verifier.verifyAudioBytes(bytes, asset.sha256);
      if (!ok) {
        await file.delete();
        return null;
      }
      return file.path;
    } catch (_) {
      return null;
    }
  }

  /// Writes SHA-256-verified `.m4a` bytes into the backup-excluded audio cache.
  Future<String?> saveVerifiedAudio({
    required ResetAudioAsset asset,
    required Uint8List bytes,
  }) => _enqueueWrite(() async {
    try {
      final filename = audioFilenameForUrl(asset.url);
      if (filename == null) return null;
      final file = File('${_audioDir.path}/$filename');
      await _writeAtomic(file, bytes);
      return file.path;
    } catch (_) {
      return null;
    }
  });

  Future<void> _writeAtomic(
    File target,
    List<int> bytes, {
    bool keepBackup = false,
  }) async {
    await target.parent.create(recursive: true);
    final tmp = File(
      '${target.path}.${DateTime.now().microsecondsSinceEpoch}.${_tmpSeq++}.tmp',
    );
    await tmp.writeAsBytes(bytes, flush: true);
    if (keepBackup && await target.exists()) {
      final bak = File('${target.path}.bak');
      await target.copy(bak.path);
    }
    await tmp.rename(target.path);
  }
}
