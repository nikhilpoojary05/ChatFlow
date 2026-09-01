import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/core/utils/app_date_utils.dart';
import 'package:real_time_chat/models/cached_chat_model.dart';
import 'package:real_time_chat/providers/auth_provider.dart';
import 'package:real_time_chat/providers/chat_provider.dart';
import 'package:real_time_chat/services/hive_service.dart';
import 'package:real_time_chat/views/shared/loading_widget.dart';
import 'package:real_time_chat/views/shared/user_avatar.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import 'package:real_time_chat/services/two_factor_service.dart';
import 'package:real_time_chat/views/auth/two_factor_verification_screen.dart';

/// The main screen showing the list of recent conversations.
class ChatListScreen extends ConsumerStatefulWidget {
  const ChatListScreen({super.key});

  @override
  ConsumerState<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends ConsumerState<ChatListScreen> {
  bool _isChecking2FA = true;
  String? _2faSecret;

  @override
  void initState() {
    super.initState();
    _check2FA();
  }

  Future<void> _check2FA() async {
    final user = ref.read(currentUserProvider).valueOrNull;
    final isVerified = ref.read(session2FaVerifiedProvider);

    // If already verified or no user yet, skip
    if (isVerified || user == null) {
      if (mounted) setState(() => _isChecking2FA = false);
      return;
    }

    final data = await TwoFactorService().get2FAData(user.id);
    if (mounted) {
      setState(() {
        _isChecking2FA = false;
        if (data != null && data['enabled'] == true) {
          _2faSecret = data['secret'];
        } else {
          // If not enabled, implicitly verify
          ref.read(session2FaVerifiedProvider.notifier).state = true;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isChecking2FA) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final isVerified = ref.watch(session2FaVerifiedProvider);
    if (!isVerified && _2faSecret != null) {
      // Hijack the screen to show Verification
      return TwoFactorVerificationScreen(
        secret: _2faSecret!,
        onVerified: () {
          ref.read(session2FaVerifiedProvider.notifier).state = true;
        }
      );
    }

    final chatsAsync = ref.watch(chatListStreamProvider);
    final currentUser = ref.watch(currentUserProvider).valueOrNull;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // AppBar replacement
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => context.push('/profile'),
                    child: UserAvatar(
                      photoUrl: currentUser?.photoUrl ?? '',
                      displayName: currentUser?.displayName ?? 'User',
                      isOnline: true,
                      radius: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Chats',
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    icon: Icon(Icons.more_vert_rounded, color: Theme.of(context).iconTheme.color),
                    color: Theme.of(context).colorScheme.surface,
                    onSelected: (value) {
                      if (value == 'settings') {
                        context.push('/settings');
                      } else if (value == 'signout') {
                        ref.read(authNotifierProvider.notifier).signOut();
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'settings',
                        child: Row(
                          children: [
                            Icon(Icons.settings_rounded, size: 18),
                            SizedBox(width: 10),
                            Text('Settings'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'signout',
                        child: Row(
                          children: [
                            Icon(Icons.logout_rounded, size: 18, color: AppTheme.errorColor),
                            SizedBox(width: 10),
                            Text('Sign Out', style: TextStyle(color: AppTheme.errorColor)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Search Bar Placeholder
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: TextField(
                decoration: InputDecoration(
                  hintText: 'Search chats...',
                  prefixIcon: Icon(Icons.search_rounded, color: Theme.of(context).hintColor),
                  filled: true,
                  fillColor: Theme.of(context).brightness == Brightness.dark
                      ? AppTheme.borderDark.withValues(alpha: 0.5)
                      : AppTheme.borderLight.withValues(alpha: 0.5),
                  contentPadding: const EdgeInsets.symmetric(vertical: 0),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppTheme.primaryColor, width: 1.5),
                  ),
                ),
              ),
            ),

            const SizedBox(height: 8),

            // Chats List Container
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                  child: chatsAsync.when(
                    loading: () {
                      final cached = HiveService.getCachedChats();
                      if (cached.isNotEmpty) {
                        return _ChatList(chats: cached, currentUserId: currentUser?.id);
                      }
                      return const ChatListShimmer();
                    },
                    error: (e, _) => EmptyStateWidget(
                      icon: Icons.wifi_off_rounded,
                      title: 'Connection Error',
                      subtitle: e.toString(),
                    ),
                    data: (chats) {
                      HiveService.cacheChats(chats);

                      if (chats.isEmpty) {
                        return const EmptyStateWidget(
                          icon: Icons.chat_bubble_outline_rounded,
                          title: 'No Conversations Yet',
                          subtitle: 'Tap the button below to start a new chat',
                        );
                      }
                      return _ChatList(chats: chats, currentUserId: currentUser?.id);
                    },
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      floatingActionButton: _NewChatFab(currentUserId: currentUser?.id),
    );
  }
}

// ── Chat list ─────────────────────────────────────────────────────────────

class _ChatList extends StatelessWidget {
  const _ChatList({required this.chats, this.currentUserId});

  final List<CachedChatModel> chats;

  /// Used to exclude our own typing signal from the indicator.
  final String? currentUserId;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.only(top: 8, bottom: 88), // space for FAB
      itemCount: chats.length,
      separatorBuilder: (context, index) => Divider(
        color: Theme.of(context).dividerColor,
        height: 1,
        indent: 76, // 16 + 56 (avatar) + 4 spacing
        endIndent: 16,
      ),
      itemBuilder: (context, index) {
        return _ChatTile(
          chat: chats[index],
          index: index,
          currentUserId: currentUserId,
        );
      },
    );
  }
}

class _ChatTile extends StatelessWidget {
  const _ChatTile({
    required this.chat,
    required this.index,
    this.currentUserId,
  });

  final CachedChatModel chat;
  final int index;
  final String? currentUserId;

  @override
  Widget build(BuildContext context) {
    final hasUnread = chat.unreadCount > 0;

    return Slidable(
      key: ValueKey(chat.chatId),
      startActionPane: ActionPane(
        motion: const DrawerMotion(),
        children: [
          SlidableAction(
            onPressed: (_) {
              // TODO: Implement pin in Hive
            },
            backgroundColor: AppTheme.primaryColor,
            foregroundColor: Colors.white,
            icon: chat.isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
            label: chat.isPinned ? 'Unpin' : 'Pin',
          ),
        ],
      ),
      endActionPane: ActionPane(
        motion: const DrawerMotion(),
        children: [
          SlidableAction(
            onPressed: (_) {
              // TODO: Implement mute in Hive
            },
            backgroundColor: Colors.orange,
            foregroundColor: Colors.white,
            icon: chat.isMuted ? Icons.notifications_active_rounded : Icons.notifications_off_rounded,
            label: chat.isMuted ? 'Unmute' : 'Mute',
          ),
          SlidableAction(
            onPressed: (_) {
              // TODO: Implement delete in Hive & Firestore
            },
            backgroundColor: AppTheme.errorColor,
            foregroundColor: Colors.white,
            icon: Icons.delete_outline_rounded,
            label: 'Delete',
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => context.push(
            '/chat/${chat.chatId}',
            extra: chat,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              // ── Avatar ────────────────────────────────────────────────────
              chat.isGroup
                  ? Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceVariant,
                        shape: BoxShape.circle,
                        border: Border.all(color: AppTheme.borderLight),
                      ),
                      child: const Icon(Icons.group_rounded, color: AppTheme.primaryColor),
                    )
                  : UserAvatar(
                      photoUrl: chat.otherUserPhotoUrl,
                      displayName: chat.otherUserName,
                      isOnline: chat.isOtherUserOnline,
                      radius: 28, // Slightly larger avatar
                    ),

              const SizedBox(width: 16),

              // ── Name + last message ────────────────────────────────────────
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            chat.otherUserName,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: hasUnread ? FontWeight.w700 : FontWeight.w600,
                                ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          AppDateUtils.formatChatListTime(chat.lastMessageTime),
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: hasUnread
                                    ? AppTheme.primaryColor
                                    : Theme.of(context).textTheme.bodySmall?.color,
                                fontWeight: hasUnread ? FontWeight.w600 : FontWeight.w500,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: chat.isSomeoneTyping(currentUserId)
                              ? Text(
                                  'typing...',
                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                        color: AppTheme.primaryColor,
                                        fontStyle: FontStyle.italic,
                                        fontWeight: FontWeight.w500,
                                      ),
                                ).animate(onPlay: (controller) => controller.repeat()).shimmer(duration: 1200.ms)
                              : Text(
                                  chat.lastMessage,
                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                        color: hasUnread
                                            ? Theme.of(context).textTheme.bodyLarge?.color
                                            : Theme.of(context).textTheme.bodySmall?.color,
                                        fontWeight: hasUnread ? FontWeight.w500 : FontWeight.w400,
                                      ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                        ),
                        if (hasUnread) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: const BoxDecoration(
                              color: AppTheme.primaryColor,
                              borderRadius: BorderRadius.all(Radius.circular(12)),
                            ),
                            child: Text(
                              '${chat.unreadCount}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          ),
        ),
      ),
    )
        .animate(delay: Duration(milliseconds: index * 40))
        .fadeIn(duration: 300.ms)
        .slideY(begin: 0.1, end: 0);
  }
}

// ── FAB ───────────────────────────────────────────────────────────────────

class _NewChatFab extends StatelessWidget {
  const _NewChatFab({this.currentUserId});

  final String? currentUserId;

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton(
      onPressed: () {
        showModalBottomSheet(
          context: context,
          backgroundColor: Theme.of(context).colorScheme.surface,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          builder: (context) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                Container(width: 40, height: 4, decoration: BoxDecoration(color: Theme.of(context).dividerColor, borderRadius: BorderRadius.circular(2))),
                const SizedBox(height: 16),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: AppTheme.primaryColor.withValues(alpha: 0.1), shape: BoxShape.circle),
                    child: const Icon(Icons.person_add_rounded, color: AppTheme.primaryColor),
                  ),
                  title: const Text('New Chat', style: TextStyle(fontWeight: FontWeight.w600)),
                  onTap: () {
                    Navigator.pop(context);
                    context.push('/users');
                  },
                ),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: AppTheme.secondaryColor.withValues(alpha: 0.1), shape: BoxShape.circle),
                    child: const Icon(Icons.group_add_rounded, color: AppTheme.secondaryColor),
                  ),
                  title: const Text('New Group', style: TextStyle(fontWeight: FontWeight.w600)),
                  onTap: () {
                    Navigator.pop(context);
                    context.push('/create-group');
                  },
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      },
      backgroundColor: AppTheme.primaryColor,
      foregroundColor: Colors.white,
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: const Icon(Icons.edit_rounded, size: 26),
    ).animate().scale(begin: const Offset(0, 0), delay: 400.ms, duration: 300.ms, curve: Curves.easeOutBack);
  }
}

