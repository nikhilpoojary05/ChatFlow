import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:real_time_chat/core/router/app_router.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/firebase_options.dart';
import 'package:real_time_chat/repositories/notification_repository.dart';
import 'package:real_time_chat/services/hive_service.dart';
import 'package:real_time_chat/views/demo/demo_screen.dart';
import 'package:real_time_chat/views/call/incoming_call_overlay.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:real_time_chat/providers/theme_provider.dart';
import 'package:real_time_chat/providers/notification_provider.dart';
import 'package:real_time_chat/providers/auth_provider.dart';

/// Whether Firebase was successfully initialised.
/// When false the app runs in UI-preview mode (no backend).
bool kFirebaseReady = false;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // ── Hive & SharedPrefs ────────────────────────────────────────────────────
  await Hive.initFlutter();
  await HiveService.init();
  final sharedPrefs = await SharedPreferences.getInstance();

  // ── Firebase (gracefully skipped if not configured yet) ─────────────────
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    // Background message handler only supported on Android/iOS, not web
    if (!kIsWeb) {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    }
    kFirebaseReady = true;
    debugPrint('[Firebase] Initialised successfully ✅');
  } catch (e) {
    // Firebase not yet configured — run in UI preview mode.
    // To fix: add google-services.json and fill in lib/firebase_options.dart
    debugPrint('[Firebase] Not configured — running in UI preview mode. Error: $e');
    kFirebaseReady = false;
  }

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(sharedPrefs),
      ],
      child: const ChatFlowApp(),
    ),
  );
}

class ChatFlowApp extends ConsumerWidget {
  const ChatFlowApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Initialize notification repository on app startup.
    // This will prompt for permissions on iOS/Android.
    if (kFirebaseReady) {
      ref.watch(notificationInitProvider);
      // Keeps online/lastSeen current for the signed-in user.
      ref.watch(presenceProvider);
    }
    final themeMode = ref.watch(themeProvider);

    // If Firebase isn't ready, show fully interactive demo UI with mock data
    if (!kFirebaseReady) {
      return MaterialApp(
        title: 'ChatFlow — Demo',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: themeMode,
        home: const DemoHomeScreen(),
      );
    }

    final router = ref.watch(routerProvider);

    // Tapping a notification opens the conversation it came from. The route
    // takes the chat id straight from the path, so no `extra` is needed here.
    ref.listen<AsyncValue<String>>(notificationOpenChatProvider, (_, next) {
      final chatId = next.valueOrNull;
      if (chatId == null || chatId.isEmpty) return;
      router.push('/chat/$chatId');
    });

    return MaterialApp.router(
      title: 'ChatFlow',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        return IncomingCallOverlay(
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
