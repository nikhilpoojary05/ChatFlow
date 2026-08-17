import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/core/utils/app_date_utils.dart';
import 'package:real_time_chat/models/cached_chat_model.dart';
import 'package:real_time_chat/models/message_model.dart';
import 'package:real_time_chat/models/user_model.dart';
import 'package:real_time_chat/providers/auth_provider.dart';
import 'package:real_time_chat/providers/chat_provider.dart';
import 'package:real_time_chat/services/hive_service.dart';
import 'package:real_time_chat/views/chat_detail/widgets/chat_input_bar.dart';
import 'package:real_time_chat/views/chat_detail/widgets/message_bubble.dart';
import 'package:real_time_chat/views/chat_detail/widgets/forward_message_sheet.dart';
import 'package:real_time_chat/views/shared/loading_widget.dart';
import 'package:real_time_chat/views/shared/user_avatar.dart';
import 'package:real_time_chat/providers/settings_provider.dart';
import 'package:real_time_chat/providers/call_provider.dart';
import 'package:go_router/go_router.dart';

/// The main 1-on-1 chat screen.
///
/// - Streams messages in real-time from Firestore (falls back to Hive cache)
/// - Auto-scrolls to the latest message
/// - Marks messages as read on open
/// - Shows typing indicators and read receipts
class ChatDetailScreen extends ConsumerStatefulWidget {
  const ChatDetailScreen({
    super.key,
    required this.chat,
  });

  final CachedChatModel chat;

  @override
  ConsumerState<ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends ConsumerState<ChatDetailScreen> {
  final _scrollController = ScrollController();
  String? _replyingToMessage;

  String get chatId => widget.chat.chatId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _markAsRead();
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _markAsRead() async {
    final currentUser = ref.read(currentUserProvider).valueOrNull;
    if (currentUser == null) return;
    await ref.read(chatNotifierProvider.notifier).markAsRead(
          chatId: chatId,
          currentUserId: currentUser.id,
        );
  }

  void _scrollToBottom({bool animate = true}) {
    if (!_scrollController.hasClients) return;
    final maxExtent = _scrollController.position.maxScrollExtent;
    if (animate) {
      _scrollController.animateTo(
        maxExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    } else {
      _scrollController.jumpTo(maxExtent);
    }
  }

  void _setReply(String text) {
    setState(() {
      _replyingToMessage = text;
    });
  }

  void _cancelReply() {
    setState(() {
      _replyingToMessage = null;
    });
  }

  void _showForwardSheet(MessageModel message) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => ForwardMessageSheet(messageToForward: message),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(currentUserProvider).valueOrNull;
    final messagesAsync = ref.watch(messagesStreamProvider(chatId));
    final realTimeChat = ref.watch(chatStreamProvider(chatId)).valueOrNull ?? widget.chat;
    final settings = ref.watch(settingsProvider);

    // Cache messages to Hive whenever new ones arrive
    messagesAsync.whenData((messages) {
      HiveService.cacheMessages(chatId, messages);
      // Scroll to bottom on new message
      WidgetsBinding.instance.addPostFrameCallback(
          (_) => _scrollToBottom());
    });

    DecorationImage? bgImage;
    if (settings.chatWallpaper.startsWith('image:')) {
      try {
        final base64Str = settings.chatWallpaper.substring(6);
        bgImage = DecorationImage(
          image: MemoryImage(base64Decode(base64Str)),
          fit: BoxFit.cover,
        );
      } catch (_) {}
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: _buildAppBar(context, currentUser, realTimeChat),
      body: Container(
        decoration: BoxDecoration(
          image: bgImage,
        ),
        child: Column(
          children: [
            // ── Message list ─────────────────────────────────────────────────
          Expanded(
            child: messagesAsync.when(
              loading: () {
                // Show Hive-cached messages instantly
                final cached =
                    HiveService.getCachedMessages(chatId);
                if (cached.isNotEmpty) {
                  return _MessageList(
                    messages: cached,
                    currentUserId: currentUser?.id ?? '',
                    scrollController: _scrollController,
                    onReply: (msg) => _setReply(msg.text ?? 'Media'),
                    onForward: (msg) => _showForwardSheet(msg),
                    onReact: (msg, emoji) => ref.read(chatNotifierProvider.notifier).addReaction(
                          chatId: chatId,
                          messageId: msg.id,
                          emoji: emoji,
                          userId: currentUser?.id ?? '',
                        ),
                    onDeleteForEveryone: (msg) => ref.read(chatNotifierProvider.notifier).deleteMessageForEveryone(
                          chatId: chatId,
                          messageId: msg.id,
                        ),
                  );
                }
                return const AppLoadingIndicator(
                    label: 'Loading messages...');
              },
              error: (e, _) => Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline,
                        color: AppTheme.errorColor, size: 48),
                    const SizedBox(height: 12),
                    Text(
                      'Failed to load messages',
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: AppTheme.onSurfaceLight,
                      ),
                    ),
                    TextButton(
                      onPressed: () => ref.invalidate(
                          messagesStreamProvider(chatId)),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
              data: (messages) {
                if (messages.isEmpty) {
                  return const EmptyStateWidget(
                    icon: Icons.waving_hand_rounded,
                    title: 'Say Hello!',
                    subtitle: 'Start the conversation',
                  );
                }
                return _MessageList(
                  messages: messages,
                  currentUserId: currentUser?.id ?? '',
                  scrollController: _scrollController,
                  onReply: (msg) => _setReply(msg.text ?? 'Media'),
                  onForward: (msg) => _showForwardSheet(msg),
                  onReact: (msg, emoji) => ref.read(chatNotifierProvider.notifier).addReaction(
                        chatId: chatId,
                        messageId: msg.id,
                        emoji: emoji,
                        userId: currentUser?.id ?? '',
                      ),
                  onDeleteForEveryone: (msg) => ref.read(chatNotifierProvider.notifier).deleteMessageForEveryone(
                        chatId: chatId,
                        messageId: msg.id,
                      ),
                );
              },
            ),
          ),

          // Real-time typing bubble above the input bar
          if (realTimeChat.typingUsers?[realTimeChat.otherUserId] == true)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(left: 20, bottom: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceVariant,
                        borderRadius: BorderRadius.circular(24).copyWith(bottomLeft: Radius.zero),
                      ),
                      child: Text(
                        'typing...',
                        style: TextStyle(
                          color: AppTheme.primaryColor,
                          fontStyle: FontStyle.italic,
                          fontWeight: FontWeight.w600,
                        ),
                      ).animate(onPlay: (c) => c.repeat()).shimmer(duration: 1200.ms),
                    ),
                  ],
                ).animate().slideY(begin: 1, end: 0, duration: 250.ms).fadeIn(),
              ),
            ),

