import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hive/hive.dart';

part 'message_model.g.dart';

/// Enumerates the supported message content types.
@HiveType(typeId: 2)
enum MessageType {
  @HiveField(0)
  text,

  @HiveField(1)
  image,

  @HiveField(2)
  audio,

  @HiveField(3)
  video,
}

/// Enumerates the delivery lifecycle states of a message.
@HiveType(typeId: 3)
enum MessageStatus {
  @HiveField(0)
  sent,

  @HiveField(1)
  delivered,

  @HiveField(2)
  read,
}

/// Represents a single chat message.
///
/// Stored in Firestore under `chats/{chatId}/messages/{messageId}`
/// and cached locally with Hive for offline support.
@HiveType(typeId: 0)
class MessageModel {
  const MessageModel({
    required this.id,
    required this.senderId,
    required this.receiverId,
    required this.timestamp,
    required this.messageType,
    required this.status,
    this.text,
    this.mediaUrl,
    this.replyToMessageText,
    this.isForwarded = false,
    this.reactions,
    this.edited = false,
    this.deletedForEveryone = false,
    this.voiceDuration,
    this.isPending = false,
    this.isEncrypted = false,
    this.nonce,
    this.mac,
    this.senderName,
    this.senderPhotoUrl,
  });

  @HiveField(0)
  final String id;

  @HiveField(1)
  final String senderId;

  @HiveField(2)
  final String receiverId;

  /// The message body — null for non-text messages.
  @HiveField(3)
  final String? text;

  /// Firebase Storage download URL — null for text messages.
  @HiveField(4)
  final String? mediaUrl;

  @HiveField(5)
  final MessageType messageType;

  @HiveField(6)
  final DateTime timestamp;

  @HiveField(7)
  final MessageStatus status;

  /// If this is a reply, the text of the message being replied to.
  @HiveField(8)
  final String? replyToMessageText;

  /// Whether this message was forwarded from another chat.
  @HiveField(9, defaultValue: false)
  final bool isForwarded;

  /// Reactions map: Key is Emoji, Value is list of User IDs.
  @HiveField(10)
  final Map<String, List<String>>? reactions;

  /// Whether this message has been edited.
  @HiveField(11, defaultValue: false)
  final bool edited;

  /// Whether this message was deleted for everyone.
  @HiveField(12, defaultValue: false)
  final bool deletedForEveryone;

  /// For voice memos, the duration in milliseconds.
  @HiveField(13)
  final int? voiceDuration;

  /// True while this message exists only in the local Firestore cache and has
  /// not yet been acknowledged by the server.
  ///
  /// Deliberately not a @HiveField: it describes the state of a write in
  /// flight, which is meaningless once restored from disk in a later session.
  final bool isPending;

  /// Whether this message's text/mediaUrl is AES-GCM encrypted.
  @HiveField(14, defaultValue: false)
  final bool isEncrypted;

  /// The Initialization Vector (Nonce) used for encryption (Base64).
  @HiveField(15)
  final String? nonce;

  /// The Message Authentication Code (Base64).
  @HiveField(16)
  final String? mac;

  @HiveField(17)
  final String? senderName;

  @HiveField(18)
  final String? senderPhotoUrl;

  // ── Factory constructors ───────────────────────────────────────────────────

  /// Creates a [MessageModel] from a Firestore document snapshot map.
  factory MessageModel.fromJson(Map<String, dynamic> json) {
    return MessageModel(
      id: json['id'] as String,
      senderId: json['senderId'] as String,
      receiverId: json['receiverId'] as String,
      text: json['text'] as String?,
      mediaUrl: json['mediaUrl'] as String?,
      messageType: _parseMessageType(json['messageType'] as String?),
      timestamp:
          (json['timestamp'] as Timestamp?)?.toDate() ?? DateTime.now(),
      status: _parseStatus(json['status'] as String?),
      replyToMessageText: json['replyToMessageText'] as String?,
      isForwarded: json['isForwarded'] as bool? ?? false,
      reactions: _parseReactions(json['reactions']),
      edited: json['edited'] as bool? ?? false,
      deletedForEveryone: json['deletedForEveryone'] as bool? ?? false,
      voiceDuration: json['voiceDuration'] as int?,
      isEncrypted: json['isEncrypted'] as bool? ?? false,
      nonce: json['nonce'] as String?,
      mac: json['mac'] as String?,
      senderName: json['senderName'] as String?,
      senderPhotoUrl: json['senderPhotoUrl'] as String?,
    );
  }

