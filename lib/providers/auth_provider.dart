import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:real_time_chat/models/user_model.dart';
import 'package:real_time_chat/repositories/auth_repository.dart';
import 'package:real_time_chat/providers/notification_provider.dart';

// ── Repository provider ────────────────────────────────────────────────────

/// Provides a singleton [AuthRepository] instance.
final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository();
});

// ── Firebase auth state stream ─────────────────────────────────────────────

/// Tracks whether 2FA has been successfully verified in this session.
final session2FaVerifiedProvider = StateProvider<bool>((ref) => false);

/// Emits the current Firebase [User] or null. Drives routing.
final authStateProvider = StreamProvider<User?>((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges;
});

// ── Current user model ─────────────────────────────────────────────────────

/// Provides the current user's [UserModel] from Firestore as a stream.
/// Emits null when no user is signed in.
final currentUserProvider = StreamProvider<UserModel?>((ref) {
  final authState = ref.watch(authStateProvider);
  return authState.when(
    data: (user) {
      if (user == null) return const Stream.empty();
      return ref.read(authRepositoryProvider).getUserStream(user.uid);
    },
    loading: () => const Stream.empty(),
    error: (_, __) => const Stream.empty(),
  );
});

// ── Auth notifier ──────────────────────────────────────────────────────────

/// Manages sign-in and sign-out operations.
class AuthNotifier extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  /// Initiates the Google Sign-In flow.
  Future<void> signInWithGoogle() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final user = await ref.read(authRepositoryProvider).signInWithGoogle();
      if (user != null) {
        ref.read(fcmTokenProvider(user.id));
      }
    });
  }

  /// Initiates Username/Password registration.
  Future<void> registerWithUsernameAndPassword({
    required String email,
    required String password,
    required String displayName,
    required String username,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final user = await ref.read(authRepositoryProvider).registerWithUsernameAndPassword(
        email: email,
        password: password,
        displayName: displayName,
        username: username,
      );
      if (user != null) {
        ref.read(fcmTokenProvider(user.id));
      }
    });
  }

  /// Initiates Username/Password login.
  Future<void> loginWithUsernameAndPassword({
    required String username,
    required String password,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final user = await ref.read(authRepositoryProvider).loginWithUsernameAndPassword(
        username: username,
        password: password,
      );
      if (user != null) {
        ref.read(session2FaVerifiedProvider.notifier).state = false;
        ref.read(fcmTokenProvider(user.id));
      }
    });
  }

  /// Signs the user out.
  Future<void> signOut() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(
      () => ref.read(authRepositoryProvider).signOut(),
    );
  }

  /// Blocks a user.
  Future<void> blockUser(String userToBlockId) async {
    final currentUserId = ref.read(authRepositoryProvider).currentUser?.uid;
    if (currentUserId == null) return;
    await ref.read(authRepositoryProvider).blockUser(currentUserId, userToBlockId);
  }

  /// Unblocks a user.
  Future<void> unblockUser(String userToUnblockId) async {
    final currentUserId = ref.read(authRepositoryProvider).currentUser?.uid;
    if (currentUserId == null) return;
    await ref.read(authRepositoryProvider).unblockUser(currentUserId, userToUnblockId);
  }
}

final authNotifierProvider =
    AsyncNotifierProvider<AuthNotifier, void>(AuthNotifier.new);
