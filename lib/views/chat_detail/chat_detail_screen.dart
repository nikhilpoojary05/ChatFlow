import 'package:real_time_chat/views/shared/offline_banner.dart';
import 'package:real_time_chat/services/media_cache_service.dart';
import 'dart:async';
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
    required this.chatId,
    this.initialChat,
  });

  /// The conversation to open. This is the only required input, so the screen
  /// can be reached from a deep link or a notification tap.
  final String chatId;

  /// Optional pre-loaded summary, passed when navigating from the chat list so
  /// the header renders immediately instead of flashing a loading state.
  final CachedChatModel? initialChat;

  @override
  ConsumerState<ChatDetailScreen> createState() => _ChatDetailScreenState();
}

class _ChatDetailScreenState extends ConsumerState<ChatDetailScreen> {
  final _scrollController = ScrollController();
  String? _replyingToMessage;

  /// Messages read out of Hive once on open, so the list has something to show
  /// before Firestore's first snapshot arrives. Read once rather than on every
  /// build — it touches disk.
  late final List<MessageModel> _initialCachedMessages =
      HiveService.getCachedMessages(chatId);

  /// Id of the newest message we've already animated in. Without this, every
  /// bubble replayed its entrance animation on each rebuild and each scroll.
  String? _lastAnimatedMessageId;

  bool _isLoadingMore = false;

  /// Re-renders periodically so a typing signal that stops being refreshed
  /// ages out on screen. Firestore only pushes a new snapshot when the document
  /// changes, and a client that vanished mid-typing never writes again — so
  /// without this the indicator would sit there until something else happened.
  Timer? _typingTicker;

  /// Cached wallpaper, keyed by the raw settings string it was decoded from.
  String? _wallpaperKey;
  DecorationImage? _wallpaperImage;

