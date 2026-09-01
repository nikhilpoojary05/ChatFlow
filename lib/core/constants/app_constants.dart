/// App-wide constant values — collection names, keys, and config.
library;

class AppConstants {
  AppConstants._();

  // Firestore collections
  static const String usersCollection = 'users';
  static const String chatsCollection = 'chats';
  static const String messagesSubcollection = 'messages';

  // Firestore field names
  static const String fieldId = 'id';
  static const String fieldDisplayName = 'displayName';
  static const String fieldPhotoUrl = 'photoUrl';
  static const String fieldIsOnline = 'isOnline';
  static const String fieldLastSeen = 'lastSeen';
  static const String fieldFcmToken = 'fcmToken';
  static const String fieldTimestamp = 'timestamp';
  static const String fieldStatus = 'status';
  static const String fieldParticipants = 'participants';
  static const String fieldLastMessage = 'lastMessage';
  static const String fieldLastMessageTime = 'lastMessageTime';
  static const String fieldLastMessageSenderId = 'lastMessageSenderId';
  static const String fieldUnreadCounts = 'unreadCounts';

  // Firebase Storage
  static const String storageChatMedia = 'chat_media';

  // Hive box names
  static const String hiveMessagesBox = 'messagesBox';
  static const String hiveChatsBox = 'chatsBox';

  // Hive type IDs
  static const int hiveMessageTypeId = 0;
  static const int hiveCachedChatTypeId = 1;
  static const int hiveMessageTypeEnumId = 2;
  static const int hiveMessageStatusEnumId = 3;

  // Notification channel
  static const String notificationChannelId = 'chat_messages';
  static const String notificationChannelName = 'Chat Messages';
  static const String notificationChannelDesc =
      'Notifications for new chat messages';

  // Calls need their own channel: Android only permits a full-screen
  // notification from a channel declared at max importance.
  static const String callChannelId = 'incoming_calls';
  static const String callChannelName = 'Incoming Calls';
  static const String callChannelDesc =
      'Ringing for incoming voice and video calls';

  // App
  static const String appName = 'ChatFlow';
  static const int messagePageSize = 30;
}