          // ── Input bar ────────────────────────────────────────────────────
          if (currentUser != null)
            if (currentUser.blockedUsers.contains(realTimeChat.otherUserId))
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 24),
                color: Theme.of(context).colorScheme.surface,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.block_rounded, size: 32, color: AppTheme.onSurfaceMutedLight),
                    const SizedBox(height: 8),
                    Text(
                      'You blocked this user.',
                      style: TextStyle(color: AppTheme.onSurfaceMutedLight, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              )
            else
              ChatInputBar(
                chatId: chatId,
                senderId: currentUser.id,
                receiverId: realTimeChat.isGroup ? chatId : realTimeChat.otherUserId, // receiver is chat ID for groups
                isGroup: realTimeChat.isGroup,
                senderName: currentUser.displayName,
                senderPhotoUrl: currentUser.photoUrl,
                replyingToMessage: _replyingToMessage,
                onCancelReply: _cancelReply,
              ),
        ],
      ),
    ),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context, UserModel? currentUser, CachedChatModel realTimeChat) {
    final isBlocked = currentUser?.blockedUsers.contains(realTimeChat.otherUserId) ?? false;
    final isTyping = realTimeChat.typingUsers?[realTimeChat.otherUserId] == true;
    return AppBar(
      backgroundColor: Theme.of(context).colorScheme.surface,
      elevation: 1,
      shadowColor: Colors.black.withOpacity(0.05),
      titleSpacing: 0,
      leading: IconButton(
        icon: Icon(Icons.arrow_back_ios_new_rounded,
            size: 20, color: AppTheme.primaryColor),
        onPressed: () => Navigator.of(context).pop(),
      ),
      title: Row(
        children: [
          Stack(
            children: [
              if (realTimeChat.isGroup)
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceVariant,
                    shape: BoxShape.circle,
                    border: Border.all(color: AppTheme.borderLight),
                  ),
                  child: const Icon(Icons.group_rounded, color: AppTheme.primaryColor, size: 20),
                )
              else
                UserAvatar(
                  photoUrl: realTimeChat.otherUserPhotoUrl,
                  displayName: realTimeChat.otherUserName,
                  isOnline: false, // Handle indicator manually for premium look
                  radius: 20,
                ),
              if (realTimeChat.isOtherUserOnline)
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: AppTheme.successColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: Theme.of(context).colorScheme.surface, width: 2),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  realTimeChat.otherUserName,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                  overflow: TextOverflow.ellipsis,
                ),
                isTyping
                    ? Text(
                        'typing...',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          fontStyle: FontStyle.italic,
                          color: AppTheme.primaryColor,
                        ),
                      ).animate(onPlay: (c) => c.repeat()).shimmer(duration: 1000.ms)
                    : Text(
                        realTimeChat.isGroup
                            ? '${realTimeChat.participants?.length ?? 0} members'
                            : (realTimeChat.isOtherUserOnline ? 'Online' : 'Offline'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: (realTimeChat.isOtherUserOnline && !realTimeChat.isGroup)
                              ? AppTheme.primaryColor
                              : Theme.of(context).textTheme.bodySmall?.color,
                        ),
                      ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        if (!isBlocked && !realTimeChat.isGroup) ...[
          IconButton(
            icon: const Icon(Icons.videocam_outlined,
                color: AppTheme.primaryColor),
            onPressed: () async {
              final currentUserId = ref.read(currentUserProvider).valueOrNull?.id;
              if (currentUserId != null) {
                await ref.read(callProvider.notifier).startCall(
                      realTimeChat.otherUserId,
                      realTimeChat.otherUserName,
                      true,
                    );
                if (context.mounted) {
                  context.push('/call');
                }
              }
            },
            tooltip: 'Video call',
          ),
          IconButton(
            icon: const Icon(Icons.call_outlined,
                color: AppTheme.primaryColor),
            onPressed: () async {
              final currentUserId = ref.read(currentUserProvider).valueOrNull?.id;
              if (currentUserId != null) {
                await ref.read(callProvider.notifier).startCall(
                      realTimeChat.otherUserId,
                      realTimeChat.otherUserName,
                      false,
                    );
                if (context.mounted) {
                  context.push('/call');
                }
              }
            },
            tooltip: 'Voice call',
          ),
        ],
        if (!realTimeChat.isGroup)
          PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert_rounded, color: AppTheme.primaryColor),
          onSelected: (value) async {
            if (value == 'block') {
              await ref.read(authNotifierProvider.notifier).blockUser(realTimeChat.otherUserId);
            } else if (value == 'unblock') {
              await ref.read(authNotifierProvider.notifier).unblockUser(realTimeChat.otherUserId);
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: isBlocked ? 'unblock' : 'block',
              child: Row(
                children: [
                  Icon(
                    isBlocked ? Icons.check_circle_outline_rounded : Icons.block_rounded,
                    color: isBlocked ? AppTheme.successColor : AppTheme.errorColor,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    isBlocked ? 'Unblock User' : 'Block User',
                    style: TextStyle(
                      color: isBlocked ? AppTheme.successColor : AppTheme.errorColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(width: 4),
      ],
    );
  }
}

// ── Message list ──────────────────────────────────────────────────────────

class _MessageList extends StatelessWidget {
  const _MessageList({
    required this.messages,
    required this.currentUserId,
    required this.scrollController,
    required this.onReply,
    required this.onForward,
    required this.onReact,
    required this.onDeleteForEveryone,
  });

  final List<MessageModel> messages;
  final String currentUserId;
  final ScrollController scrollController;
  final Function(MessageModel) onReply;
  final Function(MessageModel) onForward;
  final Function(MessageModel, String) onReact;
  final Function(MessageModel) onDeleteForEveryone;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      controller: scrollController,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: messages.length,
      itemBuilder: (context, index) {
        final message = messages[index];
        final isOwn = message.senderId == currentUserId;

        // Insert a date separator when the day changes between messages
        final showDateSep = index == 0 ||
            !AppDateUtils.isSameDay(
              messages[index - 1].timestamp,
              message.timestamp,
            );

        return Column(
          children: [
            if (showDateSep)
              DateSeparator(date: message.timestamp),
            MessageBubble(
              message: message,
              isOwn: isOwn,
              onReply: () => onReply(message),
              onForward: () => onForward(message),
              onReact: (emoji) => onReact(message, emoji),
              onDeleteForEveryone: () => onDeleteForEveryone(message),
            )
                .animate()
                .fadeIn(duration: 250.ms)
                .slideY(begin: 0.1, end: 0, duration: 200.ms),
          ],
        );
      },
    );
  }
}
