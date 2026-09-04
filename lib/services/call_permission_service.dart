import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android 14's full-screen-intent permission.
///
/// Until Android 14 (API 34), declaring USE_FULL_SCREEN_INTENT in the manifest
/// was enough. From API 34 it is auto-granted only to apps whose core function
/// is calling or alarms; everything else installs with it denied.
///
/// A denied permission fails quietly: the call notification degrades to an
/// ordinary entry in the shade instead of taking over the screen. Nothing
/// errors, nothing logs — a call on a locked phone simply never appears, which
/// is indistinguishable from the notification not arriving at all.
class CallPermissionService {
  CallPermissionService._();

  static const MethodChannel _channel = MethodChannel('konvo/calls');

  /// Whether Android will let a call notification take over the screen.
  ///
  /// True on anything below API 34, and on other platforms, where the question
  /// does not arise.
  static Future<bool> canShowFullScreenCalls() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return true;
    try {
      return await _channel.invokeMethod<bool>('canUseFullScreenIntent') ?? true;
    } on MissingPluginException {
      // Older build without the channel: assume yes rather than nagging.
      return true;
    } catch (e) {
      debugPrint('[CallPermission] check failed: $e');
      return true;
    }
  }

  /// Opens the system screen where the user grants it.
  ///
  /// There is no in-app prompt for this one — Android requires the user to
  /// change it in Settings themselves.
  static Future<void> openSettings() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('openFullScreenIntentSettings');
    } catch (e) {
      debugPrint('[CallPermission] could not open settings: $e');
    }
  }
}
