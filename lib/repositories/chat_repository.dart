import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:real_time_chat/core/constants/app_constants.dart';
import 'package:real_time_chat/models/cached_chat_model.dart';
import 'package:real_time_chat/models/message_model.dart';
import 'package:real_time_chat/models/user_model.dart';
import 'package:real_time_chat/services/encryption_service.dart';
import 'package:uuid/uuid.dart';

/// Handles all Firestore operations for chats and messages.
///
/// Firestore schema:
/// ```
/// chats/{chatId}/
///   participants: [uid1, uid2]
///   lastMessage: string
///   lastMessageTime: timestamp
///   lastMessageSenderId: string
///
///   messages/{messageId}/
///     id, senderId, receiverId, text, mediaUrl, messageType, timestamp, status
/// ```
class ChatRepository {
  ChatRepository({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;
  final _uuid = const Uuid();

  // ── Chat ID ────────────────────────────────────────────────────────────────

  /// Builds a deterministic chat document ID from two user IDs.
  String buildChatId(String uid1, String uid2) {
    final sorted = [uid1, uid2]..sort();
    return '${sorted[0]}_${sorted[1]}';
  }

  // ── Messages stream ────────────────────────────────────────────────────────

  /// Returns a real-time stream of messages in a chat, ordered by timestamp.
  Stream<List<MessageModel>> getMessagesStream(String chatId, String currentUserId) {
    return _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatId)
        .collection(AppConstants.messagesSubcollection)
        .orderBy(AppConstants.fieldTimestamp, descending: false)
        .limit(AppConstants.messagePageSize)
        .snapshots()
        .asyncMap((snap) async {
          final encryption = EncryptionService(firestore: _firestore);
          final messages = <MessageModel>[];
          
          for (final doc in snap.docs) {
            final model = MessageModel.fromJson(doc.data());
            
            if (model.isEncrypted && model.text != null && model.nonce != null && model.mac != null) {
              final senderId = model.senderId;
              final otherId = (senderId == currentUserId) ? model.receiverId : senderId;
              
              final decryptedText = await encryption.decryptMessage(
                ciphertextBase64: model.text!,
                nonceBase64: model.nonce!,
                macBase64: model.mac!,
                currentUserId: currentUserId,
                senderId: otherId,
              );
              
              messages.add(model.copyWith(text: decryptedText ?? 'Failed to decrypt message'));
            } else {
              messages.add(model);
            }
          }
          return messages;
        });
  }

  // ── Send message ───────────────────────────────────────────────────────────

  /// Sends a new message and updates the parent chat document's last-message
  /// preview atomically using a Firestore batch write.
  Future<void> sendMessage({
    required String chatId,
    required String senderId,
    required String receiverId,
    String? text,
    String? mediaUrl,
    MessageType messageType = MessageType.text,
    String? replyToMessageText,
    bool isForwarded = false,
    bool isGroup = false,
    String? senderName,
    String? senderPhotoUrl,
  }) async {
    final messageId = _uuid.v4();
    final now = DateTime.now();

    String? finalPayload = text;
    String? nonce;
    String? mac;
    bool isEncrypted = false;

    // Encrypt text payload for 1-on-1 chats only
    if (text != null && text.isNotEmpty && !isGroup) {
      final encryption = EncryptionService(firestore: _firestore);
      final encryptedData = await encryption.encryptMessage(
        plaintext: text,
        currentUserId: senderId,
        recipientId: receiverId,
      );
      
      if (encryptedData != null) {
        finalPayload = encryptedData['ciphertext'];
        nonce = encryptedData['nonce'];
        mac = encryptedData['mac'];
        isEncrypted = true;
      }
    }

    final message = MessageModel(
      id: messageId,
      senderId: senderId,
      receiverId: receiverId,
      text: finalPayload,
      mediaUrl: mediaUrl, // In a full prod app, encrypt the file bytes before uploading
      messageType: messageType,
      timestamp: now,
      status: MessageStatus.sent,
      replyToMessageText: replyToMessageText,
      isForwarded: isForwarded,
      isEncrypted: isEncrypted,
      nonce: nonce,
      mac: mac,
      senderName: senderName,
      senderPhotoUrl: senderPhotoUrl,
    );

    final batch = _firestore.batch();

    // Write the message document
    final messageRef = _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatId)
        .collection(AppConstants.messagesSubcollection)
        .doc(messageId);
    batch.set(messageRef, message.toJson());

    // Update the parent chat document's preview
    final chatRef = _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatId);
    batch.set(
      chatRef,
      {
        if (!isGroup) AppConstants.fieldParticipants: [senderId, receiverId],
        AppConstants.fieldLastMessage:
            messageType == MessageType.text ? (isEncrypted ? '🔒 Encrypted message' : (text ?? '')) : '📷 Photo',
        AppConstants.fieldLastMessageTime: Timestamp.fromDate(now),
        AppConstants.fieldLastMessageSenderId: senderId,
      },
      SetOptions(merge: true),
    );

