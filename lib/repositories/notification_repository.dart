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
    await _localNotifications.initialize(initSettings);

    // Register background handler (must be top-level function)
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    // Foreground message handler
    FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

    // Handle notification tap when app was in background
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      debugPrint(
          '[FCM] App opened from notification: ${message.notification?.title}');
      // Navigation is handled by the router reading the message data.
    });
  }

  // ── FCM Token ──────────────────────────────────────────────────────────────

  /// Gets the device's FCM token and saves it to the user's Firestore document.
  Future<void> saveFcmToken(String userId) async {
    final token = await _messaging.getToken();
    if (token == null) return;

    await _firestore
        .collection(AppConstants.usersCollection)
        .doc(userId)
        .update({AppConstants.fieldFcmToken: token});

    // Listen for token refreshes
    _messaging.onTokenRefresh.listen((newToken) {
      _firestore
          .collection(AppConstants.usersCollection)
          .doc(userId)
          .update({AppConstants.fieldFcmToken: newToken});
    });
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