  String get chatId => widget.chatId;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _typingTicker = Timer.periodic(
      const Duration(seconds: 2),
      (_) {
        if (mounted) setState(() {});
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _markAsRead();
    });
  }

  @override
  void dispose() {
    _typingTicker?.cancel();
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  /// Pulls in an older page of history once the user reaches the top.
  void _onScroll() {
    if (!_scrollController.hasClients || _isLoadingMore) return;
    if (_scrollController.position.pixels > 200) return;
    if (!ref.read(hasMoreMessagesProvider(chatId))) return;

    _isLoadingMore = true;
    ref.read(chatNotifierProvider.notifier).loadMoreMessages(chatId);
    // The widened window arrives as a new snapshot; release the latch once it
    // has had a frame to land so we don't request several pages at once.
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      if (mounted) _isLoadingMore = false;
    });
  }

  /// Persists the latest snapshot and keeps the view pinned to the newest
  /// message. Runs from a listener rather than from `build`, which previously
  /// wrote to Hive and scheduled a scroll on *every* rebuild.
  void _onMessages(List<MessageModel> messages) {
    HiveService.cacheMessages(chatId, messages);
    HiveService.trimChatMessages(chatId);

    if (messages.isEmpty) return;
    final newestId = messages.last.id;
    if (newestId == _lastAnimatedMessageId) return;

    // Messages that arrive while the screen is open are read the moment they
    // land. Previously this only ran once in initState, so anything received
    // while the user sat looking at the conversation stayed unread until they
    // navigated away and back.
    _markAsRead();

    final isFirstLoad = _lastAnimatedMessageId == null;
    _lastAnimatedMessageId = newestId;

    // Only follow the conversation when the user is already near the bottom,
    // so arriving messages don't yank them out of the history they're reading.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final position = _scrollController.position;
      final atBottom =
          position.maxScrollExtent - position.pixels < 300;
      if (isFirstLoad || atBottom) {
        _scrollToBottom(animate: !isFirstLoad);
      }
    });
  }

  Future<void> _markAsRead() async {
    final currentUser = ref.read(currentUserProvider).valueOrNull;
    if (currentUser == null) return;
    final chat = ref.read(chatStreamProvider(chatId)) ?? widget.initialChat;
    await ref.read(chatNotifierProvider.notifier).markAsRead(
          chatId: chatId,
          currentUserId: currentUser.id,
          isGroup: chat?.isGroup ?? false,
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
    final chatsAsync = ref.watch(chatListStreamProvider);
    final realTimeChat =
        ref.watch(chatStreamProvider(chatId)) ?? widget.initialChat;

    // Arrived by deep link or notification and the chat list hasn't resolved
    // this conversation yet.
    if (realTimeChat == null) {
      return _buildUnresolved(context, isLoading: chatsAsync.isLoading);
    }

    final messagesAsync = ref.watch(messagesStreamProvider(chatId));
    final settings = ref.watch(settingsProvider);

    // Cache messages to Hive and follow the conversation when new ones arrive.
    // `ref.listen` fires only on an actual change, unlike the previous
    // `whenData` call which ran on every single rebuild.
    ref.listen<AsyncValue<List<MessageModel>>>(
      messagesStreamProvider(chatId),
      (_, next) => next.whenData(_onMessages),
    );

    final bgImage = _wallpaperFor(settings.chatWallpaper);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: _buildAppBar(context, currentUser, realTimeChat),
      body: Container(
        decoration: BoxDecoration(
          image: bgImage,
        ),
        child: Column(
          children: [
            const ConnectionBanner(),

            // ── Message list ─────────────────────────────────────────────────
          Expanded(
            child: messagesAsync.when(
              loading: () {
                // Show Hive-cached messages instantly
                final cached = _initialCachedMessages;
                if (cached.isNotEmpty) {
                  return _MessageList(
                    messages: cached,
                    newestMessageId: _lastAnimatedMessageId,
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
              // Losing signal must not hide messages already on the
              // device. The error card only appears when the cache is empty
              // too, which is the one case where there is nothing to show.
              //
              // Sits on a solid card: the chat wallpaper used to show straight
              // through this, which made the message unreadable.
              error: (e, _) {
                final cached = _initialCachedMessages;
                if (cached.isNotEmpty) {
                  return _MessageList(
                    messages: cached,
                    newestMessageId: _lastAnimatedMessageId,
                    currentUserId: currentUser?.id ?? '',
                    scrollController: _scrollController,
                    onReply: (msg) => _setReply(msg.text ?? 'Media'),
                    onForward: (msg) => _showForwardSheet(msg),
                    onReact: (msg, emoji) =>
                        ref.read(chatNotifierProvider.notifier).addReaction(
                              chatId: chatId,
                              messageId: msg.id,
                              emoji: emoji,
                              userId: currentUser?.id ?? '',
                            ),
                    onDeleteForEveryone: (msg) => ref
                        .read(chatNotifierProvider.notifier)
                        .deleteMessageForEveryone(
                          chatId: chatId,
                          messageId: msg.id,
                        ),
                  );
                }
                return Center(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 32),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 24, vertical: 20),
                  decoration: BoxDecoration(
                    color: AppTheme.surface(context),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: AppTheme.border(context)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline,
                          color: AppTheme.errorColor, size: 40),
                      const SizedBox(height: 12),
                      Text(
                        'Failed to load messages',
                        textAlign: TextAlign.center,
                        style:
                            Theme.of(context).textTheme.bodyLarge?.copyWith(
                                  color: AppTheme.onSurface(context),
                                  fontWeight: FontWeight.w600,
                                ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _friendlyError(e),
                        textAlign: TextAlign.center,
                        style:
                            Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: AppTheme.onSurfaceMuted(context),
                                ),
                      ),
                      TextButton(
                        onPressed: () =>
                            ref.invalidate(messagesStreamProvider(chatId)),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
                );
              },
              data: (messages) {
                // Warms anything the launch prefetch did not reach — an older
                // conversation, or media that arrived since.
                unawaited(
                    MediaCacheService.instance.warmForMessages(messages));

                if (messages.isEmpty) {
                  return const EmptyStateWidget(
                    icon: Icons.waving_hand_rounded,
                    title: 'Say Hello!',
                    subtitle: 'Start the conversation',
                  );
                }
                return _MessageList(
                  messages: messages,
                  newestMessageId: _lastAnimatedMessageId,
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
          if (realTimeChat.isSomeoneTyping(currentUser?.id))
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
                        color: AppTheme.variant(context),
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
                    Icon(Icons.block_rounded, size: 32, color: AppTheme.onSurfaceMuted(context)),
                    const SizedBox(height: 8),
                    Text(
                      'You blocked this user.',
                      style: TextStyle(color: AppTheme.onSurfaceMuted(context), fontWeight: FontWeight.w600),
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
                participants: realTimeChat.participants,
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

  /// Starts a call. The call UI appears by itself once state carries one.
  Future<void> _placeCall(CachedChatModel chat, {required bool hasVideo}) async {
    final me = ref.read(currentUserProvider).valueOrNull;
    if (me == null) return;

    // No navigation needed: IncomingCallOverlay renders the call screen as
    // soon as there is a call in state, from anywhere in the app.
    try {
      await ref.read(callProvider.notifier).startCall(
            chat.otherUserId,
            chat.otherUserName,
            hasVideo,
          );
    } catch (_) {
      // CallNotifier has already put a message in its state and torn the
      // attempt down; the call screen renders it. Nothing to add here.
    }
  }

  /// The subtitle under the conversation name.
  static String _presenceLabel(CachedChatModel chat) {
    if (chat.isGroup) {
      final count = chat.participants?.length ?? 0;
      return '$count member${count == 1 ? '' : 's'}';
    }
    if (chat.isOtherUserOnline) return 'Online';

    final lastSeen = chat.otherUserLastSeen;
    if (lastSeen == null) return 'Offline';
    return AppDateUtils.formatLastSeen(lastSeen);
  }

  /// Decodes the chat wallpaper once and reuses it.
  ///
  /// This used to run on every build, and `MemoryImage` keys off the byte list
  /// it was handed — so each rebuild produced a different key, evicting and
  /// reloading the image. That is the flicker. Rebuilds are frequent here
  /// (every incoming message, and the typing ticker), so the wallpaper was
  /// being thrown away and decoded again several times a second.
  DecorationImage? _wallpaperFor(String setting) {
    if (setting == _wallpaperKey) return _wallpaperImage;

    _wallpaperKey = setting;
    _wallpaperImage = null;

    if (setting.startsWith('image:')) {
      try {
        _wallpaperImage = DecorationImage(
          image: MemoryImage(base64Decode(setting.substring(6))),
          fit: BoxFit.cover,
        );
      } catch (_) {
        // Corrupt wallpaper data: fall back to no image rather than crashing.
      }
    }
    return _wallpaperImage;
  }

  /// Turns a raw exception into something a person can act on.
  static String _friendlyError(Object error) {
    final text = error.toString().toLowerCase();
    if (text.contains('permission-denied') || text.contains('permission denied')) {
      return "You don't have access to this conversation.";
    }
    if (text.contains('unavailable') || text.contains('network')) {
      return 'No connection. Check your internet and try again.';
    }
    if (text.contains('failed-precondition') || text.contains('index')) {
      return 'The server is still preparing this chat. Try again shortly.';
    }
    return 'Something went wrong loading this conversation.';
  }


  /// Shown when the screen is opened for a chat we can't describe yet — the
  /// chat list is still loading, or the id doesn't correspond to a
  /// conversation this user is part of.
  Widget _buildUnresolved(BuildContext context, {required bool isLoading}) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.surface,
        elevation: 1,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              size: 20, color: AppTheme.primaryColor),
          onPressed: () => Navigator.of(context).canPop()
              ? Navigator.of(context).pop()
              : context.go('/chats'),
        ),
      ),
      body: isLoading
          ? const AppLoadingIndicator(label: 'Opening conversation...')
          : const EmptyStateWidget(
              icon: Icons.search_off_rounded,
              title: 'Conversation not found',
              subtitle: 'It may have been removed, or you are not a member.',
            ),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context, UserModel? currentUser, CachedChatModel realTimeChat) {
    final isBlocked = currentUser?.blockedUsers.contains(realTimeChat.otherUserId) ?? false;
    final isTyping = realTimeChat.isSomeoneTyping(currentUser?.id);
    return AppBar(
      backgroundColor: Theme.of(context).colorScheme.surface,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 0,
      shape: Border(bottom: BorderSide(color: AppTheme.border(context))),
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
                    color: AppTheme.variant(context),
                    shape: BoxShape.circle,
                    border: Border.all(color: AppTheme.border(context)),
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
            child: GestureDetector(
              onTap: realTimeChat.isGroup
                  ? () => context.push('/group/$chatId')
                  : null,
              behavior: HitTestBehavior.opaque,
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
                        _presenceLabel(realTimeChat),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: (realTimeChat.isOtherUserOnline && !realTimeChat.isGroup)
                              ? AppTheme.successColor
                              : Theme.of(context).textTheme.bodySmall?.color,
                        ),
                      ),
              ],
            ),
            ),
          ),
        ],
      ),
      actions: [
        if (!isBlocked && !realTimeChat.isGroup) ...[
          IconButton(
            icon: const Icon(Icons.videocam_outlined,
                color: AppTheme.primaryColor),
            onPressed: () => _placeCall(realTimeChat, hasVideo: true),
            tooltip: 'Video call',
          ),
          IconButton(
            icon: const Icon(Icons.call_outlined,
                color: AppTheme.primaryColor),
            onPressed: () => _placeCall(realTimeChat, hasVideo: false),
            tooltip: 'Voice call',
          ),
        ],
        if (realTimeChat.isGroup)
          IconButton(
            icon: const Icon(Icons.info_outline_rounded,
                color: AppTheme.primaryColor),
            tooltip: 'Group info',
            onPressed: () => context.push('/group/$chatId'),
          )
        else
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
    this.newestMessageId,
  });

  final List<MessageModel> messages;

  /// Only this message animates in; older bubbles render statically so
  /// scrolling through history doesn't re-run an animation per row.
  final String? newestMessageId;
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

        final bubble = MessageBubble(
          message: message,
          isOwn: isOwn,
          onReply: () => onReply(message),
          onForward: () => onForward(message),
          onReact: (emoji) => onReact(message, emoji),
          onDeleteForEveryone: () => onDeleteForEveryone(message),
        );

        return Column(
          key: ValueKey(message.id),
          children: [
            if (showDateSep) DateSeparator(date: message.timestamp),
            if (message.id == newestMessageId)
              bubble
                  .animate()
                  .fadeIn(duration: 250.ms)
                  .slideY(begin: 0.1, end: 0, duration: 200.ms)
            else
              bubble,
          ],
        );
      },
    );
  }
}
