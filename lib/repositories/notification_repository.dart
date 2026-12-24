import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' show Color;

import 'package:firebase_core/firebase_core.dart';
import 'package:real_time_chat/firebase_options.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:real_time_chat/repositories/chat_repository.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:real_time_chat/core/constants/app_constants.dart';
import 'package:real_time_chat/services/chat_prefs_service.dart';

/// Top-level FCM background message handler.
/// Must be a top-level function (not a class method).
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  // This runs in a separate isolate with nothing initialised: not Firebase,
  // not the notifications plugin, none of the channels. main() ran in a
  // different isolate and none of its work is visible here.
  //
  // That is why an incoming call only ever appeared with the app already open.
  // With the app backgrounded or killed, onMessage never fires and this handler
  // is the only thing that runs — and it went straight to showIncomingCall on a
  // NotificationRepository whose FlutterLocalNotificationsPlugin had never been
  // initialised, so the show() call could not display anything. On a cold start
  // it would not get that far, because Firebase itself was not initialised.
  try {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  } catch (e) {
    // Already initialised for this isolate: harmless, keep going.
    debugPrint('[FCM] Background Firebase init: $e');
  }

  debugPrint('[FCM] Background message received: ${message.messageId}');

  // A call push carries no notification payload — it is data-only, precisely so
  // that it lands here and the app can raise a full-screen incoming call rather
  // than a passive entry in the shade. Ordinary messages do carry one and are
  // displayed by the OS without any help from us.
  if (message.data['type'] == 'incoming_call') {
    await NotificationRepository().showIncomingCall(message.data);
    return;
  }

  // Messages arrive data-only now, so nothing displays them unless the app
  // does. In exchange the notification is ours, which is the only way its
  // action buttons can exist at all outside the foreground.
  try {
    await Hive.initFlutter();
    await ChatPrefsService.init();
  } catch (e) {
    debugPrint('[FCM] background prefs unavailable: $e');
  }
  await NotificationRepository().showMessageNotification(message);
}

