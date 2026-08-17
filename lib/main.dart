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

// ── Firebase Setup Screen (shown when google-services.json is missing) ──────

class _FirebaseSetupScreen extends StatelessWidget {
  const _FirebaseSetupScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surfaceLight,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // App icon
              Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  gradient: AppTheme.primaryGradient,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: AppTheme.primaryColor.withOpacity(0.5),
                      blurRadius: 32,
                      spreadRadius: 4,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.chat_rounded,
                  color: Colors.white,
                  size: 52,
                ),
              ),
              const SizedBox(height: 32),
              Text(
                'ChatFlow',
                style: Theme.of(context).textTheme.displayLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1,
                    ),
              ),
              const SizedBox(height: 12),
              Text(
                'Almost ready!',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: AppTheme.secondaryColor,
                    ),
              ),
              const SizedBox(height: 32),

              // Steps card
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppTheme.borderLight,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: AppTheme.primaryColor.withOpacity(0.3),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '🔧 Firebase Setup Required',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: AppTheme.secondaryColor,
                          ),
                    ),
                    const SizedBox(height: 16),
                    _Step(
                      number: '1',
                      text: 'Go to console.firebase.google.com',
                    ),
                    _Step(
                      number: '2',
                      text: 'Create a project → Add Android app\n'
                          'Package: com.example.real_time_chat',
                    ),
                    _Step(
                      number: '3',
                      text: 'Download google-services.json\n'
                          '→ place in android/app/',
                    ),
                    _Step(
                      number: '4',
                      text: 'Enable Auth (Google), Firestore,\n'
                          'Storage & Cloud Messaging',
                    ),
                    _Step(
                      number: '5',
                      text: 'Fill in lib/firebase_options.dart\n'
                          'with your project values',
                    ),
                    _Step(
                      number: '6',
                      text: 'Run: flutter run',
                      isLast: true,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'The app UI and all features are fully built.\nJust connect Firebase to go live! 🚀',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppTheme.onSurfaceMutedLight,
                      height: 1.6,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.text,
    this.isLast = false,
  });

  final String number;
  final String text;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: const BoxDecoration(
              gradient: AppTheme.primaryGradient,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              number,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    height: 1.5,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
