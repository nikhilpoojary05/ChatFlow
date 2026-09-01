import 'package:hive/hive.dart';

part 'cached_chat_model.g.dart';

/// A locally cached summary of a chat conversation stored in Hive.
///
/// Used to display the chat list instantly on app start, even offline.
///
/// Every non-nullable field added after the first release carries an explicit
/// `defaultValue`. Hive stores records positionally, so a row written by an
/// older build simply has no entry for a newer field; without a default the
/// generated adapter casts that missing value straight to `bool`/`int` and
/// throws `type 'Null' is not a subtype of type 'bool'` while opening the box.
/// Because that happens during startup it takes the whole app down.
@HiveType(typeId: 1)
class CachedChatModel extends HiveObject {
  CachedChatModel({
    required this.chatId,
    required this.otherUserId,
    required this.otherUserName,
    required this.otherUserPhotoUrl,
    required this.lastMessage,
    required this.lastMessageTime,
    required this.isOtherUserOnline,
    this.unreadCount = 0,
    this.typingUsers,
    this.isPinned = false,
    this.isMuted = false,
    this.isArchived = false,
    this.isGroup = false,
    this.groupName,
    this.groupPhotoUrl,
    this.participants,
    this.typingSince,
    this.otherUserLastSeen,
  });

  @HiveField(0)
  String chatId;

  @HiveField(1)
  String otherUserId;

  @HiveField(2)
  String otherUserName;

  @HiveField(3)
  String otherUserPhotoUrl;

  @HiveField(4)
  String lastMessage;

  @HiveField(5)
  DateTime lastMessageTime;

  @HiveField(6)
  bool isOtherUserOnline;

  @HiveField(7, defaultValue: 0)
  int unreadCount;

  @HiveField(8)
  Map<String, bool>? typingUsers;

  @HiveField(9, defaultValue: false)
  bool isPinned;

  @HiveField(10, defaultValue: false)
  bool isMuted;

  @HiveField(11, defaultValue: false)
  bool isArchived;

  @HiveField(12, defaultValue: false)
  bool isGroup;

  @HiveField(13)
  String? groupName;

  @HiveField(14)
  String? groupPhotoUrl;

  @HiveField(15)
  List<String>? participants;

  /// When each participant last signalled that they were typing.
  ///
  /// Replaces the old boolean flag, which had no way to expire: if the writer
  /// was killed, backgrounded or offline before it could send the matching
  /// "stopped", the flag stayed true in Firestore and everyone saw "typing..."
  /// forever. A timestamp lets the *reader* decide it has gone stale, so a
  /// vanished client can no longer strand the indicator.
  @HiveField(16)
  Map<String, DateTime>? typingSince;

  /// When the other participant was last active, for the "last seen" line.
  @HiveField(17)
  DateTime? otherUserLastSeen;

  /// How long a typing signal stays believable. Writers refresh well inside
  /// this while someone is actually typing.
  static const typingTimeout = Duration(seconds: 8);

  /// Whether anyone other than [currentUserId] is typing right now.
  ///
  /// Evaluated against the clock on every call rather than cached, so the
  /// indicator disappears on its own once the signal stops being refreshed.
  bool isSomeoneTyping(String? currentUserId) {
    final signals = typingSince;
    if (signals == null || signals.isEmpty) return false;

    final now = DateTime.now();
    for (final entry in signals.entries) {
      if (entry.key == currentUserId) continue;
      if (now.difference(entry.value) < typingTimeout) return true;
    }
    return false;
  }

  /// Builds the composite Firestore chat document ID from two user IDs.
  /// Always sorted to ensure both parties reference the same document.
  static String buildChatId(String uid1, String uid2) {
    final sorted = [uid1, uid2]..sort();
    return '${sorted[0]}_${sorted[1]}';
  }

  Map<String, dynamic> toJson() => {
        'chatId': chatId,
        'otherUserId': otherUserId,
        'otherUserName': otherUserName,
        'otherUserPhotoUrl': otherUserPhotoUrl,
        'lastMessage': lastMessage,
        'lastMessageTime': lastMessageTime.toIso8601String(),
        'isOtherUserOnline': isOtherUserOnline,
        'unreadCount': unreadCount,
        if (typingUsers != null) 'typingUsers': typingUsers,
        'isPinned': isPinned,
        'isMuted': isMuted,
        'isArchived': isArchived,
        'isGroup': isGroup,
        if (groupName != null) 'groupName': groupName,
        if (groupPhotoUrl != null) 'groupPhotoUrl': groupPhotoUrl,
        if (participants != null) 'participants': participants,
        if (typingSince != null)
          'typingSince': typingSince!
              .map((key, value) => MapEntry(key, value.toIso8601String())),
      };

  factory CachedChatModel.fromJson(Map<String, dynamic> json) =>
      CachedChatModel(
        chatId: json['chatId'] as String,
        otherUserId: json['otherUserId'] as String,
        otherUserName: json['otherUserName'] as String,
        otherUserPhotoUrl: json['otherUserPhotoUrl'] as String,
        lastMessage: json['lastMessage'] as String,
        lastMessageTime:
            DateTime.parse(json['lastMessageTime'] as String),
        isOtherUserOnline: json['isOtherUserOnline'] as bool,
        unreadCount: json['unreadCount'] as int? ?? 0,
        typingUsers: _parseTypingUsers(json['typingUsers']),
        isPinned: json['isPinned'] as bool? ?? false,
        isMuted: json['isMuted'] as bool? ?? false,
        isArchived: json['isArchived'] as bool? ?? false,
        isGroup: json['isGroup'] as bool? ?? false,
        groupName: json['groupName'] as String?,
        groupPhotoUrl: json['groupPhotoUrl'] as String?,
        participants: (json['participants'] as List?)?.map((e) => e as String).toList(),
        typingSince: (json['typingSince'] as Map?)?.map(
          (key, value) => MapEntry(key as String, DateTime.parse(value as String)),
        ),
      );

  static Map<String, bool>? _parseTypingUsers(dynamic data) {
    if (data == null) return null;
    if (data is Map) {
      final map = <String, bool>{};
      data.forEach((key, value) {
        if (value is bool) {
          map[key.toString()] = value;
        }
      });
      return map.isEmpty ? null : map;
    }
    return null;
  }
}