/// Handles a notification action tapped while the app is not in the
/// foreground.
///
/// flutter_local_notifications routes these to a *separate* entry point from
/// the foreground callback, and only if one is registered. None was, so Reply,
/// Mark as read and Mute did nothing the moment the app left the foreground —
/// which is almost always, since a notification is what brings you back to it.
///
/// Must be top level and annotated, because it is invoked in its own isolate
/// with no reference to anything main() built.
@pragma('vm:entry-point')
Future<void> notificationTapBackground(NotificationResponse response) async {
  // Returning a Future rather than void, and awaiting it, so the isolate stays
  // alive until the action's writes have actually landed.
  await NotificationRepository().handleBackgroundAction(response);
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

  /// A payload is either a chat id or `call:<callId>`.
  void _handleNotificationTap(String? payload) {
    if (payload == null || payload.isEmpty) return;
    if (payload.startsWith('call:')) {
      // Opening the app is enough: the in-app listener picks the ringing call
      // straight out of Firestore and shows the normal incoming-call UI.
      dismissIncomingCall();
      return;
    }
    _requestOpenChat(payload);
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

    // Calls get their own channel at max importance. Android only allows a
    // full-screen notification — the kind that takes over the lock screen —
    // from a channel declared this way.
    // Sound and vibration belong to the channel on Android 8 and later — a
    // notification cannot override them. They were off here because the app
    // plays its own ringtone, which holds only while the app is running. With
    // the screen off and the app closed, this channel is the only thing that
    // can ring, so it must do it itself.
    final callChannel = AndroidNotificationChannel(
      AppConstants.callChannelId,
      AppConstants.callChannelName,
      description: AppConstants.callChannelDesc,
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      vibrationPattern: _callVibration,
    );

    final android = _localNotifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(androidChannel);
    await android?.createNotificationChannel(callChannel);

    // Initialize local notifications plugin
    const initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _localNotifications.initialize(
      initSettings,
      // Tapping a notification we raised ourselves while the app was open.
      onDidReceiveNotificationResponse: _handleNotificationResponse,
      // ...and the same tap when it is not. Without this the action buttons
      // are inert everywhere except the foreground.
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );
    _localsReady = true;

    // The background handler is registered from main() (guarded for web, where
    // it is unsupported) — registering it a second time here would have thrown
    // on the web build.

    // Foreground message handler
    FirebaseMessaging.onMessage.listen(_handleMessage);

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

  static const int _incomingCallNotificationId = 990001;

  /// Routes an incoming push to the right presentation.
  Future<void> _handleMessage(RemoteMessage message) async {
    if (message.data['type'] == 'incoming_call') {
      // A muted conversation still rings. Muting is about not being pestered
      // by messages; silently dropping someone's call is a different promise
      // and not one this action makes.
      await showIncomingCall(message.data);
      return;
    }

    // Muting is checked inside showMessageNotification, so both isolates
    // honour it rather than only the foreground one.
    await _handleForegroundMessage(message);
  }

  /// Raises a full-screen incoming-call notification.
  ///
  /// The in-app call listener is a Firestore subscription living in the app
  /// process, so a closed app never learns it is being called. This is what
  /// wakes the phone; opening it hands over to the normal in-app call UI,
  /// which finds the ringing call already waiting in Firestore.
  Future<void> showIncomingCall(Map<String, dynamic> data) async {
    // Reached from two places with completely different setup: the foreground
    // path, where initialize() has already run, and the background isolate,
    // where nothing has. Preparing here rather than assuming is what makes the
    // background case work at all.
    await _ensureLocalNotificationsReady();

    final callerName = (data['callerName'] as String?) ?? 'Someone';
    final hasVideo = data['hasVideo'] == 'true';

    await _localNotifications.show(
      _incomingCallNotificationId,
      callerName,
      hasVideo ? 'Incoming video call' : 'Incoming voice call',
      payload: 'call:' + ((data['callId'] as String?) ?? ''),
      NotificationDetails(
        android: AndroidNotificationDetails(
          AppConstants.callChannelId,
          AppConstants.callChannelName,
          channelDescription: AppConstants.callChannelDesc,
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.call,
          // Takes over the screen, including over the lock screen, rather than
          // sliding quietly into the shade.
          fullScreenIntent: true,
          ongoing: true,
          autoCancel: false,
          timeoutAfter: 45000,
          icon: '@mipmap/ic_launcher',
          // Ring rather than buzz once, and keep ringing: a call the user is
          // not already looking at needs to survive being in a pocket.
          playSound: true,
          enableVibration: true,
          vibrationPattern: _callVibration,
          // Answer and decline without unlocking. The full-screen intent still
          // takes over the screen when the phone is idle, but on a phone
          // already in use the notification is what the user gets, and it had
          // no way to accept a call at all.
          actions: <AndroidNotificationAction>[
            const AndroidNotificationAction(
              _callDeclineAction,
              'Decline',
              titleColor: Color(0xFFF0475A),
              showsUserInterface: false,
              cancelNotification: true,
            ),
            const AndroidNotificationAction(
              _callAnswerAction,
              'Answer',
              titleColor: Color(0xFF22C55E),
              // Brings the app forward so the call UI can take over.
              showsUserInterface: true,
              cancelNotification: true,
            ),
          ],
        ),
      ),
    );
  }

  /// Runs an action tapped while the app was backgrounded or closed.
  ///
  /// Firebase is not initialised in this isolate, so every Firestore write the
  /// actions perform would throw without this.
  Future<void> handleBackgroundAction(NotificationResponse response) async {
    try {
      await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform);
    } catch (_) {
      // Already initialised for this isolate.
    }
    // Mute is stored in Hive, which also has to be opened here.
    try {
      await Hive.initFlutter();
      await ChatPrefsService.init();
    } catch (e) {
      debugPrint('[Push] background prefs unavailable: $e');
    }
    await _handleNotificationResponse(response);
  }

  /// Whether this isolate's plugin has been initialised.
  static bool _localsReady = false;

  /// Brings the local-notifications plugin up in whichever isolate we are in.
  ///
  /// Cheap and idempotent, so the foreground path calling it again costs
  /// nothing. Creating the channels here too covers the case where a call
  /// arrives before the user has ever opened the app.
  Future<void> _ensureLocalNotificationsReady() async {
    if (_localsReady) return;

    final android = _localNotifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();

    await android?.createNotificationChannel(
      AndroidNotificationChannel(
        AppConstants.callChannelId,
        AppConstants.callChannelName,
        description: AppConstants.callChannelDesc,
        importance: Importance.max,
        playSound: true,
        enableVibration: true,
        vibrationPattern: _callVibration,
      ),
    );

    await _localNotifications.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: _handleNotificationResponse,
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );

    _localsReady = true;
  }

  /// Identifies the buttons on a message notification.
  static const String _replyAction = 'msg_reply';
  static const String _markReadAction = 'msg_mark_read';
  static const String _muteAction = 'msg_mute';

  /// Key the inline reply text arrives under.
  static const String _replyInputKey = 'reply_text';

  /// Handles a tap on a notification or on one of its buttons.
  ///
  /// Previously only the body tap was wired, so every action button would have
  /// been dead on arrival.
  /// Runs the action a notification button asked for.
  ///
  /// Returns a Future, and every branch awaits its work rather than firing it
  /// with `unawaited`. That distinction is the whole bug: in the background
  /// isolate this callback returning is the signal that the work is done, and
  /// Android tears the isolate down immediately afterwards. Fire-and-forget
  /// meant the Firestore write for a reply, and the Hive write for a mute, were
  /// still in flight when the process died — so the buttons were correctly
  /// wired, correctly routed, correctly authenticated, and still did nothing.
  Future<void> _handleNotificationResponse(NotificationResponse response) async {
    final payload = response.payload;
    final chatId = _chatIdFrom(payload);

    switch (response.actionId) {
      case _callAnswerAction:
        // The app is brought forward by showsUserInterface; the existing call
        // listener finds the ringing call already waiting in Firestore and
        // raises the in-app UI, so answering here only needs to open the app.
        _handleNotificationTap(payload);
        return;

      case _callDeclineAction:
        final callId = (payload ?? '').startsWith('call:')
            ? payload!.substring(5)
            : null;
        if (callId != null && callId.isNotEmpty) {
          await _declineCall(callId);
        }
        return;

      case _replyAction:
        final text = response.input?.trim();
        if (chatId != null && text != null && text.isNotEmpty) {
          await _replyFromNotification(chatId, text);
        }
        return;

      case _markReadAction:
        if (chatId != null) await _markReadFromNotification(chatId);
        return;

      case _muteAction:
        if (chatId != null) {
          await ChatPrefsService.toggleMute(chatId);
          try {
            await _localNotifications.cancel(chatId.hashCode);
          } catch (e) {
            // The plugin may not be initialised in this isolate; the mute is
            // already saved, which is the part that matters.
            debugPrint('[Push] could not dismiss notification: $e');
          }
        }
        return;

      default:
        _handleNotificationTap(payload);
    }
  }

  static String? _chatIdFrom(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    if (payload.startsWith('call:')) return null;
    return payload;
  }

  /// The signed-in user, waiting for auth to restore if it has not yet.
  ///
  /// `currentUser` is populated asynchronously after Firebase.initializeApp,
  /// and a background isolate reaches these actions immediately after
  /// initialising. Reading it synchronously therefore returned null, and both
  /// Reply and Mark as read gave up at their first line without a trace - the
  /// buttons were wired correctly and simply had no user to act as.
  Future<String?> _awaitUid() async {
    final auth = FirebaseAuth.instance;
    final immediate = auth.currentUser?.uid;
    if (immediate != null) return immediate;

    try {
      final user = await auth
          .authStateChanges()
          .firstWhere((u) => u != null)
          .timeout(const Duration(seconds: 8));
      return user?.uid;
    } catch (e) {
      debugPrint('[Push] no signed-in user in this isolate: $e');
      return null;
    }
  }

  /// Sends a reply typed straight into the notification shade.
  Future<void> _replyFromNotification(String chatId, String text) async {
    try {
      final uid = await _awaitUid();
      if (uid == null) return;

      // Written through Firestore directly rather than the repository, because
      // this can run with no widget tree and therefore no providers alive.
      // Offline persistence queues it exactly as it would from the composer.
      final chat = await FirebaseFirestore.instance
          .collection(AppConstants.chatsCollection)
          .doc(chatId)
          .get();
      final participants =
          List<String>.from((chat.data() ?? const {})['participants'] as List? ?? const []);
      final receiverId = participants.firstWhere(
        (id) => id != uid,
        orElse: () => '',
      );

      final messages = FirebaseFirestore.instance
          .collection(AppConstants.chatsCollection)
          .doc(chatId)
          .collection(AppConstants.messagesSubcollection)
          .doc();

      await messages.set({
        'id': messages.id,
        'chatId': chatId,
        'senderId': uid,
        'receiverId': receiverId,
        'text': text,
        'messageType': 'text',
        'status': 'sent',
        'timestamp': FieldValue.serverTimestamp(),
        'isEncrypted': false,
      });

      await FirebaseFirestore.instance
          .collection(AppConstants.chatsCollection)
          .doc(chatId)
          .update({
        AppConstants.fieldLastMessage: text,
        AppConstants.fieldLastMessageTime: FieldValue.serverTimestamp(),
      });

      await _localNotifications.cancel(chatId.hashCode);
    } catch (e) {
      debugPrint('[Push] reply from notification failed: $e');
    }
  }

  /// Clears the conversation without opening it.
  ///
  /// Delegates to the repository rather than writing the badge directly: the
  /// real operation also flips each unread message to `read` so the sender's
  /// receipt updates, and it carries a group-versus-direct distinction that is
  /// easy to get wrong. My first attempt here wrote `unreadCount.<uid>`, which
  /// is not even the right field — it is `unreadCounts`, plural.
  Future<void> _markReadFromNotification(String chatId) async {
    try {
      final uid = await _awaitUid();
      if (uid == null) return;

      await ChatRepository().markMessagesAsRead(
        chatId: chatId,
        currentUserId: uid,
        isGroup: !chatId.contains('_'),
      );

      await _localNotifications.cancel(chatId.hashCode);
    } catch (e) {
      debugPrint('[Push] mark read failed: $e');
    }
  }

  /// Rejects a call from the notification, without opening the app.
  Future<void> _declineCall(String callId) async {
    try {
      await FirebaseFirestore.instance
          .collection('calls')
          .doc(callId)
          .update({'status': 'rejected'});
      await dismissIncomingCall();
    } catch (e) {
      debugPrint('[Push] decline from notification failed: $e');
    }
  }

  /// Identifies the buttons on an incoming-call notification.
  static const String _callAnswerAction = 'call_answer';
  static const String _callDeclineAction = 'call_decline';

  /// Long, repeating buzz rather than the single tap a message gets.
  static final Int64List _callVibration =
      Int64List.fromList(<int>[0, 900, 500, 900, 500, 900]);

  /// Removes the incoming-call notification once it is answered or gone.
  Future<void> dismissIncomingCall() =>
      _localNotifications.cancel(_incomingCallNotificationId);

  /// Displays a local notification when a message arrives while the app is open.
  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    await showMessageNotification(message);
  }

  /// Renders a message notification, from either isolate.
  ///
  /// Reads the title and body from the data payload with the notification
  /// block as a fallback. The relay now sends messages data-only precisely so
  /// this runs in every state: while FCM rendered the notification itself in
  /// the background, the app was never involved and the action buttons simply
  /// did not exist there.
  Future<void> showMessageNotification(RemoteMessage message) async {
    await _ensureLocalNotificationsReady();

    final chatId = message.data['chatId'] as String?;
    if (chatId != null && ChatPrefsService.isMuted(chatId)) {
      debugPrint('[Push] suppressed: $chatId is muted on this device');
      return;
    }

    final notification = message.notification;
    final title =
        (message.data['title'] as String?) ?? notification?.title ?? 'Konvo';
    final body =
        (message.data['body'] as String?) ?? notification?.body ?? 'New message';

    debugPrint('[FCM] Showing message notification for $chatId');

    await _localNotifications.show(
      // Keyed on the conversation, not the message, so a second message
      // replaces the first rather than stacking a separate notification per
      // message — and so an action can dismiss the right one.
      chatId?.hashCode ?? title.hashCode,
      title,
      body,
      payload: chatId,
      NotificationDetails(
        android: AndroidNotificationDetails(
          AppConstants.notificationChannelId,
          AppConstants.notificationChannelName,
          channelDescription: AppConstants.notificationChannelDesc,
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
          actions: chatId == null
              ? null
              : <AndroidNotificationAction>[
                  // Typing straight into the shade. Without allowGeneratedReplies
                  // and an input, Android renders this as a plain button.
                  const AndroidNotificationAction(
                    _replyAction,
                    'Reply',
                    allowGeneratedReplies: true,
                    showsUserInterface: false,
                    cancelNotification: false,
                    inputs: <AndroidNotificationActionInput>[
                      AndroidNotificationActionInput(label: 'Reply'),
                    ],
                  ),
                  const AndroidNotificationAction(
                    _markReadAction,
                    'Mark as read',
                    showsUserInterface: false,
                    cancelNotification: true,
                  ),
                  const AndroidNotificationAction(
                    _muteAction,
                    'Mute',
                    showsUserInterface: false,
                    cancelNotification: true,
                  ),
                ],
        ),
      ),
    );
  }
}
