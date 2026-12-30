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
  ChairsideLocalStore({
    required this.supportDir,
    required this.cachesDir,
    this.onWriteError,
  });

  static const String _stateFilename = 'visit_prep_state.json';
  static const String _editionFilename = 'cached_edition.json';
  static const String _editionEtagFilename = 'cached_edition.etag';
  static const String _audioIndexFilename = 'audio_verify_index.json';
  static final RegExp _audioFilenamePattern = RegExp(
    r'^[a-z0-9-]+\.[0-9a-f]{12}\.m4a$',
  );

  /// Backup-excluded Application Support subdirectory path.
  final String supportDir;

  /// Backup-excluded Caches subdirectory path.
  final String cachesDir;

  /// Optional callback invoked when a local file write fails.
  final void Function(String operation, Object error)? onWriteError;

  Future<void> _writeChain = Future<void>.value();
  int _tmpSeq = 0;
  Map<String, _AudioVerifyEntry>? _audioIndex;
  bool _audioIndexLoaded = false;

  File get _stateFile => File('$supportDir/$_stateFilename');
  File get _stateBackupFile => File('$supportDir/$_stateFilename.bak');
  File get _editionFile => File('$supportDir/$_editionFilename');
  File get _editionEtagFile => File('$supportDir/$_editionEtagFilename');
  File get _audioIndexFile => File('$cachesDir/$_audioIndexFilename');
  Directory get _audioDir => Directory('$cachesDir/audio');

  Future<T> _enqueueWrite<T>(Future<T> Function() op) {
    final next = _writeChain.then((_) => op());
    _writeChain = next.then((_) {}, onError: (_) {});
    return next;
  }

  /// Loads persisted Visit Prep, comfort, triage, and token state, falling back to `.bak` on parse error.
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
        for (final key in const ['Name', 'Partner', 'Helper', 'Day']) {
          final v = rawTokens[key];
          if (v is String) tokens[key] = v;
        }
      }
      final rawTriage = decoded['triage'];
      var triage = baseState.triage;
      if (rawTriage is Map<Object?, Object?>) {
        final urgent = (rawTriage['urgent_items'] as List<Object?>? ?? const [])
            .whereType<String>()
            .map((item) => item.trim())
            .where((item) => item.isNotEmpty)
            .take(ChairsideState.maxUrgentItems)
            .toList(growable: false);
        final delegate = (rawTriage['delegate_item'] as String? ?? '').trim();
        final leaveUndone = (rawTriage['leave_undone_item'] as String? ?? '')
            .trim();
        triage = TwoThingsTriage(
          urgentItems: urgent,
          delegateItem: delegate,
          leaveUndoneItem: leaveUndone,
        );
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
          triage: triage,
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
  ///
  /// Returns `true` when the write succeeds and `false` if persistence failed.
  Future<bool> saveState(PersistedChairsideSnapshot snapshot) =>
      _enqueueWrite(() async {
        try {
          final payload = <String, Object?>{
            'questions': snapshot.state.questions,
            'checked_question_indices': snapshot.checkedQuestionIndices.toList()
              ..sort(),
            'visit_notes': snapshot.state.visitNotes,
            'meds_and_logistics': snapshot.medsAndLogistics,
            'triage': <String, Object?>{
              'urgent_items': snapshot.state.triage.urgentItems
                  .map((item) => item.trim())
                  .where((item) => item.isNotEmpty)
                  .take(ChairsideState.maxUrgentItems)
                  .toList(growable: false),
              'delegate_item': snapshot.state.triage.delegateItem.trim(),
              'leave_undone_item': snapshot.state.triage.leaveUndoneItem.trim(),
            },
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
          return true;
        } catch (error) {
          onWriteError?.call('saveState', error);
          return false;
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

  /// Loads the cached `ETag` matching `cached_edition.json`, if present.
  Future<String?> loadCachedEditionEtag() async {
    try {
      if (!await _editionFile.exists() || !await _editionEtagFile.exists()) {
        return null;
      }
      final raw = (await _editionEtagFile.readAsString()).trim();
      return raw.isEmpty ? null : raw;
    } catch (_) {
      return null;
    }
  }

  /// Atomically caches verified signed edition envelope bytes and optional HTTP [etag].
  ///
  /// Returns `true` when the write succeeds and `false` if caching failed.
  Future<bool> saveCachedEditionBytes(
    Uint8List rawEnvelopeBytes, {
    String? etag,
  }) => _enqueueWrite(() async {
    try {
      await _writeAtomic(_editionFile, rawEnvelopeBytes);
      final cleanEtag = etag?.trim() ?? '';
      if (cleanEtag.isNotEmpty) {
        await _writeAtomic(_editionEtagFile, utf8.encode(cleanEtag));
      } else if (await _editionEtagFile.exists()) {
        await _editionEtagFile.delete();
      }
      return true;
    } catch (error) {
      onWriteError?.call('saveCachedEditionBytes', error);
      return false;
    }
  });

  /// Extracts a safe allowlisted audio filename from an `/audio/v1/...` URL.
  String? audioFilenameForUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.pathSegments.isEmpty) return null;
    final name = uri.pathSegments.last;
    return _audioFilenamePattern.hasMatch(name) ? name : null;
  }

  Future<Map<String, _AudioVerifyEntry>> _loadAudioIndex() async {
    if (_audioIndexLoaded && _audioIndex != null) {
      return _audioIndex!;
    }
    _audioIndexLoaded = true;
    final parsed = <String, _AudioVerifyEntry>{};
    try {
      if (await _audioIndexFile.exists()) {
        final raw = jsonDecode(await _audioIndexFile.readAsString());
        if (raw is Map<Object?, Object?>) {
          for (final entry in raw.entries) {
            final name = entry.key;
            final val = entry.value;
            if (name is! String || val is! Map<Object?, Object?>) continue;
            final sha = val['sha256'];
            final length = val['length'];
            final modifiedMs = val['modified_ms'];
            if (sha is String && length is num && modifiedMs is num) {
              parsed[name] = _AudioVerifyEntry(
                sha256: sha,
                length: length.toInt(),
                modifiedMs: modifiedMs.toInt(),
              );
            }
          }
        }
      }
    } catch (_) {
      // Fall back to full SHA-256 verification when index cannot be read.
    }
    _audioIndex = parsed;
    return parsed;
  }

  Future<void> _saveAudioIndex(Map<String, _AudioVerifyEntry> index) async {
    final jsonMap = <String, Object?>{
      for (final entry in index.entries)
        entry.key: <String, Object?>{
          'sha256': entry.value.sha256,
          'length': entry.value.length,
          'modified_ms': entry.value.modifiedMs,
        },
    };
    await _writeAtomic(_audioIndexFile, utf8.encode(jsonEncode(jsonMap)));
  }

  /// Returns a cached `.m4a` path if present and verified via stat index or SHA-256.
  ///
  /// When the cached file's `(size, modifiedMillis)` matches the recorded entry
  /// for `asset.sha256`, skips re-reading and re-hashing the audio bytes.
  Future<String?> verifiedCachedAudioPath({
    required ResetAudioAsset asset,
    required EditionVerifier verifier,
  }) async {
    try {
      final filename = audioFilenameForUrl(asset.url);
      if (filename == null) return null;
      final file = File('${_audioDir.path}/$filename');
      final stat = await file.stat();
      final index = await _loadAudioIndex();
      if (stat.type == FileSystemEntityType.notFound) {
        if (index.remove(filename) != null) {
          await _enqueueWrite(() async {
            try {
              await _saveAudioIndex(index);
            } catch (error) {
              onWriteError?.call('saveAudioIndex', error);
            }
          });
        }
        return null;
      }
      final modifiedMs = stat.modified.millisecondsSinceEpoch;
      final cached = index[filename];
      if (cached != null &&
          cached.sha256 == asset.sha256 &&
          cached.length == stat.size &&
          cached.modifiedMs == modifiedMs) {
        return file.path;
      }
      final bytes = await file.readAsBytes();
      final ok = await verifier.verifyAudioBytes(bytes, asset.sha256);
      if (!ok) {
        await file.delete();
        index.remove(filename);
        await _enqueueWrite(() async {
          try {
            await _saveAudioIndex(index);
          } catch (error) {
            onWriteError?.call('saveAudioIndex', error);
          }
        });
        return null;
      }
      index[filename] = _AudioVerifyEntry(
        sha256: asset.sha256,
        length: stat.size,
        modifiedMs: modifiedMs,
      );
      await _enqueueWrite(() async {
        try {
          await _saveAudioIndex(index);
        } catch (error) {
          onWriteError?.call('saveAudioIndex', error);
        }
      });
      return file.path;
    } catch (_) {
      return null;
    }
  }

  /// Writes SHA-256-verified `.m4a` bytes into the backup-excluded audio cache
  /// and records `(sha256, length, modifiedMs)` in the verification index.
  Future<String?> saveVerifiedAudio({
    required ResetAudioAsset asset,
    required Uint8List bytes,
  }) => _enqueueWrite(() async {
    try {
      final filename = audioFilenameForUrl(asset.url);
      if (filename == null) return null;
      final file = File('${_audioDir.path}/$filename');
      await _writeAtomic(file, bytes);
      final stat = await file.stat();
      final index = await _loadAudioIndex();
      index[filename] = _AudioVerifyEntry(
        sha256: asset.sha256,
        length: stat.size,
        modifiedMs: stat.modified.millisecondsSinceEpoch,
      );
      await _saveAudioIndex(index);
      return file.path;
    } catch (error) {
      onWriteError?.call('saveVerifiedAudio', error);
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

final class _AudioVerifyEntry {
  const _AudioVerifyEntry({
    required this.sha256,
    required this.length,
    required this.modifiedMs,
  });

  final String sha256;
  final int length;
  final int modifiedMs;
}
