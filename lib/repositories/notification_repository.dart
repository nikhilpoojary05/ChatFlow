import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:real_time_chat/core/constants/app_constants.dart';

/// Top-level FCM background message handler.
/// Must be a top-level function (not a class method).
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('[FCM] Background message received: ${message.messageId}');
  // Processing is handled by the OS notification display.
}

/// Manages Firebase Cloud Messaging and local notification display.
class NotificationRepository {
  NotificationRepository({
    FirebaseMessaging? messaging,
    FlutterLocalNotificationsPlugin? localNotifications,
    FirebaseFirestore? firestore,
  })  : _messaging = messaging ?? FirebaseMessaging.instance,
        _localNotifications =
            localNotifications ?? FlutterLocalNotificationsPlugin(),
        _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseMessaging _messaging;
  final FlutterLocalNotificationsPlugin _localNotifications;
  final FirebaseFirestore _firestore;

  final _openChatController = StreamController<String>.broadcast();

  /// Chat IDs the user asked to open by tapping a notification.
  ///
  /// Covers all three entry points: a tap while the app is in the background,
  /// a tap on a foreground (local) notification, and a cold start where the tap
  /// is what launched the process.
  Stream<String> get onOpenChat => _openChatController.stream;

  StreamSubscription<String>? _tokenRefreshSub;

  void dispose() {
    _tokenRefreshSub?.cancel();
    _openChatController.close();
  }

  void _requestOpenChat(String? chatId) {
    if (chatId == null || chatId.isEmpty) return;
    if (_openChatController.isClosed) return;
    _openChatController.add(chatId);
  }

  // ── Initialization ─────────────────────────────────────────────────────────

  /// Initializes the notification system:
  /// 1. Requests permission from the OS
  /// 2. Sets up local notification channel (Android)
  /// 3. Registers background/foreground message handlers
  Future<void> initialize() async {
    // Request OS permissions
    await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    // Android notification channel
    const androidChannel = AndroidNotificationChannel(
      AppConstants.notificationChannelId,
      AppConstants.notificationChannelName,
      description: AppConstants.notificationChannelDesc,
      importance: Importance.high,
    );

    await _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(androidChannel);

    // Initialize local notifications plugin
    const initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _localNotifications.initialize(
      initSettings,
      // Tapping a notification we raised ourselves while the app was open.
      onDidReceiveNotificationResponse: (response) =>
          _requestOpenChat(response.payload),
    );

    // The background handler is registered from main() (guarded for web, where
    // it is unsupported) — registering it a second time here would have thrown
    // on the web build.

    // Foreground message handler
    FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

    // Tap while the app was backgrounded.
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      debugPrint(
          '[FCM] App opened from notification: ${message.notification?.title}');
      _requestOpenChat(message.data['chatId'] as String?);
    });

    // Tap that cold-started the app. This is delivered once, and only if the
    // launch actually came from a notification.
    final initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      _requestOpenChat(initialMessage.data['chatId'] as String?);
    }
  }

  // ── FCM Token ──────────────────────────────────────────────────────────────

  /// Gets the device's FCM token and saves it to the user's Firestore document.
  Future<void> saveFcmToken(String userId) async {
    final token = await _messaging.getToken();
    if (token == null) return;

    await _writeToken(userId, token);

    // Replace any previous subscription rather than stacking a new one on every
    // sign-in — each call used to leak a listener that kept writing the token
    // to a stale user document.
    await _tokenRefreshSub?.cancel();
    _tokenRefreshSub = _messaging.onTokenRefresh.listen(
      (newToken) => _writeToken(userId, newToken),
    );
  }

  Future<void> _writeToken(String userId, String token) async {
    try {
      // `set` with merge rather than `update`: on a first Google sign-in the
      // user document may not exist yet, and `update` throws in that case,
      // silently leaving the account with no push token at all.
      await _firestore
          .collection(AppConstants.usersCollection)
          .doc(userId)
          .set({AppConstants.fieldFcmToken: token}, SetOptions(merge: true));
    } catch (e) {
      debugPrint('[FCM] Failed to persist token: $e');
    }
  }

  // ── Foreground Notifications ───────────────────────────────────────────────

  /// Displays a local notification when a message arrives while the app is open.
  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    final notification = message.notification;
    if (notification == null) return;

    debugPrint('[FCM] Foreground: ${notification.title}');

    await _localNotifications.show(
      notification.hashCode,
      notification.title,
      notification.body,
      payload: message.data['chatId'] as String?,
      NotificationDetails(
        android: AndroidNotificationDetails(
          AppConstants.notificationChannelId,
          AppConstants.notificationChannelName,
          channelDescription: AppConstants.notificationChannelDesc,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
    );
  }
}