  // ── Serialization ──────────────────────────────────────────────────────────

  /// Converts the model to a Firestore-compatible map.
  Map<String, dynamic> toJson() => {
        'id': id,
        'senderId': senderId,
        'receiverId': receiverId,
        if (text != null) 'text': text,
        if (mediaUrl != null) 'mediaUrl': mediaUrl,
        'messageType': messageType.name,
        'timestamp': Timestamp.fromDate(timestamp),
        'status': status.name,
        if (replyToMessageText != null) 'replyToMessageText': replyToMessageText,
        if (isForwarded) 'isForwarded': isForwarded,
        if (reactions != null && reactions!.isNotEmpty) 'reactions': reactions,
        if (edited) 'edited': edited,
        if (deletedForEveryone) 'deletedForEveryone': deletedForEveryone,
        if (voiceDuration != null) 'voiceDuration': voiceDuration,
        if (isEncrypted) 'isEncrypted': isEncrypted,
        if (nonce != null) 'nonce': nonce,
        if (mac != null) 'mac': mac,
        if (senderName != null) 'senderName': senderName,
        if (senderPhotoUrl != null) 'senderPhotoUrl': senderPhotoUrl,
      };

  // ── Helpers ────────────────────────────────────────────────────────────────

  /// Creates a copy with optionally overridden fields.
  MessageModel copyWith({
    String? id,
    String? senderId,
    String? receiverId,
    String? text,
    String? mediaUrl,
    MessageType? messageType,
    DateTime? timestamp,
    MessageStatus? status,
    String? replyToMessageText,
    bool? isForwarded,
    Map<String, List<String>>? reactions,
    bool? edited,
    bool? deletedForEveryone,
    int? voiceDuration,
    bool? isEncrypted,
    String? nonce,
    String? mac,
    String? senderName,
    String? senderPhotoUrl,
    bool? isPending,
  }) =>
      MessageModel(
        id: id ?? this.id,
        senderId: senderId ?? this.senderId,
        receiverId: receiverId ?? this.receiverId,
        text: text ?? this.text,
        mediaUrl: mediaUrl ?? this.mediaUrl,
        messageType: messageType ?? this.messageType,
        timestamp: timestamp ?? this.timestamp,
        status: status ?? this.status,
        replyToMessageText: replyToMessageText ?? this.replyToMessageText,
        isForwarded: isForwarded ?? this.isForwarded,
        reactions: reactions ?? this.reactions,
        edited: edited ?? this.edited,
        deletedForEveryone: deletedForEveryone ?? this.deletedForEveryone,
        voiceDuration: voiceDuration ?? this.voiceDuration,
        isEncrypted: isEncrypted ?? this.isEncrypted,
        nonce: nonce ?? this.nonce,
        mac: mac ?? this.mac,
        senderName: senderName ?? this.senderName,
        senderPhotoUrl: senderPhotoUrl ?? this.senderPhotoUrl,
        isPending: isPending ?? this.isPending,
      );

  /// Convenience getter: true if this message contains an image.
  bool get isImage => messageType == MessageType.image;

  /// Convenience getter: true if this message contains audio.
  bool get isAudio => messageType == MessageType.audio;

  /// Convenience getter: true if this message contains a video.
  bool get isVideo => messageType == MessageType.video;

  // ── Private parsers ────────────────────────────────────────────────────────

  static MessageType _parseMessageType(String? value) {
    return MessageType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => MessageType.text,
    );
  }

  static MessageStatus _parseStatus(String? value) {
    return MessageStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => MessageStatus.sent,
    );
  }

  static Map<String, List<String>>? _parseReactions(dynamic data) {
    if (data == null) return null;
    if (data is Map) {
      final map = <String, List<String>>{};
      data.forEach((key, value) {
        if (value is List) {
          map[key.toString()] = value.map((e) => e.toString()).toList();
        }
      });
      return map.isEmpty ? null : map;
    }
    return null;
  }

  @override
  String toString() =>
      'MessageModel(id: $id, type: $messageType, status: $status)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MessageModel &&
          runtimeType == other.runtimeType &&
          id == other.id;

  @override
  int get hashCode => id.hashCode;
}
