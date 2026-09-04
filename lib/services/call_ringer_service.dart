import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';
import 'package:vibration/vibration.dart';

/// Rings and vibrates while a call is coming in.
///
/// The incoming-call overlay used to appear in complete silence, so a call was
/// only noticeable if you happened to be looking at the screen.
///
/// Uses the device's own ringtone rather than a bundled audio file, so it
/// matches whatever the user has set and respects their silent mode.
class CallRingerService {
  static Timer? _vibrationLoop;
  static bool _isRinging = false;

  /// Roughly the cadence of a phone ring.
  static const _vibrationPattern = [0, 800, 600, 800, 1400];

  static Future<void> start() async {
    if (_isRinging) return;
    _isRinging = true;

    try {
      FlutterRingtonePlayer().playRingtone(looping: true, asAlarm: false);
    } catch (e) {
      debugPrint('[Ringer] Could not play the ringtone: $e');
    }

    try {
      if (await Vibration.hasVibrator()) {
        // Repeat the pattern ourselves. `repeat` is unsupported on some
        // devices, and a one-shot buzz is easy to miss in a pocket.
        _vibrationLoop = Timer.periodic(
          const Duration(milliseconds: 3600),
          (_) => Vibration.vibrate(pattern: _vibrationPattern),
        );
        await Vibration.vibrate(pattern: _vibrationPattern);
      }
    } catch (e) {
      debugPrint('[Ringer] Could not vibrate: $e');
    }
  }

  // ── Ringback (the caller's end) ──────────────────────────────────────────

  static AudioPlayer? _ringbackPlayer;

  /// Plays the tone the *caller* hears while waiting for an answer.
  ///
  /// There was none: placing a call put you in complete silence until the
  /// other person picked up, with nothing to distinguish a ringing call from a
  /// call that had failed outright.
  ///
  /// This is a generated 440 Hz + 480 Hz tone on the usual two-seconds-on,
  /// four-off cadence, rather than the device ringtone — that is the sound of
  /// a call arriving, and playing it to the caller would be actively
  /// misleading.
  static Future<void> startRingback() async {
    if (_ringbackPlayer != null) return;
    try {
      final player = AudioPlayer();
      _ringbackPlayer = player;
      await player.setReleaseMode(ReleaseMode.loop);
      // Routed as a call, so it follows the earpiece/speaker choice and ducks
      // to the in-call volume rather than blaring at media volume.
      await player.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            contentType: AndroidContentType.speech,
            usageType: AndroidUsageType.voiceCommunication,
            audioFocus: AndroidAudioFocus.gainTransientMayDuck,
          ),
          iOS: AudioContextIOS(category: AVAudioSessionCategory.playAndRecord),
        ),
      );
      await player.play(AssetSource('audio/ringback.wav'));
    } catch (e) {
      debugPrint('[Ringer] Could not play the ringback: $e');
      _ringbackPlayer = null;
    }
  }

  static Future<void> stopRingback() async {
    final player = _ringbackPlayer;
    if (player == null) return;
    _ringbackPlayer = null;
    try {
      await player.stop();
      await player.dispose();
    } catch (e) {
      debugPrint('[Ringer] Could not stop the ringback: $e');
    }
  }

  static Future<void> stop() async {
    // Always clear the ringback, even when no incoming ring is in progress —
    // the two are independent and only one of them is ever running.
    await stopRingback();

    if (!_isRinging) return;
    _isRinging = false;

    _vibrationLoop?.cancel();
    _vibrationLoop = null;

    try {
      FlutterRingtonePlayer().stop();
    } catch (e) {
      debugPrint('[Ringer] Could not stop the ringtone: $e');
    }
    try {
      await Vibration.cancel();
    } catch (_) {
      // Nothing to cancel on a device without a vibrator.
    }
  }
}
