import 'package:real_time_chat/services/chat_prefs_service.dart';
import 'package:flutter/foundation.dart';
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

    _messagesBox = await _openBox<MessageModel>(AppConstants.hiveMessagesBox);
    _chatsBox = await _openBox<CachedChatModel>(AppConstants.hiveChatsBox);
    await ChatPrefsService.init();
  }

  /// Opens a box, discarding it and starting fresh if it cannot be read.
  ///
  /// These boxes are a disposable mirror of Firestore, so losing one costs a
  /// single refetch. Failing to open one, on the other hand, used to throw out
  /// of [init] before `runApp` and leave the user staring at a blank screen —
  /// which is exactly what a record written by an older schema did on upgrade.
  /// Never let a cache take the app down.
  static Future<Box<T>> _openBox<T>(String name) async {
    try {
      return await Hive.openBox<T>(name);
    } catch (e) {
      debugPrint('[Hive] Could not open "$name" ($e). Rebuilding it.');
      try {
        await Hive.deleteBoxFromDisk(name);
      } catch (deleteError) {
        debugPrint('[Hive] Could not delete "$name": $deleteError');
      }
      return Hive.openBox<T>(name);
    }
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
  ///
  /// Keys are `chatId/messageId`, so a single pass over the keys is enough.
  /// The previous implementation rebuilt the entire box into a map *per
  /// message* and compared models by identity, making this O(n²) over every
  /// cached message in every conversation — on the UI thread, on every build.
  static List<MessageModel> getCachedMessages(String chatId) {
    final prefix = '$chatId/';
    final messages = <MessageModel>[];

    for (final key in _messagesBox.keys) {
      if (key is! String || !key.startsWith(prefix)) continue;
      final message = _messagesBox.get(key);
      if (message != null) messages.add(message);
    }

    messages.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return messages;
  }

  /// Caps the on-disk message cache for a chat to the [keep] most recent
  /// messages so long-running conversations don't grow the box without bound.
  static Future<void> trimChatMessages(String chatId, {int keep = 200}) async {
    final prefix = '$chatId/';
    final keys = _messagesBox.keys
        .whereType<String>()
        .where((k) => k.startsWith(prefix))
        .toList();
    if (keys.length <= keep) return;

    keys.sort((a, b) {
      final ta = _messagesBox.get(a)?.timestamp;
      final tb = _messagesBox.get(b)?.timestamp;
      if (ta == null || tb == null) return 0;
      return ta.compareTo(tb);
    });
    await _messagesBox.deleteAll(keys.take(keys.length - keep));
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

  /// Wipes every cached message and chat. Called on sign-out so the next
  /// account signing in on this device never sees the previous user's
  /// conversations flash up from the offline cache.
  static Future<void> clearAll() async {
    await _messagesBox.clear();
    await _chatsBox.clear();
    await ChatPrefsService.clearAll();
  }

  /// Closes all open Hive boxes. Call on app dispose.
  static Future<void> dispose() async {
    await _messagesBox.close();
    await _chatsBox.close();
  }
}
