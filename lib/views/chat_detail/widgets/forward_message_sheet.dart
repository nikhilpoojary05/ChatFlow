import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/models/cached_chat_model.dart';
import 'package:real_time_chat/models/message_model.dart';
import 'package:real_time_chat/providers/auth_provider.dart';
import 'package:real_time_chat/providers/chat_provider.dart';
import 'package:real_time_chat/services/hive_service.dart';
import 'package:real_time_chat/views/shared/user_avatar.dart';

class ForwardMessageSheet extends ConsumerWidget {
  const ForwardMessageSheet({super.key, required this.messageToForward});

  final MessageModel messageToForward;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chatsAsync = ref.watch(chatListStreamProvider);
    final currentUser = ref.watch(currentUserProvider).valueOrNull;

    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.only(top: 24, bottom: 24),
      height: MediaQuery.of(context).size.height * 0.6,
      child: Column(
        children: [
          Text(
            'Forward to...',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.onSurfaceLight,
                ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: chatsAsync.when(
              loading: () {
                final cached = HiveService.getCachedChats();
                if (cached.isNotEmpty) {
                  return _ForwardChatList(
                    chats: cached,
                    message: messageToForward,
                    currentUserId: currentUser?.id ?? '',
                  );
                }
                return const Center(child: CircularProgressIndicator());
              },
              error: (e, _) => Center(child: Text('Error: $e')),
              data: (chats) {
                if (chats.isEmpty) {
                  return const Center(
                    child: Text('No active chats to forward to.', style: TextStyle(color: AppTheme.onSurfaceMutedLight)),
                  );
                }
                return _ForwardChatList(
                  chats: chats,
                  message: messageToForward,
                  currentUserId: currentUser?.id ?? '',
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ForwardChatList extends ConsumerWidget {
  const _ForwardChatList({
    required this.chats,
    required this.message,
    required this.currentUserId,
  });

  final List<CachedChatModel> chats;
  final MessageModel message;
  final String currentUserId;

  Future<void> _forwardMessage(BuildContext context, WidgetRef ref, CachedChatModel chat) async {
    Navigator.pop(context);
    
    // We handle forwarding properly by routing it through the chatNotifier
    // which delegates to the repository.
    final notifier = ref.read(chatNotifierProvider.notifier);
    
    if (message.messageType == MessageType.text) {
      // The sendMessage method in chatRepository is where isForwarded goes,
      // but chatNotifier doesn't expose it directly yet.
      // Since chatNotifier passes through to chatRepository, we will invoke the repo directly for forwarding.
      await ref.read(chatRepositoryProvider).sendMessage(
        chatId: chat.chatId,
        senderId: currentUserId,
        receiverId: chat.otherUserId,
        text: message.text,
        isForwarded: true,
      );
    } else if (message.messageType == MessageType.image) {
      await ref.read(chatRepositoryProvider).sendMessage(
        chatId: chat.chatId,
        senderId: currentUserId,
        receiverId: chat.otherUserId,
        mediaUrl: message.mediaUrl,
        messageType: MessageType.image,
        isForwarded: true,
      );
    } else if (message.messageType == MessageType.video) {
      await ref.read(chatRepositoryProvider).sendMessage(
        chatId: chat.chatId,
        senderId: currentUserId,
        receiverId: chat.otherUserId,
        mediaUrl: message.mediaUrl,
        messageType: MessageType.video,
        isForwarded: true,
      );
    }

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Message forwarded to ${chat.otherUserName}'),
          backgroundColor: AppTheme.successColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListView.builder(
      itemCount: chats.length,
      itemBuilder: (context, index) {
        final chat = chats[index];
        return ListTile(
          leading: UserAvatar(
            photoUrl: chat.otherUserPhotoUrl,
            displayName: chat.otherUserName,
            isOnline: chat.isOtherUserOnline,
            radius: 20,
          ),
          title: Text(
            chat.otherUserName,
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: AppTheme.onSurfaceLight,
            ),
          ),
          trailing: IconButton(
            icon: const Icon(Icons.send_rounded, color: AppTheme.primaryColor),
            onPressed: () => _forwardMessage(context, ref, chat),
          ),
          onTap: () => _forwardMessage(context, ref, chat),
        );
      },
    );
  }
}
