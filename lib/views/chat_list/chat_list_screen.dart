import 'package:real_time_chat/services/call_permission_service.dart';
import 'package:real_time_chat/services/chat_prefs_service.dart';
import 'package:flutter/foundation.dart';
import 'package:real_time_chat/views/shared/offline_banner.dart';
import 'package:real_time_chat/providers/media_provider.dart';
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

/// The filter chips above the conversation list.
enum _ChatFilter {
  all('All'),
  unread('Unread'),
  groups('Groups');

  const _ChatFilter(this.label);
  final String label;
}

class _ChatListScreenState extends ConsumerState<ChatListScreen> {
  bool _isChecking2FA = true;
  String? _2faSecret;

  _ChatFilter _filter = _ChatFilter.all;
  String _query = '';
  final TextEditingController _searchController = TextEditingController();

  /// Applies the search box, the selected chip, and this device's per-chat
  /// preferences.
  ///
  /// Pinned chats are lifted to the top and cleared ones are dropped, both
  /// read from [ChatPrefsService] rather than the model, whose isPinned and
  /// isMuted are rebuilt as false from every Firestore snapshot.
  List<CachedChatModel> _visible(List<CachedChatModel> chats) {
    final filtered = _matching(chats)
        .where((c) => !ChatPrefsService.isHidden(c.chatId, c.lastMessageTime))
        .toList();

    filtered.sort((a, b) {
      final aPinned = ChatPrefsService.isPinned(a.chatId);
      final bPinned = ChatPrefsService.isPinned(b.chatId);
      if (aPinned != bPinned) return aPinned ? -1 : 1;
      return b.lastMessageTime.compareTo(a.lastMessageTime);
    });
    return filtered;
  }

  List<CachedChatModel> _matching(List<CachedChatModel> chats) {
    return chats.where((chat) {
      switch (_filter) {
        case _ChatFilter.unread:
          if (chat.unreadCount == 0) return false;
          break;
        case _ChatFilter.groups:
          if (!chat.isGroup) return false;
          break;
        case _ChatFilter.all:
          break;
      }

      if (_query.isEmpty) return true;
      return chat.otherUserName.toLowerCase().contains(_query) ||
          chat.lastMessage.toLowerCase().contains(_query);
    }).toList();
  }

  @override
  void initState() {
    super.initState();
    _check2FA();

    // Android 14 installs this app with full-screen-intent permission denied,
    // and a denied permission does not announce itself — calls just quietly
    // stop appearing on a locked phone. Ask once, where the user can act on it.
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkCallPermission());