    await batch.commit();
  }

  // ── Reactions & Deletions ──────────────────────────────────────────────────

  Future<void> addReaction({
    required String chatId,
    required String messageId,
    required String emoji,
    required String userId,
  }) async {
    final ref = _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatId)
        .collection(AppConstants.messagesSubcollection)
        .doc(messageId);

    // Using FieldValue.arrayUnion to safely add the user ID to the list for this emoji
    await ref.set({
      'reactions': {
        emoji: FieldValue.arrayUnion([userId])
      }
    }, SetOptions(merge: true));
  }

  Future<void> removeReaction({
    required String chatId,
    required String messageId,
    required String emoji,
    required String userId,
  }) async {
    final ref = _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatId)
        .collection(AppConstants.messagesSubcollection)
        .doc(messageId);

    await ref.set({
      'reactions': {
        emoji: FieldValue.arrayRemove([userId])
      }
    }, SetOptions(merge: true));
  }

  Future<void> deleteMessageForEveryone({
    required String chatId,
    required String messageId,
  }) async {
    final ref = _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatId)
        .collection(AppConstants.messagesSubcollection)
        .doc(messageId);
    
    await ref.update({
      'deletedForEveryone': true,
      'text': 'This message was deleted.',
      'mediaUrl': null, // Clear media if any
    });
  }

  // ── Typing Indicator ───────────────────────────────────────────────────────

  Future<void> updateTypingStatus({
    required String chatId,
    required String userId,
    required bool isTyping,
  }) async {
    final ref = _firestore.collection(AppConstants.chatsCollection).doc(chatId);
    
    if (isTyping) {
      await ref.set({
        'typingUsers': {userId: true}
      }, SetOptions(merge: true));
    } else {
      await ref.set({
        'typingUsers': {userId: FieldValue.delete()}
      }, SetOptions(merge: true));
    }
  }

  // ── Read receipts ──────────────────────────────────────────────────────────

  /// Marks all unread messages (sent by the other user) as `read`.
  ///
  /// Called when the recipient opens the [ChatDetailScreen].
  Future<void> markMessagesAsRead({
    required String chatId,
    required String currentUserId,
  }) async {
    final unreadQuery = await _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatId)
        .collection(AppConstants.messagesSubcollection)
        .where('receiverId', isEqualTo: currentUserId)
        .where('status', whereIn: ['sent', 'delivered'])
        .get();

    if (unreadQuery.docs.isEmpty) return;

    final batch = _firestore.batch();
    for (final doc in unreadQuery.docs) {
      batch.update(doc.reference, {'status': MessageStatus.read.name});
    }
    await batch.commit();
  }

  // ── Chat list stream ───────────────────────────────────────────────────────

  /// Returns a stream of chat summaries for the chat list screen.
  ///
  /// Each emission includes the other participant's profile merged in.
  Stream<List<CachedChatModel>> getChatsStream({
    required String currentUserId,
    required Future<UserModel?> Function(String userId) getUser,
  }) {
    return _firestore
        .collection(AppConstants.chatsCollection)
        .where(AppConstants.fieldParticipants, arrayContains: currentUserId)
        .orderBy(AppConstants.fieldLastMessageTime, descending: true)
        .snapshots()
        .asyncMap((snap) async {
      final chats = <CachedChatModel>[];
      for (final doc in snap.docs) {
        final data = doc.data();
        final participants =
            List<String>.from(data[AppConstants.fieldParticipants] as List);
        
        final isGroup = data['isGroup'] as bool? ?? false;
        
        if (isGroup) {
          chats.add(CachedChatModel(
            chatId: doc.id,
            otherUserId: doc.id, // Group chats don't have a specific other user
            otherUserName: data['groupName'] as String? ?? 'Group Chat',
            otherUserPhotoUrl: data['groupPhotoUrl'] as String? ?? '',
            lastMessage: data[AppConstants.fieldLastMessage] as String? ?? '',
            lastMessageTime: (data[AppConstants.fieldLastMessageTime] as Timestamp?)?.toDate() ?? DateTime.now(),
            isOtherUserOnline: false,
            isGroup: true,
            groupName: data['groupName'] as String?,
            groupPhotoUrl: data['groupPhotoUrl'] as String?,
            participants: participants,
            typingUsers: _parseTypingMap(data['typingUsers']),
          ));
        } else {
          // 1-on-1 logic
          final otherUserId =
              participants.firstWhere((id) => id != currentUserId, orElse: () => currentUserId);
          final otherUser = await getUser(otherUserId);
          if (otherUser == null) continue;

          chats.add(CachedChatModel(
            chatId: doc.id,
            otherUserId: otherUserId,
            otherUserName: otherUser.displayName,
            otherUserPhotoUrl: otherUser.photoUrl,
            lastMessage:
                data[AppConstants.fieldLastMessage] as String? ?? '',
            lastMessageTime:
                (data[AppConstants.fieldLastMessageTime] as Timestamp?)?.toDate() ??
                    DateTime.now(),
            isOtherUserOnline: otherUser.isOnline,
            participants: participants,
            typingUsers: _parseTypingMap(data['typingUsers']),
          ));
        }
      }
      return chats;
    });
  }

  // ── Create Group Chat ──────────────────────────────────────────────────────

  Future<String> createGroupChat({
    required String groupName,
    required List<String> participants,
    String? groupPhotoUrl,
  }) async {
    final chatId = _uuid.v4();
    final now = DateTime.now();

    await _firestore.collection(AppConstants.chatsCollection).doc(chatId).set({
      'isGroup': true,
      'groupName': groupName,
      'groupPhotoUrl': groupPhotoUrl,
      AppConstants.fieldParticipants: participants,
      AppConstants.fieldLastMessage: 'Group created',
      AppConstants.fieldLastMessageTime: Timestamp.fromDate(now),
      AppConstants.fieldLastMessageSenderId: 'system',
    });

    return chatId;
  }

  static Map<String, bool>? _parseTypingMap(dynamic data) {
    if (data == null || data is! Map) return null;
    final map = <String, bool>{};
    data.forEach((key, value) {
      if (value is bool) map[key.toString()] = value;
    });
    return map.isEmpty ? null : map;
  }

  // ── Delivery status ────────────────────────────────────────────────────────

  /// Updates a single message's status to `delivered`.
  Future<void> updateMessageStatus({
    required String chatId,
    required String messageId,
    required MessageStatus status,
  }) async {
    await _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatId)
        .collection(AppConstants.messagesSubcollection)
        .doc(messageId)
        .update({'status': status.name});
  }
}
