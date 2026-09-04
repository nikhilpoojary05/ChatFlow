import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// Records voice notes to a temporary file.
///
/// Wraps the `record` package so the UI never has to think about codecs,
/// permissions or temp-file cleanup.
class VoiceRecorderService {
  final AudioRecorder _recorder = AudioRecorder();

  DateTime? _startedAt;

  /// Longest clip we will record. Voice notes are meant to be short, and an
  /// unbounded recording is an easy way to blow past the 50 MB upload cap.
  static const maxDuration = Duration(minutes: 5);

  bool get isRecording => _startedAt != null;

  /// How long the current recording has been running.
  Duration get elapsed => _startedAt == null
      ? Duration.zero
      : DateTime.now().difference(_startedAt!);

  /// Whether the microphone permission has been granted, prompting if needed.
  Future<bool> hasPermission() => _recorder.hasPermission();

  /// Begins recording. Returns false when the microphone was denied.
  Future<bool> start() async {
    if (isRecording) return true;

    if (!await _recorder.hasPermission()) return false;

    // AAC in an m4a container: small, and playable by both Android and the
    // browser without any transcoding step.
    final directory = await getTemporaryDirectory();
    final path =
        '${directory.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';

    await _recorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 64000),
      path: path,
    );

    _startedAt = DateTime.now();
    return true;
  }

  /// Stops recording and returns the finished clip, or null if it was too
  /// short to be a deliberate message.
  Future<VoiceRecording?> stop() async {
    if (!isRecording) return null;

    final duration = elapsed;
    final path = await _recorder.stop();
    _startedAt = null;

    if (path == null) return null;

    // Anything under a second is almost always a mis-tap.
    if (duration < const Duration(seconds: 1)) {
      await _deleteFile(path);
      return null;
    }

    return VoiceRecording(path: path, duration: duration);
  }

  /// Stops and discards the recording.
  Future<void> cancel() async {
    if (!isRecording) return;
    final path = await _recorder.stop();
    _startedAt = null;
    if (path != null) await _deleteFile(path);
  }

  Future<void> _deleteFile(String path) async {
    try {
      final file = File(path);
      if (file.existsSync()) await file.delete();
    } catch (e) {
      debugPrint('[Voice] Could not delete $path: $e');
    }
  }

  Future<void> dispose() async {
    if (isRecording) await cancel();
    await _recorder.dispose();
  }
}

/// A finished recording waiting to be uploaded.
class VoiceRecording {
  const VoiceRecording({required this.path, required this.duration});

  final String path;
  final Duration duration;
}
