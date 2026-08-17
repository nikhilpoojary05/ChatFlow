import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:real_time_chat/core/constants/app_constants.dart';
import 'package:real_time_chat/models/user_model.dart';
import 'package:real_time_chat/services/encryption_service.dart';

/// Handles all authentication operations:
/// Google Sign-In, Sign-Out, and syncing user profile to Firestore.
class AuthRepository {
  AuthRepository({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
    GoogleSignIn? googleSignIn,
  })  : _auth = auth ?? FirebaseAuth.instance,
        _firestore = firestore ?? FirebaseFirestore.instance,
        _googleSignIn = googleSignIn ??
            GoogleSignIn(
              // Web Client ID is required for Google Sign-In to work on Chrome.
              clientId:
                  '439929355716-rnr27kmq1jirj2jiktdtvh5quprvkffk.apps.googleusercontent.com',
            );

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final GoogleSignIn _googleSignIn;

  // ── Auth state ─────────────────────────────────────────────────────────────

  /// Stream that emits the current Firebase [User] or null on sign-out.
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  /// The currently signed-in Firebase user, or null.
  User? get currentUser => _auth.currentUser;

  // ── Sign in ────────────────────────────────────────────────────────────────

  /// Initiates Google Sign-In flow.
  ///
  /// On success, upserts the user document in Firestore's `users/` collection
  /// and returns a [UserModel].
  Future<UserModel?> signInWithGoogle() async {
    final googleUser = await _googleSignIn.signIn();
    if (googleUser == null) return null; // User cancelled

    final googleAuth = await googleUser.authentication;
    final credential = GoogleAuthProvider.credential(
      accessToken: googleAuth.accessToken,
      idToken: googleAuth.idToken,
    );

    final userCredential = await _auth.signInWithCredential(credential);
    final firebaseUser = userCredential.user;
    if (firebaseUser == null) return null;

    // Auto-generate a username if one doesn't exist.
    // In a production app, you might want to redirect them to a "Choose Username" screen.
    final generatedUsername = 'user_${firebaseUser.uid.substring(0, 6).toLowerCase()}';

    final userModel = UserModel(
      id: firebaseUser.uid,
      displayName: firebaseUser.displayName ?? 'User',
      photoUrl: firebaseUser.photoURL ?? '',
      isOnline: true,
      lastSeen: DateTime.now(),
      email: firebaseUser.email ?? '',
      username: generatedUsername,
      about: 'Available',
    );

    // Upsert user document — merge so we don't overwrite the FCM token.
    await _firestore
        .collection(AppConstants.usersCollection)
        .doc(firebaseUser.uid)
        .set(userModel.toJson(), SetOptions(merge: true));

    // Check if E2EE keys exist on this device; if not, generate them.
    final encryptionService = EncryptionService(firestore: _firestore);
    if (!await encryptionService.hasKeys(firebaseUser.uid)) {
      await encryptionService.generateAndStoreKeys(firebaseUser.uid);
    }

    return userModel;
  }

  // ── Username/Password Sign Up ────────────────────────────────────────────────
  Future<UserModel?> registerWithUsernameAndPassword({
    required String email,
    required String password,
    required String displayName,
    required String username,
  }) async {
    final normalizedUsername = username.toLowerCase().trim();

    // 1. Optimistic Check
    final doc = await _firestore.collection('usernames').doc(normalizedUsername).get();
    if (doc.exists) {
      throw Exception('Username already taken');
    }

    // 2. Create Auth Account using Synthetic Email (Zero-Leak)
    final syntheticEmail = '$normalizedUsername@chatflow.app';
    final userCredential = await _auth.createUserWithEmailAndPassword(
      email: syntheticEmail,
      password: password,
    );
    final firebaseUser = userCredential.user;
    if (firebaseUser == null) return null;

    // 3. Atomic Reservation
    try {
      await _firestore.runTransaction((transaction) async {
        final usernameRef = _firestore.collection('usernames').doc(normalizedUsername);
        final snapshot = await transaction.get(usernameRef);

        if (snapshot.exists) {
          throw Exception('Username race condition failed');
        }

        transaction.set(usernameRef, {'uid': firebaseUser.uid});

        final userRef = _firestore.collection(AppConstants.usersCollection).doc(firebaseUser.uid);
        final userModel = UserModel(
          id: firebaseUser.uid,
          displayName: displayName,
          photoUrl: '',
          isOnline: true,
          lastSeen: DateTime.now(),
          email: email, // Real email stored securely in user doc
          username: normalizedUsername,
          about: 'Available',
        );
        transaction.set(userRef, userModel.toJson());
      });
      
      // 4. Generate E2EE keys
      await EncryptionService(firestore: _firestore).generateAndStoreKeys(firebaseUser.uid);
      
    } catch (e) {
      // Rollback Auth if someone stole the username in the last 2 seconds
      await firebaseUser.delete();
      throw Exception('Username already taken');
    }

    return await getUser(firebaseUser.uid);
  }

