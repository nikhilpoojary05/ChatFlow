import 'package:flutter_riverpod/flutter_riverpod.dart';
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
