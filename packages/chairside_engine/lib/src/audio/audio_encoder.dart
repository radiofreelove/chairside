import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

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

  /// Rounded duration in seconds (`<= 320`).
  final int durationSeconds;
}

/// Normalizes WAV speech output to mono `-16 LUFS` AAC `.m4a` via `ffmpeg`.
final class AudioEncoder {
  /// Creates an audio encoder using [ffmpegExecutable].
  const AudioEncoder({
    this.ffmpegExecutable = 'ffmpeg',
    this.ffprobeExecutable = 'ffprobe',
  });

  /// Target sample rate for stitched reset PCM streams (`24 kHz`).
  static const int targetSampleRateHz = 24000;

  /// Maximum leading silence preserved before speech (`180ms`).
  static const int maxLeadSilenceSamples = 4320;

  /// Natural breath tail preserved after speech before fade-out (`250ms`).
  static const int breathTailSamples = 6000;

  /// Cosine fade-in duration applied at segment start (`20ms`).
  static const int headFadeSamples = 480;

  /// Cosine fade-out duration applied after the breath tail (`25ms`).
  static const int tailFadeSamples = 600;

  /// Maximum trailing silence preserved after speech (`250ms` tail + `25ms` fade-out).
  static const int maxTrailSilenceSamples = breathTailSamples + tailFadeSamples;

  /// Amplitude threshold corresponding to approximately `-45 dBFS` in 16-bit PCM.
  static const int silenceThresholdAmp = 184;

  /// Path or command name for `ffmpeg`.
  final String ffmpegExecutable;

  /// Path or command name for `ffprobe`.
  final String ffprobeExecutable;