  // ── Username/Password Login ──────────────────────────────────────────────────
  Future<UserModel?> loginWithUsernameAndPassword({
    required String username,
    required String password,
  }) async {
    final normalizedUsername = username.toLowerCase().trim();
    final syntheticEmail = '$normalizedUsername@chatflow.app';

    final userCredential = await _auth.signInWithEmailAndPassword(
      email: syntheticEmail,
      password: password,
    );

    if (userCredential.user == null) return null;
    
    // Check if E2EE keys exist on this device; if not, generate them.
    final uid = userCredential.user!.uid;
    final encryptionService = EncryptionService(firestore: _firestore);
    if (!await encryptionService.hasKeys(uid)) {
      await encryptionService.generateAndStoreKeys(uid);
    }
    
    return await getUser(uid);
  }

  // ── Sign out ───────────────────────────────────────────────────────────────

  /// Signs out the user from both Firebase and Google.
  ///
  /// Updates the user's `isOnline` status to false before signing out.
  Future<void> signOut() async {
    final uid = _auth.currentUser?.uid;
    if (uid != null) {
      await _firestore
          .collection(AppConstants.usersCollection)
          .doc(uid)
          .update({'isOnline': false, 'lastSeen': Timestamp.now()});
    }
    await Future.wait([_auth.signOut(), _googleSignIn.signOut()]);
  }

  // ── User fetching ──────────────────────────────────────────────────────────

  /// Returns a real-time stream of a specific user's profile document.
  Stream<UserModel?> getUserStream(String userId) {
    return _firestore
        .collection(AppConstants.usersCollection)
        .doc(userId)
        .snapshots()
        .map((snap) {
      if (!snap.exists) return null;
      return UserModel.fromJson(snap.data()!);
    });
  }

  /// Fetches a user's profile once.
  Future<UserModel?> getUser(String userId) async {
    final snap = await _firestore
        .collection(AppConstants.usersCollection)
        .doc(userId)
        .get();
    if (!snap.exists) return null;
    return UserModel.fromJson(snap.data()!);
  }

  /// Checks if a username is available.
  Future<bool> isUsernameAvailable(String username) async {
    final snap = await _firestore
        .collection(AppConstants.usersCollection)
        .where('username', isEqualTo: username.toLowerCase().trim())
        .limit(1)
        .get();
    
    return snap.docs.isEmpty;
  }

  /// Searches for a user by their exact username.
  Future<UserModel?> searchUserByUsername(String username) async {
    final snap = await _firestore
        .collection(AppConstants.usersCollection)
        .where('username', isEqualTo: username.toLowerCase().trim())
        .limit(1)
        .get();
    
    if (snap.docs.isEmpty) return null;
    return UserModel.fromJson(snap.docs.first.data());
  }

  /// Returns a stream of all users except the currently signed-in user.
  Stream<List<UserModel>> getUsersStream(String currentUserId) {
    return _firestore
        .collection(AppConstants.usersCollection)
        .snapshots()
        .map((snap) => snap.docs
            .where((doc) => doc.id != currentUserId)
            .map((doc) => UserModel.fromJson(doc.data()))
            .toList());
  }

  // ── Presence ───────────────────────────────────────────────────────────────

  /// Updates the `isOnline` and `lastSeen` fields for the current user.
  Future<void> updateOnlineStatus({
    required String userId,
    required bool isOnline,
  }) async {
    await _firestore
        .collection(AppConstants.usersCollection)
        .doc(userId)
        .update({
      AppConstants.fieldIsOnline: isOnline,
      AppConstants.fieldLastSeen: Timestamp.now(),
    });
  }

  /// Updates the user's profile information.
  Future<void> updateProfile({
    required String userId,
    String? displayName,
    String? photoUrl,
    String? username,
    String? about,
  }) async {
    final updates = <String, dynamic>{};
    if (displayName != null) updates[AppConstants.fieldDisplayName] = displayName;
    if (photoUrl != null) updates[AppConstants.fieldPhotoUrl] = photoUrl;
    if (username != null) updates['username'] = username.toLowerCase().trim();
    if (about != null) updates['about'] = about;

    if (updates.isEmpty) return;

    await _firestore
        .collection(AppConstants.usersCollection)
        .doc(userId)
        .update(updates);
  }

  // ── Blocking ───────────────────────────────────────────────────────────────

  /// Blocks a user by adding their ID to the blockedUsers list.
  Future<void> blockUser(String currentUserId, String userToBlockId) async {
    await _firestore
        .collection(AppConstants.usersCollection)
        .doc(currentUserId)
        .update({
      'blockedUsers': FieldValue.arrayUnion([userToBlockId])
    });
  }

  /// Unblocks a user by removing their ID from the blockedUsers list.
  Future<void> unblockUser(String currentUserId, String userToUnblockId) async {
    await _firestore
        .collection(AppConstants.usersCollection)
        .doc(currentUserId)
        .update({
      'blockedUsers': FieldValue.arrayRemove([userToUnblockId])
    });
  }
}
