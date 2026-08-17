import 'package:hive_flutter/hive_flutter.dart';
import 'package:real_time_chat/core/constants/app_constants.dart';
import 'package:real_time_chat/models/cached_chat_model.dart';
import 'package:real_time_chat/models/message_model.dart';

/// Manages Hive local storage for offline caching of messages and chats.
///
/// Call [HiveService.init] once in [main] before running the app.
class HiveService {
  HiveService._();

  static late Box<MessageModel> _messagesBox;
  static late Box<CachedChatModel> _chatsBox;

  // ── Initialization ─────────────────────────────────────────────────────────

  /// Opens Hive boxes and registers type adapters.
  /// Must be called after [Hive.initFlutter()].
  static Future<void> init() async {
    // Register adapters (only once)
    if (!Hive.isAdapterRegistered(AppConstants.hiveMessageTypeId)) {
      Hive.registerAdapter(MessageModelAdapter());
    }
    if (!Hive.isAdapterRegistered(AppConstants.hiveCachedChatTypeId)) {
      Hive.registerAdapter(CachedChatModelAdapter());
    }
    if (!Hive.isAdapterRegistered(AppConstants.hiveMessageTypeEnumId)) {
      Hive.registerAdapter(MessageTypeAdapter());
    }
    if (!Hive.isAdapterRegistered(AppConstants.hiveMessageStatusEnumId)) {
      Hive.registerAdapter(MessageStatusAdapter());
    }

    _messagesBox = await Hive.openBox<MessageModel>(
        AppConstants.hiveMessagesBox);
    _chatsBox =
        await Hive.openBox<CachedChatModel>(AppConstants.hiveChatsBox);
  }

  // ── Messages ───────────────────────────────────────────────────────────────

  /// Persists a list of messages for a given [chatId].
  static Future<void> cacheMessages(
      String chatId, List<MessageModel> messages) async {
    // Use chatId-prefixed keys so multiple chats don't collide
    final entries = {for (final m in messages) '$chatId/${m.id}': m};
    await _messagesBox.putAll(entries);
  }

  /// Returns all cached messages for a given [chatId], sorted by timestamp.
  static List<MessageModel> getCachedMessages(String chatId) {
    return _messagesBox.values
        .where((m) =>
            _messagesBox.keys.contains('$chatId/${m.id}') ||
            true) // All keys are prefixed — filter by key prefix
        .where((m) => _messagesBox
            .toMap()
            .entries
            .any((e) =>
                e.key.toString().startsWith('$chatId/') && e.value == m))
        .toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
  }

  /// Clears all cached messages for a given [chatId].
  static Future<void> clearChatMessages(String chatId) async {
    final keysToDelete = _messagesBox
        .keys
        .where((k) => k.toString().startsWith('$chatId/'))
        .toList();
    await _messagesBox.deleteAll(keysToDelete);
  }

  // ── Chats ──────────────────────────────────────────────────────────────────

  /// Persists a list of [CachedChatModel] entries.
  static Future<void> cacheChats(List<CachedChatModel> chats) async {
    final entries = {for (final c in chats) c.chatId: c};
    await _chatsBox.putAll(entries);
  }

  /// Returns all cached chat summaries, sorted by most recent first.
  static List<CachedChatModel> getCachedChats() {
    return _chatsBox.values.toList()
      ..sort((a, b) => b.lastMessageTime.compareTo(a.lastMessageTime));
  }

  /// Closes all open Hive boxes. Call on app dispose.
  static Future<void> dispose() async {
    await _messagesBox.close();
    await _chatsBox.close();
  }
}
