import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

/// Per-chat preferences held on this device: pinned, muted, and cleared.
///
/// These cannot live on [CachedChatModel]. That model is rebuilt from scratch
/// out of a Firestore snapshot every time anything in the conversation
/// changes, and its `isPinned`/`isMuted` fields were never populated from
/// anywhere — so a toggle written onto the model would survive until the next
/// snapshot and no longer. That is why the swipe actions appeared to do
/// nothing.
///
/// Kept deliberately local rather than in Firestore. Pinning and muting are
/// statements about how *this* device should behave, and syncing them would
/// mean a chat muted on a phone going silent on a laptop too.
class ChatPrefsService {
  ChatPrefsService._();

  static const String boxName = 'chatPrefsBox';
  static late Box _box;

  static Future<void> init() async {
    try {
      _box = await Hive.openBox(boxName);
    } catch (e) {
      // Same recovery as the other boxes: a preference is never worth blocking
      // startup over.
      debugPrint('[ChatPrefs] box unreadable, rebuilding: $e');
      await Hive.deleteBoxFromDisk(boxName);
      _box = await Hive.openBox(boxName);
    }
  }

  static Map _prefs(String chatId) {
    final raw = _box.get(chatId);
    return raw is Map ? raw : const {};
  }

  static Future<void> _write(String chatId, Map updates) async {
    final next = Map<String, dynamic>.from(_prefs(chatId))..addAll(updates.cast<String, dynamic>());
    await _box.put(chatId, next);
  }

  // ── Pin ────────────────────────────────────────────────────────────────────

  static bool isPinned(String chatId) => _prefs(chatId)['pinned'] == true;

  static Future<bool> togglePin(String chatId) async {
    final next = !isPinned(chatId);
    await _write(chatId, {'pinned': next});
    return next;
  }

  // ── Mute ───────────────────────────────────────────────────────────────────

  static bool isMuted(String chatId) => _prefs(chatId)['muted'] == true;

  static Future<bool> toggleMute(String chatId) async {
    final next = !isMuted(chatId);
    await _write(chatId, {'muted': next});
    return next;
  }

  // ── Clear ──────────────────────────────────────────────────────────────────

  /// When this chat was last cleared from the list, if ever.
  ///
  /// Deleting a conversation removes it from *this* device. It deliberately
  /// does not delete the Firestore document: that is shared with the other
  /// person, and wiping their copy of a conversation because you tidied up
  /// yours would be indefensible.
  static DateTime? clearedAt(String chatId) {
    final raw = _prefs(chatId)['clearedAt'];
    if (raw is! int) return null;
    return DateTime.fromMillisecondsSinceEpoch(raw);
  }

  static Future<void> clear(String chatId) =>
      _write(chatId, {'clearedAt': DateTime.now().millisecondsSinceEpoch});

  /// Whether the chat should be hidden given its latest activity.
  ///
  /// A cleared chat comes back the moment a new message arrives, which is what
  /// every messaging app does and what people expect: clearing is tidying up,
  /// not blocking someone.
  static bool isHidden(String chatId, DateTime lastMessageTime) {
    final cleared = clearedAt(chatId);
    if (cleared == null) return false;
    return !lastMessageTime.isAfter(cleared);
  }

  /// Drops every stored preference. Called on sign-out alongside the caches.
  static Future<void> clearAll() async {
    try {
      await _box.clear();
    } catch (e) {
      debugPrint('[ChatPrefs] clearAll failed: $e');
    }
  }
}
