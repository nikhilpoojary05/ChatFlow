import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:real_time_chat/providers/auth_provider.dart';
import 'package:real_time_chat/repositories/notification_repository.dart';

// ── Repository provider ────────────────────────────────────────────────────

final notificationRepositoryProvider =
    Provider<NotificationRepository>((ref) {
  final repository = NotificationRepository();
  ref.onDispose(repository.dispose);
  return repository;
});

// ── Notification taps ──────────────────────────────────────────────────────

/// Emits the chat ID whenever the user taps a notification.
///
/// The Cloud Function has always sent `chatId` in the message data, but nothing
/// consumed it — tapping a notification just dropped you on the chat list.
final notificationOpenChatProvider = StreamProvider<String>((ref) {
  return ref.watch(notificationRepositoryProvider).onOpenChat;
});

// ── Token registration ─────────────────────────────────────────────────────

/// Keeps the signed-in user's FCM token current, for as long as they are
/// signed in.
///
/// Registration used to happen only inside the sign-in methods, so it ran at
/// the moment someone signed in and never again. Reinstalling the app issues a
/// brand-new FCM token, and restoring a saved session skips sign-in entirely —
/// so after any app update the token in Firestore was stale and every
/// notification was rejected as unregistered. Watching auth state instead
/// re-registers on every launch.
final fcmRegistrationProvider = Provider<void>((ref) {
  final user = ref.watch(authStateProvider).valueOrNull;
  if (user == null) return;

  ref.read(notificationRepositoryProvider).saveFcmToken(user.uid);
});

// ── Initializer ────────────────────────────────────────────────────────────

/// Initializes the notification system once on app startup.
///
/// This is a [FutureProvider] so it can be awaited in [main.dart].
final notificationInitProvider = FutureProvider<void>((ref) async {
  await ref.read(notificationRepositoryProvider).initialize();
});

// ── Token registration ─────────────────────────────────────────────────────

/// Saves the FCM token for the given user ID.
///
/// Invoke after the user successfully signs in.
final fcmTokenProvider =
    FutureProvider.family<void, String>((ref, userId) async {
  await ref.read(notificationRepositoryProvider).saveFcmToken(userId);
});
