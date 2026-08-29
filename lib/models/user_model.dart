import 'package:cloud_firestore/cloud_firestore.dart';

/// Represents an authenticated user in the chat application.
///
/// Stored in Firestore under `users/{userId}`.
class UserModel {
  const UserModel({
    required this.id,
    required this.displayName,
    required this.photoUrl,
    required this.isOnline,
    required this.lastSeen,
    required this.email,
    required this.username,
    required this.about,
    this.fcmToken,
    this.blockedUsers = const [],
  });

  final String id;
  final String displayName;
  final String photoUrl;
  final bool isOnline;
  final DateTime lastSeen;
  final String email;
  final String username;
  final String about;

  /// FCM device token — stored to enable push notifications.
  final String? fcmToken;

  /// List of user IDs that this user has blocked.
  final List<String> blockedUsers;

  /// How long a presence heartbeat stays trustworthy.
  ///
  /// Comfortably longer than [LifecycleService.heartbeatInterval] so a single
  /// missed beat (a slow network, a busy frame) doesn't blink someone offline.
  static const presenceTimeout = Duration(minutes: 2);

  /// Whether this user should be *displayed* as online.
  ///
  /// [isOnline] alone isn't enough: a process killed by the OS, a closed
  /// browser tab or a dropped connection never gets to write `false`, so the
  /// raw flag can stay `true` forever. Requiring a recent heartbeat bounds how
  /// long a ghost can linger to [presenceTimeout].
  bool get isPresent =>
      isOnline && DateTime.now().difference(lastSeen) < presenceTimeout;

  // ── Factory constructors ───────────────────────────────────────────────────

  /// Creates a [UserModel] from a Firestore document snapshot.
  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'] as String,
      displayName: json['displayName'] as String? ?? 'Unknown',
      photoUrl: json['photoUrl'] as String? ?? '',
      isOnline: json['isOnline'] as bool? ?? false,
      lastSeen: (json['lastSeen'] as Timestamp?)?.toDate() ?? DateTime.now(),
      email: json['email'] as String? ?? '',
      username: json['username'] as String? ?? '',
      about: json['about'] as String? ?? 'Available',
      fcmToken: json['fcmToken'] as String?,
      blockedUsers: (json['blockedUsers'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
    );
  }

  // ── Serialization ──────────────────────────────────────────────────────────

  /// Converts the model to a Firestore-compatible map.
  Map<String, dynamic> toJson() => {
        'id': id,
        'displayName': displayName,
        'photoUrl': photoUrl,
        'isOnline': isOnline,
        'lastSeen': Timestamp.fromDate(lastSeen),
        'email': email,
        'username': username,
        'about': about,
        if (fcmToken != null) 'fcmToken': fcmToken,
        'blockedUsers': blockedUsers,
      };

  // ── Helpers ────────────────────────────────────────────────────────────────

  /// Creates a copy of this model with optionally updated fields.
  UserModel copyWith({
    String? id,
    String? displayName,
    String? photoUrl,
    bool? isOnline,
    DateTime? lastSeen,
    String? email,
    String? username,
    String? about,
    String? fcmToken,
    List<String>? blockedUsers,
  }) =>
      UserModel(
        id: id ?? this.id,
        displayName: displayName ?? this.displayName,
        photoUrl: photoUrl ?? this.photoUrl,
        isOnline: isOnline ?? this.isOnline,
        lastSeen: lastSeen ?? this.lastSeen,
        email: email ?? this.email,
        username: username ?? this.username,
        about: about ?? this.about,
        fcmToken: fcmToken ?? this.fcmToken,
        blockedUsers: blockedUsers ?? this.blockedUsers,
      );

  /// Returns a minimal map used to create or update online-status fields only.
  Map<String, dynamic> toOnlineStatusJson(bool online) => {
        'isOnline': online,
        'lastSeen': Timestamp.fromDate(DateTime.now()),
      };

  @override
  String toString() =>
      'UserModel(id: $id, displayName: $displayName, isOnline: $isOnline)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserModel && runtimeType == other.runtimeType && id == other.id;

  @override
  int get hashCode => id.hashCode;
}
