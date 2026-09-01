import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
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

/// How far startup got, for the watchdog below to report.
String _startupStage = 'starting up';

/// Set once the app has been handed to the framework.
bool _appLaunched = false;

Future<void> main() async {
  // In a release build Flutter's default ErrorWidget is a bare grey box, so a
  // widget that throws during build shows up as a blank screen with no clue as
  // to why. Replace it with something that actually names the failure — a
  // release crash on a device you can't attach a debugger to is otherwise
  // almost impossible to diagnose.
  ErrorWidget.builder = (details) => _FatalErrorScreen(
        title: 'Something broke while drawing the screen',
        detail: details.exceptionAsString(),
      );

  // Startup watchdog.
  //
  // The error screen above only catches things that *throw*. Startup can also
  // simply never finish — a plugin waiting on a platform channel that never
  // answers, or a disk read that hangs — and the result is a blank screen with
  // nothing logged at all: indistinguishable from a crash, and far harder to
  // chase. If the app has not launched in time, say where it stopped.
  Timer(const Duration(seconds: 12), () {
    if (_appLaunched) return;
    runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: _FatalErrorScreen(
          title: 'ChatFlow is stuck starting',
          detail: 'It stopped responding at: $_startupStage\n\n'
              'This step never finished and never failed, so there is no error '
              'to report. Send this screen on and it can be traced from here.',
        ),
      ),
    );
  });

  try {
    _startupStage = 'initialising Flutter';
    WidgetsFlutterBinding.ensureInitialized();

    _startupStage = 'setting screen orientation';
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);

    // ── Hive & SharedPrefs ──────────────────────────────────────────────────
    _startupStage = 'opening the local database';
    await Hive.initFlutter();
    await HiveService.init();

    _startupStage = 'reading saved settings';
    final sharedPrefs = await SharedPreferences.getInstance();

    // ── Firebase (gracefully skipped if not configured yet) ───────────────
    _startupStage = 'connecting to Firebase';
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      // Background message handler only supported on Android/iOS, not web
      if (!kIsWeb) {
        FirebaseMessaging.onBackgroundMessage(
            firebaseMessagingBackgroundHandler);
      }
      // Firestore keeps a local cache, applies writes to it immediately, and
      // retries them itself once a connection returns. That is the offline
      // outbox — declared explicitly rather than relying on platform defaults,
      // which differ between mobile and web.
      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: true,
        cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
      );

      kFirebaseReady = true;
      debugPrint('[Firebase] Initialised successfully ✅');

      // Report crashes and uncaught errors.
      //
      // Every bug in this app so far surfaced only because someone described
      // it or sent a screenshot, which catches nothing that happens when
      // nobody is looking. Crashlytics is free on the Spark plan.
      if (!kIsWeb) {
        final crashlytics = FirebaseCrashlytics.instance;
        FlutterError.onError = (details) {
          FlutterError.presentError(details);
          crashlytics.recordFlutterFatalError(details);
        };
        // Errors thrown outside the Flutter framework — async gaps, platform
        // channels — which otherwise vanish silently in a release build.
        PlatformDispatcher.instance.onError = (error, stack) {
          crashlytics.recordError(error, stack, fatal: true);
          return true;
        };
      }
    } catch (e) {
      // Firebase not yet configured — run in UI preview mode.
      // To fix: add google-services.json and fill in lib/firebase_options.dart
      debugPrint(
          '[Firebase] Not configured — running in UI preview mode. Error: $e');
      kFirebaseReady = false;
    }

    _startupStage = 'building the interface';
    _appLaunched = true;
    runApp(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(sharedPrefs),
        ],
        child: const ChatFlowApp(),
      ),
    );
  } catch (e, stack) {
    _appLaunched = true;
    // Anything thrown before runApp leaves the engine with nothing to draw,
    // which is indistinguishable from a hang. Put the reason on screen.
    debugPrint('[Startup] Fatal while $_startupStage: $e\n$stack');
    runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        home: _FatalErrorScreen(
          title: 'ChatFlow could not start',
          detail: 'Failed while $_startupStage.\n\n$e\n\n$stack',
        ),
      ),
    );
  }
}

/// Last-resort diagnostic screen. Deliberately plain: it must not depend on
/// theming, fonts, or providers, since any of those may be what failed.
class _FatalErrorScreen extends StatelessWidget {
  const _FatalErrorScreen({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        color: const Color(0xFF1C1C1E),
        padding: const EdgeInsets.fromLTRB(20, 64, 20, 24),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.error_outline, color: Color(0xFFFF3B30), size: 40),
              const SizedBox(height: 16),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              SelectableText(
                detail,
                style: const TextStyle(
                  color: Color(0xFFFF9F9F),
                  fontSize: 12,
                  height: 1.5,
                  fontFamily: 'monospace',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
      // Keeps the FCM token current, which a reinstall always invalidates.
      ref.watch(fcmRegistrationProvider);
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