    // Start pulling recent video and voice notes onto the device while the
    // user is still reading the list, so opening a chat does not begin with a
    // spinner over media they already received.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(mediaPrefetchProvider);
    });
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  /// Prompts once if calls cannot take over the screen.
  Future<void> _checkCallPermission() async {
    if (await CallPermissionService.canShowFullScreenCalls()) return;
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text(
          'Calls cannot show on your lock screen until you allow full-screen '
          'notifications.',
        ),
        duration: const Duration(seconds: 8),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: 'Allow',
          onPressed: CallPermissionService.openSettings,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _check2FA() async {
    final user = ref.read(currentUserProvider).valueOrNull;
    final isVerified = ref.read(session2FaVerifiedProvider);

    // If already verified or no user yet, skip
    if (isVerified || user == null) {
      if (mounted) setState(() => _isChecking2FA = false);
      return;
    }

    // This is a Firestore .get(), and offline it throws `unavailable` unless
    // that exact document happens to be cached — which it never is for anyone
    // who has not enabled 2FA, because the document does not exist. The throw
    // used to escape this method entirely, so _isChecking2FA stayed true and
    // build() returned a bare CircularProgressIndicator forever. With no
    // connection the app opened to a spinner and never moved, which is why
    // none of the offline fallbacks below ever got a chance to run.
    Map<String, dynamic>? data;
    try {
      data = await TwoFactorService().get2FAData(user.id);
    } catch (e) {
      debugPrint('[2FA] check failed, continuing without it: $e');
      data = null;
    }

    if (!mounted) return;
    setState(() {
      // Set unconditionally. Whatever happens above, the screen must not be
      // left showing a spinner.
      _isChecking2FA = false;
      if (data != null && data['enabled'] == true) {
        _2faSecret = data['secret'];
      } else {
        // Includes the offline case: if we cannot determine whether 2FA is on,
        // let the user reach their saved conversations. The data is already on
        // this device and Firestore's rules still guard the server, so refusing
        // entry would protect nothing and make the app useless without signal.
        ref.read(session2FaVerifiedProvider.notifier).state = true;
      }
    });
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
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Chats',
                      style: Theme.of(context).textTheme.displayMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1,
                          ),
                    ),
                  ),
                  // Finding someone was buried in the overflow menu; it is the
                  // second thing anyone wants on this screen after reading.
                  GestureDetector(
                    onTap: () => context.go('/users'),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppTheme.variant(context),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(Icons.person_add_alt_1_rounded,
                          size: 20, color: AppTheme.onSurface(context)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => context.push('/profile'),
                    child: UserAvatar(
                      photoUrl: currentUser?.photoUrl ?? '',
                      displayName: currentUser?.displayName ?? 'User',
                      isOnline: true,
                      radius: 20,
                    ),
                  ),
                  const SizedBox(width: 4),
                  PopupMenuButton<String>(
                    icon: Icon(Icons.more_vert_rounded, color: Theme.of(context).iconTheme.color),
                    color: Theme.of(context).colorScheme.surface,
                    onSelected: (value) {
                      if (value == 'settings') {
                        context.go('/settings');
                      } else if (value == 'signout') {
                        ref.read(authNotifierProvider.notifier).signOut();
                      }
                    },
                    itemBuilder: (_) => [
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

            const ConnectionBanner(),

            // Search
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
              child: TextField(
                controller: _searchController,
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
                style: TextStyle(color: AppTheme.onSurface(context)),
                decoration: InputDecoration(
                  hintText: 'Search messages and people',
                  prefixIcon: Icon(Icons.search_rounded,
                      size: 20, color: AppTheme.onSurfaceMuted(context)),
                  filled: true,
                  fillColor: AppTheme.surface(context),
                  contentPadding: const EdgeInsets.symmetric(vertical: 0),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: AppTheme.border(context)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: AppTheme.border(context)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(
                        color: AppTheme.primaryColor, width: 1.5),
                  ),
                ),
              ),
            ),

            // Filters. These replace three trips through the overflow menu.
            SizedBox(
              height: 34,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  for (final filter in _ChatFilter.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: _FilterChip(
                        label: filter.label,
                        selected: _filter == filter,
                        onTap: () => setState(() => _filter = filter),
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 12),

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
                        return _ChatList(
                          chats: _visible(cached),
                          currentUserId: currentUser?.id,
                          onChanged: _refresh,
                        );
                      }
                      return const ChatListShimmer();
                    },
                    // A raw exception string told the user nothing they could
                    // act on. Say what it means and offer the retry.
                    // An error is not a reason to hide conversations that are
                    // already on the device. Losing signal used to replace the
                    // whole list with a Retry button, even though every chat
                    // was sitting in Hive the entire time. The error screen is
                    // now the last resort, for when there is genuinely nothing
                    // to show.
                    error: (e, _) {
                      final cached = _visible(HiveService.getCachedChats());
                      if (cached.isNotEmpty) {
                        return _ChatList(
                          chats: cached,
                          currentUserId: currentUser?.id,
                          onChanged: _refresh,
                        );
                      }
                      return EmptyStateWidget(
                        icon: Icons.wifi_off_rounded,
                        title: "Can't reach Konvo",
                        subtitle:
                            'Your conversations are safe. Check your connection '
                            'and try again.',
                        actionLabel: 'Retry',
                        onAction: () => ref.invalidate(chatListStreamProvider),
                      );
                    },
                    data: (chats) {
                      HiveService.cacheChats(chats);

                      if (chats.isEmpty) {
                        // Distinguish "nothing here" from "nothing matched",
                        // which are different problems with different fixes.
                        return EmptyStateWidget(
                          icon: Icons.chat_bubble_outline_rounded,
                          title: 'No conversations yet',
                          subtitle:
                              'Find someone you know and say hello. Your '
                              'messages are end-to-end encrypted.',
                          actionLabel: 'Find people',
                          onAction: () => context.go('/users'),
                        );
                      }

                      final visible = _visible(chats);
                      if (visible.isEmpty) {
                        return EmptyStateWidget(
                          icon: Icons.search_off_rounded,
                          title: 'Nothing here',
                          subtitle: _query.isEmpty
                              ? 'No chats match the ${_filter.label.toLowerCase()} filter.'
                              : 'No chats match "$_query".',
                          actionLabel: 'Clear filters',
                          onAction: () => setState(() {
                            _filter = _ChatFilter.all;
                            _query = '';
                            _searchController.clear();
                          }),
                        );
                      }
                      return _ChatList(
                        chats: visible,
                        currentUserId: currentUser?.id,
                        onChanged: _refresh,
                      );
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
  const _ChatList({
    required this.chats,
    this.currentUserId,
    required this.onChanged,
  });

  final List<CachedChatModel> chats;

  /// Used to exclude our own typing signal from the indicator.
  final String? currentUserId;

  /// Preferences live outside the Firestore stream, so toggling one produces
  /// no snapshot and nothing would repaint without this.
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    // Rows are separated by space and by the unread row's own fill rather than
    // by hairlines. Dividers made every conversation look equally important,
    // which is the opposite of what this screen is for.
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 96), // space for FAB
      itemCount: chats.length,
      separatorBuilder: (context, index) => const SizedBox(height: 2),
      itemBuilder: (context, index) {
        return _ChatTile(
          chat: chats[index],
          index: index,
          currentUserId: currentUserId,
          onChanged: onChanged,
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppTheme.primaryColor : AppTheme.surface(context),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? AppTheme.primaryColor : AppTheme.border(context),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : AppTheme.onSurfaceMuted(context),
          ),
        ),
      ),
    );
  }
}