  /// Stitches ordered TTS segments into a single mono 24 kHz 16-bit RIFF WAV.
  ///
  /// Trims leading silence exceeding `180ms` below `-45 dBFS`, preserves a
  /// `250ms` natural breath tail before a `25ms` cosine fade-out (with a `20ms`
  /// cosine fade-in), and inserts exact zero-valued PCM samples matching each
  /// segment's `pauseMs`.
  Future<String> stitchPacedSegmentsWav({
    required String clipId,
    required List<({Uint8List audioBytes, int pauseMs})> segments,
    required String scratchDir,
  }) async {
    Directory(scratchDir).createSync(recursive: true);
    final combined = BytesBuilder(copy: false);
    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      final rawPcm = await _decodeToMono24kS16le(
        seg.audioBytes,
        scratchDir: scratchDir,
        tag: '$clipId-seg-$i',
      );
      final trimmed = trimExcessSilenceAndFade(rawPcm);
      combined.add(trimmed);
      if (seg.pauseMs > 0) {
        final pauseSamples = seg.pauseMs * targetSampleRateHz ~/ 1000;
        if (pauseSamples > 0) {
          combined.add(Uint8List(pauseSamples * 2));
        }
      }
    }
    final wavBytes = wrapPcm24kMonoS16leWav(combined.takeBytes());
    final outPath = p.join(scratchDir, '$clipId.wav');
    File(outPath).writeAsBytesSync(wavBytes);
    return outPath;
  }

  /// Trims leading silence beyond `180ms`, keeps `250ms` breath tail before a
  /// `25ms` cosine fade-out, and applies a `20ms` cosine fade-in.
  static Uint8List trimExcessSilenceAndFade(Uint8List pcmBytes) {
    final sampleCount = pcmBytes.length ~/ 2;
    if (sampleCount == 0) {
      return Uint8List(0);
    }
    final inData = ByteData.sublistView(pcmBytes, 0, sampleCount * 2);
    var firstActive = -1;
    var lastActive = -1;
    for (var i = 0; i < sampleCount; i++) {
      final s = inData.getInt16(i * 2, Endian.little);
      if (s.abs() > silenceThresholdAmp) {
        if (firstActive == -1) firstActive = i;
        lastActive = i;
      }
    }
    final int startSample;
    final int endSample;
    if (firstActive == -1) {
      startSample = 0;
      endSample = math.min(sampleCount, maxLeadSilenceSamples);
    } else {
      startSample = math.max(0, firstActive - maxLeadSilenceSamples);
      endSample = math.min(
        sampleCount,
        lastActive + 1 + maxTrailSilenceSamples,
      );
    }
    final outCount = endSample - startSample;
    if (outCount <= 0) {
      return Uint8List(0);
    }
    final outBytes = Uint8List(outCount * 2);
    final outData = ByteData.sublistView(outBytes);
    for (var i = 0; i < outCount; i++) {
      outData.setInt16(
        i * 2,
        inData.getInt16((startSample + i) * 2, Endian.little),
        Endian.little,
      );
    }
    final effectiveHeadFade = math.min(headFadeSamples, outCount ~/ 2);
    for (var i = 0; i < effectiveHeadFade; i++) {
      final gain = 0.5 * (1.0 - math.cos(math.pi * i / effectiveHeadFade));
      final head = outData.getInt16(i * 2, Endian.little);
      outData.setInt16(i * 2, (head * gain).round(), Endian.little);
    }
    final effectiveTailFade = math.min(tailFadeSamples, outCount ~/ 2);
    for (var i = 0; i < effectiveTailFade; i++) {
      final gain = 0.5 * (1.0 - math.cos(math.pi * i / effectiveTailFade));
      final tailIdx = outCount - 1 - i;
      final tail = outData.getInt16(tailIdx * 2, Endian.little);
      outData.setInt16(tailIdx * 2, (tail * gain).round(), Endian.little);
    }
    return outBytes;
  }

  /// Wraps mono 24 kHz 16-bit signed little-endian PCM in a 44-byte RIFF WAV header.
  static Uint8List wrapPcm24kMonoS16leWav(Uint8List pcmBytes) {
    const channels = 1;
    const bitsPerSample = 16;
    final byteRate = targetSampleRateHz * channels * (bitsPerSample ~/ 8);
    final blockAlign = channels * (bitsPerSample ~/ 8);
    final dataLen = pcmBytes.length;
    final header = ByteData(44);
    header.setUint32(0, 0x52494646, Endian.big); // RIFF
    header.setUint32(4, 36 + dataLen, Endian.little);
    header.setUint32(8, 0x57415645, Endian.big); // WAVE
    header.setUint32(12, 0x666d7420, Endian.big); // fmt
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little); // PCM
    header.setUint16(22, channels, Endian.little);
    header.setUint32(24, targetSampleRateHz, Endian.little);
    header.setUint32(28, byteRate, Endian.little);
    header.setUint16(32, blockAlign, Endian.little);
    header.setUint16(34, bitsPerSample, Endian.little);
    header.setUint32(36, 0x64617461, Endian.big); // data
    header.setUint32(40, dataLen, Endian.little);
    final out = Uint8List(44 + dataLen);
    out.setRange(0, 44, header.buffer.asUint8List());
    out.setRange(44, 44 + dataLen, pcmBytes);
    return out;
  }

  Future<Uint8List> _decodeToMono24kS16le(
    Uint8List audioBytes, {
    required String scratchDir,
    required String tag,
  }) async {
    final isRiff =
        audioBytes.length >= 12 &&
        audioBytes[0] == 0x52 &&
        audioBytes[1] == 0x49 &&
        audioBytes[2] == 0x46 &&
        audioBytes[3] == 0x46 &&
        audioBytes[8] == 0x57 &&
        audioBytes[9] == 0x41 &&
        audioBytes[10] == 0x56 &&
        audioBytes[11] == 0x45;
    if (!isRiff) {
      final evenLen = audioBytes.length & ~1;
      return Uint8List.sublistView(audioBytes, 0, evenLen);
    }
    final direct = _tryExtractMono24kPcmFromWav(audioBytes);
    if (direct != null) {
      return direct;
    }
    final inPath = p.join(scratchDir, '$tag.in.wav');
    final outPath = p.join(scratchDir, '$tag.out.pcm');
    File(inPath).writeAsBytesSync(audioBytes);
    try {
      final result = await Process.run(ffmpegExecutable, [
        '-y',
        '-i',
        inPath,
        '-ac',
        '1',
        '-ar',
        '$targetSampleRateHz',
        '-f',
        's16le',
        outPath,
      ]);
      if (result.exitCode != 0) {
        throw StateError(
          'ffmpeg PCM decode failed (${result.exitCode}): ${result.stderr}',
        );
      }
      final pcm = File(outPath).readAsBytesSync();
      return Uint8List.sublistView(pcm, 0, pcm.length & ~1);
    } finally {
      if (File(inPath).existsSync()) File(inPath).deleteSync();
      if (File(outPath).existsSync()) File(outPath).deleteSync();
    }
  }

  static Uint8List? _tryExtractMono24kPcmFromWav(Uint8List wavBytes) {
    final view = ByteData.sublistView(wavBytes);
    var offset = 12;
    var formatMatches = false;
    while (offset + 8 <= wavBytes.length) {
      final chunkId = view.getUint32(offset, Endian.big);
      final chunkSize = view.getUint32(offset + 4, Endian.little);
      final bodyStart = offset + 8;
      final bodyEnd = bodyStart + chunkSize;
      if (bodyEnd > wavBytes.length) {
        return null;
      }
      if (chunkId == 0x666d7420 && chunkSize >= 16) {
        final audioFormat = view.getUint16(bodyStart, Endian.little);
        final channels = view.getUint16(bodyStart + 2, Endian.little);
        final sampleRate = view.getUint32(bodyStart + 4, Endian.little);
        final bitsPerSample = view.getUint16(bodyStart + 14, Endian.little);
        formatMatches =
            audioFormat == 1 &&
            channels == 1 &&
            sampleRate == targetSampleRateHz &&
            bitsPerSample == 16;
      } else if (chunkId == 0x64617461 && formatMatches) {
        final evenLen = chunkSize & ~1;
        return Uint8List.sublistView(wavBytes, bodyStart, bodyStart + evenLen);
      }
      offset = bodyEnd + (chunkSize.isOdd ? 1 : 0);
    }
    return null;
  }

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
    if (durationSeconds > 320) {
      File(finalPath).deleteSync();
      throw StateError('Encoded audio exceeds 320s ($durationSeconds s).');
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
