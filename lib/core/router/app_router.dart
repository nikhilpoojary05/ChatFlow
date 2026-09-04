import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:real_time_chat/models/cached_chat_model.dart';
import 'package:real_time_chat/providers/auth_provider.dart';
import 'package:real_time_chat/views/auth/login_screen.dart';
import 'package:real_time_chat/views/auth/register_screen.dart';
import 'package:real_time_chat/views/auth/splash_screen.dart';
import 'package:real_time_chat/views/chat_detail/chat_detail_screen.dart';
import 'package:real_time_chat/views/chat_detail/group_info_screen.dart';
import 'package:real_time_chat/views/chat_list/chat_list_screen.dart';
import 'package:real_time_chat/views/chat_list/create_group_screen.dart';
import 'package:real_time_chat/views/settings/chat_settings_screen.dart';
import 'package:real_time_chat/views/settings/help_screen.dart';
import 'package:real_time_chat/views/settings/notifications_screen.dart';
import 'package:real_time_chat/views/settings/privacy_screen.dart';
import 'package:real_time_chat/views/call/call_screen.dart';
import 'package:real_time_chat/views/settings/profile_screen.dart';
import 'package:real_time_chat/views/settings/settings_screen.dart';
import 'package:real_time_chat/views/settings/storage_screen.dart';
import 'package:real_time_chat/views/users/users_screen.dart';
import 'package:real_time_chat/views/auth/two_factor_verification_screen.dart';
import 'package:real_time_chat/views/settings/two_factor_setup_screen.dart';
import 'package:real_time_chat/views/shell/home_shell.dart';
/// Riverpod provider that exposes the app-wide [GoRouter].
///
/// Rebuilds whenever auth state changes so routes redirect correctly.
final routerProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authStateProvider);

  return GoRouter(
    initialLocation: '/splash',
    debugLogDiagnostics: true,
    redirect: (context, state) {
      final isLoggedIn = authState.valueOrNull != null;
      final loc = state.matchedLocation;
      final isLoggingIn = loc == '/login';
      final isRegistering = loc == '/register';
      final isSplash = loc == '/splash';

      if (isSplash) return null;

      // Not signed in -> redirect to login
      if (!isLoggedIn && !isLoggingIn && !isRegistering) return '/login';

      // Already signed in and trying to auth -> redirect to chats
      if (isLoggedIn && (isLoggingIn || isRegistering || loc == '/')) return '/chats';

      if (loc == '/') return '/chats';

      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        name: 'splash',
        pageBuilder: (context, state) => const NoTransitionPage(
          child: SplashScreen(),
        ),
      ),
      GoRoute(
        path: '/',
        redirect: (context, state) => '/chats',
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        pageBuilder: (context, state) => const NoTransitionPage(
          child: LoginScreen(),
        ),
      ),
      GoRoute(
        path: '/register',
        name: 'register',
        pageBuilder: (context, state) => const NoTransitionPage(
          child: RegisterScreen(),
        ),
      ),
      // The app's three top-level destinations live in a tabbed shell so each
      // keeps its own history. Everything else — a conversation, a call, the
      // settings sub-pages — is declared outside it and covers the nav bar,
      // which is what you want when the user is doing one focused thing.
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            HomeShell(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/chats',
                name: 'chats',
                pageBuilder: (context, state) => const NoTransitionPage(
                  child: ChatListScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/users',
                name: 'users',
                pageBuilder: (context, state) => const NoTransitionPage(
                  child: UsersScreen(),
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/settings',
                name: 'settings',
                pageBuilder: (context, state) => const NoTransitionPage(
                  child: SettingsScreen(),
                ),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/chat/:chatId',
        name: 'chat',
        pageBuilder: (context, state) {
          // `extra` is only populated when navigating from inside the app. A
          // notification tap, a shared link, or a browser refresh (hosting
          // rewrites every path to index.html) all arrive without it — and the
          // old unchecked `as CachedChatModel` cast threw, taking the whole
          // app down. The screen resolves the chat from its id instead, and
          // treats `extra` purely as a head start.
          final chat = state.extra is CachedChatModel
              ? state.extra! as CachedChatModel
              : null;
          return MaterialPage(
            key: state.pageKey,
            child: ChatDetailScreen(
              chatId: state.pathParameters['chatId']!,
              initialChat: chat,
            ),
          );
        },
      ),
      GoRoute(
        path: '/group/:chatId',
        name: 'group_info',
        pageBuilder: (context, state) => MaterialPage(
          key: state.pageKey,
          child: GroupInfoScreen(chatId: state.pathParameters['chatId']!),
        ),
      ),
      GoRoute(
        path: '/create-group',
        name: 'create_group',
        pageBuilder: (context, state) => MaterialPage(
          key: state.pageKey,
          child: const CreateGroupScreen(),
        ),
      ),
      GoRoute(
        path: '/call',
        name: 'call',
        pageBuilder: (context, state) => MaterialPage(
          key: state.pageKey,
          child: const CallScreen(),
        ),
      ),
      GoRoute(
        path: '/profile',
        name: 'profile',
        pageBuilder: (context, state) => MaterialPage(
          key: state.pageKey,
          child: const ProfileScreen(),
        ),
      ),
      GoRoute(
        path: '/settings/privacy',
        name: 'settings_privacy',
        pageBuilder: (context, state) => MaterialPage(
          key: state.pageKey,
          child: const PrivacyScreen(),
        ),
      ),
      GoRoute(
        path: '/settings/notifications',
        name: 'settings_notifications',
        pageBuilder: (context, state) => MaterialPage(
          key: state.pageKey,
          child: const NotificationsScreen(),
        ),
      ),
      GoRoute(
        path: '/settings/chat_settings',
        name: 'settings_chat',
        pageBuilder: (context, state) => MaterialPage(
          key: state.pageKey,
          child: const ChatSettingsScreen(),
        ),
      ),
      GoRoute(
        path: '/settings/storage',
        name: 'settings_storage',
        pageBuilder: (context, state) => MaterialPage(
          key: state.pageKey,
          child: const StorageScreen(),
        ),
      ),
      GoRoute(
        path: '/settings/help',
        name: 'settings_help',
        pageBuilder: (context, state) => MaterialPage(
          key: state.pageKey,
          child: const HelpScreen(),
        ),
      ),
      GoRoute(
        path: '/settings/2fa',
        name: 'settings_2fa',
        pageBuilder: (context, state) => MaterialPage(
          key: state.pageKey,
          child: const TwoFactorSetupScreen(),
        ),
      ),
      GoRoute(
        path: '/verify-2fa',
        name: 'verify_2fa',
        pageBuilder: (context, state) {
          final secret = state.extra as String? ?? '';
          return NoTransitionPage(
            key: state.pageKey,
            child: TwoFactorVerificationScreen(secret: secret),
          );
        },
      ),
    ],
    errorPageBuilder: (context, state) => MaterialPage(
      child: Scaffold(
        body: Center(
          child: Text('Route not found: ${state.error}'),
        ),
      ),
    ),
  );
});