class _ChatTile extends StatelessWidget {
  const _ChatTile({
    required this.chat,
    required this.index,
    required this.onChanged,
    this.currentUserId,
  });

  final CachedChatModel chat;
  final int index;
  final String? currentUserId;
  final VoidCallback onChanged;

  /// Clearing a conversation removes it from this device only.
  ///
  /// The Firestore document is shared with the other person, so deleting it
  /// would wipe their history too. Destructive and irreversible for someone
  /// who did not ask for it — so this clears the local copy and hides the row,
  /// and the chat returns if they message again.
  Future<void> _confirmClear(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete chat'),
        content: Text(
          'This removes ${chat.otherUserName} from your list and deletes the '
          'saved messages on this device. It does not delete the conversation '
          'for them, and the chat comes back if they message you again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              'Delete',
              style: TextStyle(
                  color: AppTheme.errorColor, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await HiveService.clearChatMessages(chat.chatId);
    await ChatPrefsService.clear(chat.chatId);
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final hasUnread = chat.unreadCount > 0;
    final isPinned = ChatPrefsService.isPinned(chat.chatId);
    final isMuted = ChatPrefsService.isMuted(chat.chatId);

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Slidable(
      key: ValueKey(chat.chatId),
      startActionPane: ActionPane(
        motion: const DrawerMotion(),
        children: [
          SlidableAction(
            onPressed: (context) async {
              final pinned = await ChatPrefsService.togglePin(chat.chatId);
              onChanged();
              _toast(context, pinned ? 'Pinned' : 'Unpinned');
            },
            backgroundColor: AppTheme.primaryColor,
            foregroundColor: Colors.white,
            icon: isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
            label: isPinned ? 'Unpin' : 'Pin',
          ),
        ],
      ),
      endActionPane: ActionPane(
        motion: const DrawerMotion(),
        children: [
          SlidableAction(
            onPressed: (context) async {
              final muted = await ChatPrefsService.toggleMute(chat.chatId);
              onChanged();
              _toast(context, muted ? 'Muted' : 'Unmuted');
            },
            backgroundColor: AppTheme.attentionColor,
            foregroundColor: Colors.white,
            icon: isMuted
                ? Icons.notifications_active_rounded
                : Icons.notifications_off_rounded,
            label: isMuted ? 'Unmute' : 'Mute',
          ),
          SlidableAction(
            onPressed: (context) => _confirmClear(context),
            backgroundColor: AppTheme.errorColor,
            foregroundColor: Colors.white,
            icon: Icons.delete_outline_rounded,
            label: 'Delete',
          ),
        ],
      ),
      child: Material(
        // Unread rows carry a faint tint of the brand colour. Combined with the
        // amber badge it means an unread conversation is identifiable from the
        // edge of vision, without reading a word.
        color: hasUnread
            ? AppTheme.primaryColor.withValues(alpha: 0.07)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => context.push(
            '/chat/${chat.chatId}',
            extra: chat,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              // ── Avatar ────────────────────────────────────────────────────
              chat.isGroup
                  ? Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        // Was hardcoded to the light palette, so group avatars
                        // glowed pale grey on the dark background.
                        color: AppTheme.variant(context),
                        shape: BoxShape.circle,
                        border: Border.all(color: AppTheme.border(context)),
                      ),
                      child: const Icon(Icons.group_rounded,
                          color: AppTheme.primaryColor),
                    )
                  : UserAvatar(
                      photoUrl: chat.otherUserPhotoUrl,
                      displayName: chat.otherUserName,
                      isOnline: chat.isOtherUserOnline,
                      radius: 26,
                    ),

              const SizedBox(width: 14),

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
                        if (isMuted) ...[
                          const SizedBox(width: 6),
                          Icon(Icons.notifications_off_rounded,
                              size: 14,
                              color: AppTheme.onSurfaceMuted(context)),
                        ],
                        if (isPinned) ...[
                          const SizedBox(width: 6),
                          Icon(Icons.push_pin_rounded,
                              size: 14,
                              color: AppTheme.onSurfaceMuted(context)),
                        ],
                        const SizedBox(width: 8),
                        Text(
                          AppDateUtils.formatChatListTime(chat.lastMessageTime),
                          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: hasUnread
                                    ? AppTheme.attentionColor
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
                          // Amber, not blue: blue is the app's action colour
                          // and is everywhere, so a blue badge disappeared into
                          // it. Amber appears nowhere else, so it always means
                          // "this is waiting for you".
                          Container(
                            constraints: const BoxConstraints(minWidth: 22),
                            height: 22,
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 7),
                            decoration: const BoxDecoration(
                              color: AppTheme.attentionColor,
                              borderRadius: BorderRadius.all(Radius.circular(11)),
                            ),
                            child: Text(
                              chat.unreadCount > 99 ? '99+' : '${chat.unreadCount}',
                              style: const TextStyle(
                                // Dark text: white on amber fails contrast.
                                color: Color(0xFF3A2A00),
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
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
                    context.go('/users');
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

/// Brief confirmation that a swipe action landed.
///
/// Without it the row simply slides shut and it is not obvious anything
/// happened — which is how these actions read even once they work.
void _toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
}
