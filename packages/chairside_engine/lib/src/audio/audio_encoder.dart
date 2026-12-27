import 'dart:io';

import 'package:chairside_core/chairside_core.dart';
import 'package:path/path.dart' as p;

/// Result of encoding a mono `-16 LUFS` `.m4a` reset track with `ffmpeg`.
final class EncodedAudioClip {
  /// Creates an encoded clip descriptor.
  const EncodedAudioClip({
    required this.filePath,
    required this.filename,
    required this.sha256,
    required this.bytes,
    required this.durationSeconds,
  });

  /// Absolute output path on disk.
  final String filePath;

  /// Content-addressed filename `<clip_id>.<sha256_12>.m4a`.
  final String filename;

  /// 64-character lowercase SHA-256 hex digest.
  final String sha256;

  /// Encoded file size in bytes (`<= 1,500,000`).
  final int bytes;

  /// Rounded duration in seconds (`<= 260`).
  final int durationSeconds;
}

/// Normalizes WAV speech output to mono `-16 LUFS` AAC `.m4a` via `ffmpeg`.
final class AudioEncoder {
  /// Creates an audio encoder using [ffmpegExecutable].
  const AudioEncoder({
    this.ffmpegExecutable = 'ffmpeg',
    this.ffprobeExecutable = 'ffprobe',
  });

  /// Path or command name for `ffmpeg`.
  final String ffmpegExecutable;

  /// Path or command name for `ffprobe`.
  final String ffprobeExecutable;

  /// Encodes [inputWavPath] to `<clipId>.<sha256_12>.m4a` inside [outputDir].
  Future<EncodedAudioClip> encodeMonoLoudnormM4a({
    required String clipId,
    required String inputWavPath,
    required String outputDir,
  }) async {
    Directory(outputDir).createSync(recursive: true);
    final tempOut = p.join(outputDir, '$clipId.tmp.m4a');
    final result = await Process.run(ffmpegExecutable, [
      '-y',
      '-i',
      inputWavPath,
      '-af',
      'loudnorm=I=-16:TP=-1.5:LRA=11',
      '-ac',
      '1',
      '-ar',
      '24000',
      '-c:a',
      'aac',
      '-b:a',
      '48k',
      '-movflags',
      '+faststart',
      tempOut,
    ]);
    if (result.exitCode != 0) {
      throw StateError('ffmpeg failed (${result.exitCode}): ${result.stderr}');
    }
    final tempFile = File(tempOut);
    final bytes = tempFile.readAsBytesSync();
    if (bytes.length > 1500000) {
      tempFile.deleteSync();
      throw StateError(
        'Encoded audio exceeds 1,500,000 bytes (${bytes.length}).',
      );
    }
    final digest = await sha256Hex(bytes);
    final filename = '$clipId.${digest.substring(0, 12)}.m4a';
    final finalPath = p.join(outputDir, filename);
    tempFile.renameSync(finalPath);

    final durationSeconds = await _probeDurationSeconds(finalPath);
    if (durationSeconds > 260) {
      File(finalPath).deleteSync();
      throw StateError('Encoded audio exceeds 260s ($durationSeconds s).');
    }
    return EncodedAudioClip(
      filePath: finalPath,
      filename: filename,
      sha256: digest,
      bytes: bytes.length,
      durationSeconds: durationSeconds,
    );
  }

  Future<int> _probeDurationSeconds(String path) async {
    final probe = await Process.run(ffprobeExecutable, [
      '-v',
      'error',
      '-show_entries',
      'format=duration',
      '-of',
      'default=noprint_wrappers=1:nokey=1',
      path,
    ]);
    if (probe.exitCode != 0) return 0;
    final parsed = double.tryParse((probe.stdout as String).trim()) ?? 0;
    return parsed.ceil();
  }
}
