import 'dart:async';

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

  static Future<void> stop() async {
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
