import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:real_time_chat/core/constants/app_constants.dart';
import 'package:real_time_chat/models/cached_chat_model.dart';
import 'package:real_time_chat/models/message_model.dart';
import 'package:real_time_chat/models/user_model.dart';
import 'package:real_time_chat/providers/auth_provider.dart';
import 'package:real_time_chat/repositories/chat_repository.dart';
import 'package:real_time_chat/services/hive_service.dart';

// ── Repository provider ────────────────────────────────────────────────────

/// Provides a singleton [ChatRepository] instance.
final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepository();
});

// ── Messages stream ────────────────────────────────────────────────────────

/// How many messages are currently being streamed for a given chat.
///
/// Starts at one page and grows as the user scrolls back through history.
/// Scoped per chat so paging into one conversation doesn't inflate the others.
final messageWindowProvider =
    StateProvider.family<int, String>((ref, chatId) {
  return AppConstants.messagePageSize;
});

/// Whether more history can still be loaded for [chatId] — i.e. the last
/// emission filled the whole window.
final hasMoreMessagesProvider =
    Provider.family<bool, String>((ref, chatId) {
  final window = ref.watch(messageWindowProvider(chatId));
  final messages = ref.watch(messagesStreamProvider(chatId)).valueOrNull;
  if (messages == null) return false;
  return messages.length >= window;
});

/// Family provider: streams real-time messages for a given [chatId].
///
/// Falls back to the Hive cache when the stream hasn't emitted yet (offline).
final messagesStreamProvider =
    StreamProvider.family<List<MessageModel>, String>((ref, chatId) {
  final user = ref.watch(currentUserProvider).valueOrNull;
  if (user == null) return const Stream.empty();

  final window = ref.watch(messageWindowProvider(chatId));

  return ref
      .watch(chatRepositoryProvider)
      .getMessagesStream(chatId, user.id, limit: window);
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

/// The live view of a single chat, for typing/presence updates in
/// ChatDetailScreen.
///
/// Returns null while the chat is not (yet) in the list — a brand-new
/// conversation has no chat document until its first message is sent, and
/// `firstWhere` without an `orElse` threw a StateError there.
///
/// This is a plain [Provider]: it was declared as a `StreamProvider` but its
/// body returned an `AsyncValue`, not a `Stream`, so it never type-checked.
final chatStreamProvider =
    Provider.family<CachedChatModel?, String>((ref, chatId) {
  final chats = ref.watch(chatListStreamProvider).valueOrNull;
  if (chats == null) return null;
  for (final chat in chats) {
    if (chat.chatId == chatId) return chat;
  }
  return null;
});

/// Resolves the profiles of everyone in a chat, for the group info screen.
///
/// Keyed by chat id rather than by the participant list: Riverpod families
/// compare their argument by equality, and Dart `List`s compare by identity, so
/// a `List<String>` key would spawn a fresh provider — and a fresh network
/// fetch — on every single rebuild.
///
/// The membership is projected to a joined string before being watched, so
/// this re-runs when someone actually joins or leaves and not merely because
/// the chat list re-emitted.
final chatParticipantsProvider =
    FutureProvider.family<List<UserModel>, String>((ref, chatId) {
  final memberKey = ref.watch(
    chatStreamProvider(chatId)
        .select((chat) => (chat?.participants ?? const <String>[]).join(',')),
  );
  if (memberKey.isEmpty) return Future.value(const <UserModel>[]);

  return ref.watch(chatRepositoryProvider).getParticipants(memberKey.split(','));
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
    List<String>? participants,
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
      participants: participants,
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
    List<String>? participants,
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
      participants: participants,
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
    List<String>? participants,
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
      participants: participants,
      senderName: senderName,
      senderPhotoUrl: senderPhotoUrl,
    );
  }

  /// Sends a recorded voice note with its length, so the bubble can show the
  /// duration before the clip is downloaded.
  Future<void> sendVoiceMessage({
    required String chatId,
    required String senderId,
    required String receiverId,
    required String mediaUrl,
    required int durationMs,
    bool isGroup = false,
    List<String>? participants,
    String? senderName,
    String? senderPhotoUrl,
  }) async {
    await _repo.sendMessage(
      chatId: chatId,
      senderId: senderId,
      receiverId: receiverId,
      mediaUrl: mediaUrl,
      messageType: MessageType.audio,
      isGroup: isGroup,
      participants: participants,
      senderName: senderName,
      senderPhotoUrl: senderPhotoUrl,
      voiceDuration: durationMs,
    );
  }

  /// Widens the streamed history window for [chatId] by one page.
  void loadMoreMessages(String chatId) {
    final notifier = ref.read(messageWindowProvider(chatId).notifier);
    notifier.state = notifier.state + AppConstants.messagePageSize;
  }

  /// Marks all unread messages in [chatId] as read.
  Future<void> markAsRead({
    required String chatId,
    required String currentUserId,
    bool isGroup = false,
  }) async {
    await _repo.markMessagesAsRead(
      chatId: chatId,
      currentUserId: currentUserId,
      isGroup: isGroup,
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

  /// Adds people to an existing group.
  Future<void> addParticipants({
    required String chatId,
    required List<String> userIds,
  }) async {
    await _repo.addParticipants(chatId: chatId, userIds: userIds);
  }

  /// Removes the current user from a group.
  Future<void> leaveGroup({
    required String chatId,
    required String userId,
  }) async {
    await _repo.leaveGroup(chatId: chatId, userId: userId);
  }

  /// Renames a group.
  Future<void> renameGroup({
    required String chatId,
    required String groupName,
  }) async {
    await _repo.renameGroup(chatId: chatId, groupName: groupName);
  }
}

final chatNotifierProvider =
    AsyncNotifierProvider<ChatNotifier, void>(ChatNotifier.new);
