import 'package:flutter/widgets.dart';
import 'package:real_time_chat/repositories/auth_repository.dart';

/// Observes Flutter app lifecycle events to update the user's online status.
///
/// Register in the widget tree with:
/// ```dart
/// WidgetsBinding.instance.addObserver(LifecycleService(authRepo, userId));
/// ```
class LifecycleService extends WidgetsBindingObserver {
  LifecycleService({
    required this.authRepository,
    required this.userId,
  });

  final AuthRepository authRepository;
  final String userId;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        // App came to foreground
        _setOnline(true);
        break;
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        // App went to background or was killed
        _setOnline(false);
        break;
      case AppLifecycleState.hidden:
        _setOnline(false);
        break;
    }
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

  /// Explicitly sets the user offline. Call before removing this observer.
  Future<void> goOffline() => _setOnline(false);
}
