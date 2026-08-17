import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:real_time_chat/models/cached_chat_model.dart';
import 'package:real_time_chat/models/message_model.dart';
import 'package:real_time_chat/providers/auth_provider.dart';
import 'package:real_time_chat/repositories/auth_repository.dart';
import 'package:real_time_chat/repositories/chat_repository.dart';
import 'package:real_time_chat/services/hive_service.dart';

// ── Repository provider ────────────────────────────────────────────────────

/// Provides a singleton [ChatRepository] instance.
final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepository();
});

// ── Messages stream ────────────────────────────────────────────────────────

/// Family provider: streams real-time messages for a given [chatId].
///
/// Falls back to the Hive cache when the stream hasn't emitted yet (offline).
final messagesStreamProvider =
    StreamProvider.family<List<MessageModel>, String>((ref, chatId) {
  final user = ref.watch(currentUserProvider).valueOrNull;
  if (user == null) return const Stream.empty();
  
  return ref
      .watch(chatRepositoryProvider)
      .getMessagesStream(chatId, user.id);
});

/// Provides messages from the local Hive cache for a given [chatId].
/// Used as the initial data source before Firestore loads.
final cachedMessagesProvider =
    Provider.family<List<MessageModel>, String>((ref, chatId) {
  return HiveService.getCachedMessages(chatId);
});

// ── Chat list stream ───────────────────────────────────────────────────────

/// Streams the list of chats for the currently signed-in user.
final chatListStreamProvider =
    StreamProvider<List<CachedChatModel>>((ref) {
  final user = ref.watch(currentUserProvider).valueOrNull;
  if (user == null) return const Stream.empty();

  return ref.watch(chatRepositoryProvider).getChatsStream(
        currentUserId: user.id,
        getUser: ref.read(authRepositoryProvider).getUser,
      );
});

/// Streams a single chat for real-time typing/status updates in ChatDetailScreen.
final chatStreamProvider =
    StreamProvider.family<CachedChatModel?, String>((ref, chatId) {
  return ref.watch(chatListStreamProvider).whenData(
        (chats) => chats.firstWhere(
          (c) => c.chatId == chatId,
        ),
      );
});

// ── Chat message sender ────────────────────────────────────────────────────

/// [AsyncNotifier] that manages message send and read-receipt operations.
class ChatNotifier extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  ChatRepository get _repo => ref.read(chatRepositoryProvider);

  /// Sends a plain-text message.
  Future<void> sendTextMessage({
    required String chatId,
    required String senderId,
    required String receiverId,
    required String text,
    String? replyToMessageText,
    bool isGroup = false,
    String? senderName,
    String? senderPhotoUrl,
  }) async {
    if (text.trim().isEmpty) return;
    await _repo.sendMessage(
      chatId: chatId,
      senderId: senderId,
      receiverId: receiverId,
      text: text.trim(),
      messageType: MessageType.text,
      replyToMessageText: replyToMessageText,
      isGroup: isGroup,
      senderName: senderName,
      senderPhotoUrl: senderPhotoUrl,
    );
  }

  /// Sends an image message with a pre-uploaded media URL.
  Future<void> sendImageMessage({
    required String chatId,
    required String senderId,
    required String receiverId,
    required String mediaUrl,
    bool isGroup = false,
    String? senderName,
    String? senderPhotoUrl,
  }) async {
    await _repo.sendMessage(
      chatId: chatId,
      senderId: senderId,
      receiverId: receiverId,
      mediaUrl: mediaUrl,
      messageType: MessageType.image,
      isGroup: isGroup,
      senderName: senderName,
      senderPhotoUrl: senderPhotoUrl,
    );
  }

  /// Sends a video message with a pre-uploaded media URL.
  Future<void> sendVideoMessage({
    required String chatId,
    required String senderId,
    required String receiverId,
    required String mediaUrl,
    bool isGroup = false,
    String? senderName,
    String? senderPhotoUrl,
  }) async {
    await _repo.sendMessage(
      chatId: chatId,
      senderId: senderId,
      receiverId: receiverId,
      mediaUrl: mediaUrl,
      messageType: MessageType.video,
      isGroup: isGroup,
      senderName: senderName,
      senderPhotoUrl: senderPhotoUrl,
    );
  }

  /// Marks all unread messages in [chatId] as read.
  Future<void> markAsRead({
    required String chatId,
    required String currentUserId,
  }) async {
    await _repo.markMessagesAsRead(
      chatId: chatId,
      currentUserId: currentUserId,
    );
  }

  Future<void> addReaction({
    required String chatId,
    required String messageId,
    required String emoji,
    required String userId,
  }) async {
    await _repo.addReaction(
      chatId: chatId,
      messageId: messageId,
      emoji: emoji,
      userId: userId,
    );
  }

  Future<void> removeReaction({
    required String chatId,
    required String messageId,
    required String emoji,
    required String userId,
  }) async {
    await _repo.removeReaction(
      chatId: chatId,
      messageId: messageId,
      emoji: emoji,
      userId: userId,
    );
  }

  Future<void> deleteMessageForEveryone({
    required String chatId,
    required String messageId,
  }) async {
    await _repo.deleteMessageForEveryone(chatId: chatId, messageId: messageId);
  }

  Future<void> updateTypingStatus({
    required String chatId,
    required String userId,
    required bool isTyping,
  }) async {
    await _repo.updateTypingStatus(
      chatId: chatId,
      userId: userId,
      isTyping: isTyping,
    );
  }

  Future<String> createGroupChat({
    required String groupName,
    required List<String> participants,
    String? groupPhotoUrl,
  }) async {
    return await _repo.createGroupChat(
      groupName: groupName,
      participants: participants,
      groupPhotoUrl: groupPhotoUrl,
    );
  }
}

final chatNotifierProvider =
    AsyncNotifierProvider<ChatNotifier, void>(ChatNotifier.new);
