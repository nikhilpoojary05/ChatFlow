import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:real_time_chat/repositories/auth_repository.dart';

/// Keeps the signed-in user's `isOnline` / `lastSeen` fields current.
///
/// Presence is maintained two ways, because neither is sufficient alone:
///
/// * **Lifecycle events** flip the flag when the app is backgrounded or
///   resumed. These are reliable on mobile but not on the web, where closing a
///   tab or losing the network gives the app no chance to write `false`.
/// * **A heartbeat** refreshes `lastSeen` while the app is in the foreground.
///   Readers treat presence older than [UserModel.presenceTimeout] as stale, so
///   a client that disappears without saying goodbye ages out on its own.
///
/// Create one per signed-in user and call [start]; call [stop] on sign-out.
class LifecycleService extends WidgetsBindingObserver {
  LifecycleService({
    required this.authRepository,
    required this.userId,
  });

  final AuthRepository authRepository;
  final String userId;

  /// How often `lastSeen` is refreshed while the app is in the foreground.
  /// Must stay comfortably below `UserModel.presenceTimeout`.
  static const heartbeatInterval = Duration(seconds: 45);

  Timer? _heartbeat;
  bool _started = false;

  /// Registers the observer, marks the user online and starts the heartbeat.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    await _setOnline(true);
    _startHeartbeat();
  }

  /// Unregisters the observer and marks the user offline.
  Future<void> stop() async {
    if (!_started) return;
    _started = false;
    WidgetsBinding.instance.removeObserver(this);
    _stopHeartbeat();
    await _setOnline(false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _setOnline(true);
        _startHeartbeat();
        break;

      case AppLifecycleState.inactive:
        // Transient: the app switcher, a permission dialog, an incoming call.
        // Going offline here made users flicker out of presence constantly.
        break;

      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
      case AppLifecycleState.hidden:
        _stopHeartbeat();
        _setOnline(false);
        break;
    }
  }

  void _startHeartbeat() {
    _heartbeat?.cancel();
    _heartbeat = Timer.periodic(heartbeatInterval, (_) => _setOnline(true));
  }

  void _stopHeartbeat() {
    _heartbeat?.cancel();
    _heartbeat = null;
  }

  Future<void> _setOnline(bool isOnline) async {
    try {
      await authRepository.updateOnlineStatus(
        userId: userId,
        isOnline: isOnline,
      );
    } catch (e) {
      // Silently fail — don't interrupt UX for a presence update error.
      debugPrint('[LifecycleService] Failed to update online status: $e');
    }
  }

  /// Explicitly sets the user offline without tearing the observer down.
  Future<void> goOffline() => _setOnline(false);
}
