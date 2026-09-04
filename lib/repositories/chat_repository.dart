import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:real_time_chat/core/constants/app_constants.dart';
import 'package:real_time_chat/models/cached_chat_model.dart';
import 'package:real_time_chat/models/message_model.dart';
import 'package:real_time_chat/models/user_model.dart';
import 'package:real_time_chat/services/encryption_service.dart';
import 'package:real_time_chat/services/push_relay_service.dart';
import 'package:uuid/uuid.dart';

/// A participant profile with the time it was fetched, for TTL expiry.
class _CachedUser {
  const _CachedUser(this.user, this.fetchedAt);
  final UserModel user;
  final DateTime fetchedAt;
}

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

  /// Short-lived cache of participant profiles for the chat list.
  ///
  /// Every chat-document change re-runs the list mapping, and sending a message
  /// updates the chat document — so without this, an active conversation
  /// re-fetched every contact's profile on every message sent or received. The
  /// TTL stays well inside [UserModel.presenceTimeout] so online indicators are
  /// no more stale than they already were.
  static final Map<String, _CachedUser> _userCache = {};
  static const _userCacheTtl = Duration(seconds: 30);

  final PushRelayService _pushRelay = PushRelayService();

  /// Shared across every operation so its key caches actually pay off — a new
  /// instance per message meant re-fetching keys for every single message.
  late final EncryptionService _encryption =
      EncryptionService(firestore: _firestore);

  // ── Chat ID ────────────────────────────────────────────────────────────────

  /// Builds a deterministic chat document ID from two user IDs.
  String buildChatId(String uid1, String uid2) {
    final sorted = [uid1, uid2]..sort();
    return '${sorted[0]}_${sorted[1]}';
  }

  // ── Messages stream ────────────────────────────────────────────────────────

  /// Returns a real-time stream of the most recent [limit] messages in a chat,
  /// oldest-first so the list renders in reading order.
  ///
  /// The window is anchored to the *newest* messages. Ordering ascending and
  /// then applying `limit` — as this did previously — pins the query to the
  /// **oldest** N messages, so once a conversation grew past one page it
  /// appeared frozen: new messages were written to Firestore but never showed
  /// up on screen.
  Stream<List<MessageModel>> getMessagesStream(
    String chatId,
    String currentUserId, {
    int limit = AppConstants.messagePageSize,
  }) {
    return _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatId)
        .collection(AppConstants.messagesSubcollection)
        .orderBy(AppConstants.fieldTimestamp, descending: true)
        .limit(limit)
        // Metadata changes matter here: a message written offline appears in
        // the local cache immediately, and the only signal that it has since
        // been acknowledged by the server is a metadata-only update. Without
        // this the pending clock would never turn into a tick.
        .snapshots(includeMetadataChanges: true)
        .asyncMap((snap) async {
      final messages = <MessageModel>[];

      // `snap.docs` is newest-first because of the descending order above;
      // reverse it so the UI gets chronological order.
      for (final doc in snap.docs.reversed) {
        final message = await _decrypt(doc.data(), currentUserId);
        messages.add(
          message.copyWith(isPending: doc.metadata.hasPendingWrites),
        );
      }
      return messages;
    });
  }

  /// Rehydrates a Firestore message map, decrypting the body when needed.
  Future<MessageModel> _decrypt(
    Map<String, dynamic> data,
    String currentUserId,
  ) async {
    final model = MessageModel.fromJson(data);

    final needsDecryption = model.isEncrypted &&
        !model.deletedForEveryone &&
        model.text != null &&
        model.nonce != null &&
        model.mac != null;
    if (!needsDecryption) return model;

    // The shared secret is symmetric, so both sides derive it from the *other*
    // party's public key.
    final peerId =
        model.senderId == currentUserId ? model.receiverId : model.senderId;

    final decryptedText = await _encryption.decryptMessage(
      ciphertextBase64: model.text!,
      nonceBase64: model.nonce!,
      macBase64: model.mac!,
      currentUserId: currentUserId,
      senderId: peerId,
    );

    return model.copyWith(
      text: decryptedText ?? 'Unable to decrypt this message',
    );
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
    List<String>? participants,
    String? senderName,
    String? senderPhotoUrl,
    int? voiceDuration,
  }) async {
    final messageId = _uuid.v4();
    final now = DateTime.now();

    String? finalPayload = text;
    String? nonce;
    String? mac;
    bool isEncrypted = false;

    // Encrypt text payload for 1-on-1 chats only
    if (text != null && text.isNotEmpty && !isGroup) {
      final encryptedData = await _encryption.encryptMessage(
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
      voiceDuration: voiceDuration,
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
    // Everyone in the conversation except the sender gets a +1 on their badge.
    // Denormalising the count here means the chat list reads it straight out of
    // the snapshot it is already receiving — no extra queries, and it updates
    // the instant the message lands.
    final recipients = isGroup
        ? (participants ?? const <String>[]).where((id) => id != senderId)
        : [receiverId];

    // Sorted, so the field is byte-identical no matter who sends. Writing
    // [senderId, receiverId] raw meant the array flipped order depending on the
    // sender, which churns the document on every message — and trips the
    // security rule that pins `participants` against reassignment.
    final directParticipants = [senderId, receiverId]..sort();

    batch.set(
      chatRef,
      {
        if (!isGroup) AppConstants.fieldParticipants: directParticipants,
        AppConstants.fieldLastMessage: _previewFor(
          messageType: messageType,
          text: text,
          isEncrypted: isEncrypted,
        ),
        AppConstants.fieldLastMessageTime: Timestamp.fromDate(now),
        AppConstants.fieldLastMessageSenderId: senderId,
        if (recipients.isNotEmpty)
          AppConstants.fieldUnreadCounts: {
            for (final id in recipients) id: FieldValue.increment(1),
          },
      },
      SetOptions(merge: true),
    );

    await batch.commit();

    // Ask the relay to notify the other participants. Deliberately not awaited:
    // the message is already delivered as far as the app is concerned, and a
    // notification that fails to go out must not make a successful send look
    // like a failure.
    unawaited(_pushRelay.notifyNewMessage(chatId: chatId, messageId: messageId));
  }

  /// Builds the chat-list preview line for a message.
  ///
  /// Every non-text message used to be labelled "Photo", so videos and voice
  /// notes were mislabelled in the chat list.
  static String _previewFor({
    required MessageType messageType,
    required String? text,
    required bool isEncrypted,
  }) {
    switch (messageType) {
      case MessageType.image:
        return '📷 Photo';
      case MessageType.video:
        return '🎥 Video';
      case MessageType.audio:
        return '🎤 Voice message';
      case MessageType.text:
        // The preview lives on the parent chat doc, which is not encrypted, so
        // an E2EE body can only be represented by a placeholder here.
        if (isEncrypted) return '🔒 Message';
        final trimmed = (text ?? '').trim();
        return trimmed.length > 120 ? '${trimmed.substring(0, 117)}…' : trimmed;
    }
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
      // The tombstone text is plaintext. Leaving the encryption metadata in
      // place made the reader try (and fail) to decrypt it, so a deleted
      // message rendered as a decryption error instead of the tombstone.
      'isEncrypted': false,
      'nonce': null,
      'mac': null,
    });
  }

  // ── Typing Indicator ───────────────────────────────────────────────────────

  Future<void> updateTypingStatus({
    required String chatId,
    required String userId,
    required bool isTyping,
  }) async {
    final ref = _firestore.collection(AppConstants.chatsCollection).doc(chatId);

    // A timestamp rather than a flag, so the reader can expire it. See
    // CachedChatModel.typingSince for why a boolean could get stuck forever.
    if (isTyping) {
      await ref.set({
        'typingSince': {userId: Timestamp.now()}
      }, SetOptions(merge: true));
    } else {
      await ref.set({
        'typingSince': {userId: FieldValue.delete()},
        // Clear the retired boolean too, so a flag stranded by an older build
        // does not linger in the document.
        'typingUsers': {userId: FieldValue.delete()},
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
    bool isGroup = false,
  }) async {
    final unreadQuery = await _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatId)
        .collection(AppConstants.messagesSubcollection)
        .where('receiverId', isEqualTo: currentUserId)
        .where('status', whereIn: ['sent', 'delivered'])
        .get();

    // Clear the badge.
    //
    // Group messages carry the chat id in `receiverId` rather than a user id,
    // so the query above never matches for them — a group therefore has to be
    // reset unconditionally or its count would climb forever.
    //
    // For 1-on-1 chats the reset is skipped when nothing was unread. That is
    // not just an optimisation: opening a brand-new conversation happens before
    // its chat document exists, and a merge-set would try to *create* that
    // document without a `participants` array, which the security rules
    // correctly reject.
    if (isGroup || unreadQuery.docs.isNotEmpty) {
      await _firestore.collection(AppConstants.chatsCollection).doc(chatId).set(
        {
          AppConstants.fieldUnreadCounts: {currentUserId: 0},
        },
        SetOptions(merge: true),
      );
    }

    if (unreadQuery.docs.isEmpty) return;

    // Firestore caps a write batch at 500 operations, so chunk rather than
    // throwing on a long-unread conversation.
    const batchLimit = 500;
    for (var i = 0; i < unreadQuery.docs.length; i += batchLimit) {
      final chunk = unreadQuery.docs.skip(i).take(batchLimit);
      final batch = _firestore.batch();
      for (final doc in chunk) {
        batch.update(doc.reference, {'status': MessageStatus.read.name});
      }
      await batch.commit();
    }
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
      // Resolve every counterpart up front and in parallel. The previous
      // version awaited each lookup inside the loop, so a list of ten chats
      // cost ten sequential round-trips before anything could render.
      await _warmUserCache(snap.docs, currentUserId, getUser);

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
            unreadCount: _unreadFor(data, currentUserId),
            isGroup: true,
            groupName: data['groupName'] as String?,
            groupPhotoUrl: data['groupPhotoUrl'] as String?,
            participants: participants,
            typingSince: _parseTypingSince(data['typingSince']),
          ));
        } else {
          // 1-on-1 logic
          final otherUserId =
              participants.firstWhere((id) => id != currentUserId, orElse: () => currentUserId);
          final otherUser = _cachedUser(otherUserId);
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
            isOtherUserOnline: otherUser.isPresent,
            otherUserLastSeen: otherUser.lastSeen,
            unreadCount: _unreadFor(data, currentUserId),
            participants: participants,
            typingSince: _parseTypingSince(data['typingSince']),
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
      AppConstants.fieldUnreadCounts: {for (final id in participants) id: 0},
    });

    return chatId;
  }

  /// Fetches any counterpart profiles that aren't cached (or have gone stale),
  /// all at once.
  static Future<void> _warmUserCache(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
    String currentUserId,
    Future<UserModel?> Function(String userId) getUser,
  ) async {
    final now = DateTime.now();
    final wanted = <String>{};

    for (final doc in docs) {
      final data = doc.data();
      if (data['isGroup'] as bool? ?? false) continue;

      final participants =
          List<String>.from(data[AppConstants.fieldParticipants] as List);
      final otherId = participants.firstWhere(
        (id) => id != currentUserId,
        orElse: () => currentUserId,
      );
      if (otherId == currentUserId) continue;

      final cached = _userCache[otherId];
      if (cached == null || now.difference(cached.fetchedAt) > _userCacheTtl) {
        wanted.add(otherId);
      }
    }

    if (wanted.isEmpty) return;

    final results = await Future.wait(wanted.map(getUser));
    for (final user in results) {
      if (user != null) {
        _userCache[user.id] = _CachedUser(user, DateTime.now());
      }
    }
  }

  static UserModel? _cachedUser(String userId) => _userCache[userId]?.user;

  /// Drops cached profiles. Called on sign-out so the next account cannot see
  /// the previous one's contacts.
  static void clearUserCache() => _userCache.clear();

  /// Reads this user's unread badge count off a chat document.
  static int _unreadFor(Map<String, dynamic> data, String userId) {
    final counts = data[AppConstants.fieldUnreadCounts];
    if (counts is! Map) return 0;
    final value = counts[userId];
    return value is num ? value.toInt().clamp(0, 999) : 0;
  }

  // ── Group membership ───────────────────────────────────────────────────────

  /// Adds [userIds] to an existing group.
  ///
  /// Uses `arrayUnion` so two people inviting at the same time can't clobber
  /// each other, and so re-adding an existing member is a no-op. New members
  /// start with a zeroed badge rather than inheriting a count from a
  /// conversation they couldn't see.
  Future<void> addParticipants({
    required String chatId,
    required List<String> userIds,
  }) async {
    if (userIds.isEmpty) return;

    await _firestore.collection(AppConstants.chatsCollection).doc(chatId).set(
      {
        AppConstants.fieldParticipants: FieldValue.arrayUnion(userIds),
        AppConstants.fieldUnreadCounts: {for (final id in userIds) id: 0},
      },
      SetOptions(merge: true),
    );
  }

  /// Removes the current user from a group.
  ///
  /// Only ever removes the caller — the security rules reject a write that
  /// drops anyone else, so this can't be used to evict people.
  Future<void> leaveGroup({
    required String chatId,
    required String userId,
  }) async {
    await _firestore.collection(AppConstants.chatsCollection).doc(chatId).set(
      {
        AppConstants.fieldParticipants: FieldValue.arrayRemove([userId]),
      },
      SetOptions(merge: true),
    );
  }

  /// Renames a group.
  Future<void> renameGroup({
    required String chatId,
    required String groupName,
  }) async {
    await _firestore
        .collection(AppConstants.chatsCollection)
        .doc(chatId)
        .update({'groupName': groupName});
  }

  /// Fetches the profiles of everyone in a chat, for the group info screen.
  Future<List<UserModel>> getParticipants(List<String> userIds) async {
    if (userIds.isEmpty) return const [];

    // `whereIn` caps at 30 values per query, so page through in chunks.
    const chunkSize = 30;
    final users = <UserModel>[];
    for (var i = 0; i < userIds.length; i += chunkSize) {
      final chunk = userIds.skip(i).take(chunkSize).toList();
      final snap = await _firestore
          .collection(AppConstants.usersCollection)
          .where(AppConstants.fieldId, whereIn: chunk)
          .get();
      users.addAll(snap.docs.map((d) => UserModel.fromJson(d.data())));
    }
    return users;
  }

  /// Reads the typing timestamps off a chat document.
  ///
  /// Values written by older builds were plain booleans with no timestamp, and
  /// are deliberately ignored: those are exactly the stranded flags this change
  /// exists to stop honouring.
  static Map<String, DateTime>? _parseTypingSince(dynamic data) {
    if (data is! Map) return null;
    final map = <String, DateTime>{};
    data.forEach((key, value) {
      if (value is Timestamp) map[key.toString()] = value.toDate();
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
