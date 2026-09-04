import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/models/user_model.dart';
import 'package:real_time_chat/providers/auth_provider.dart';
import 'package:real_time_chat/providers/chat_provider.dart';
import 'package:real_time_chat/views/chat_list/widgets/member_picker.dart';
import 'package:real_time_chat/views/shared/loading_widget.dart';
import 'package:real_time_chat/views/shared/user_avatar.dart';

/// Group details: who's in it, adding more people, and leaving.
class GroupInfoScreen extends ConsumerWidget {
  const GroupInfoScreen({super.key, required this.chatId});

  final String chatId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chat = ref.watch(chatStreamProvider(chatId));
    final currentUser = ref.watch(currentUserProvider).valueOrNull;
    final theme = Theme.of(context);

    if (chat == null || currentUser == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Group Info')),
        body: const AppLoadingIndicator(label: 'Loading group...'),
      );
    }

    final memberIds = chat.participants ?? const <String>[];
    final membersAsync = ref.watch(chatParticipantsProvider(chatId));

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      // The app bar floats over the gradient rather than sitting on top of it
      // in a different colour, which left a hard seam across the header.
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text('Group Info'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.person_add_alt_1_rounded),
            tooltip: 'Add members',
            onPressed: () => _addMembers(context, ref, memberIds),
          ),
        ],
      ),
      body: ListView(
        children: [
          // ── Header ──────────────────────────────────────────────────────
          // Same gradient band as the profile screen. These are the app's two
          // "about this thing" pages and they used to look unrelated.
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: AppTheme.headerGradient,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
            ),
            padding: const EdgeInsets.fromLTRB(24, kToolbarHeight + 44, 24, 32),
            child: Column(
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                    border: Border.all(
                        color: Colors.white.withValues(alpha: 0.5), width: 2),
                  ),
                  child: const Icon(Icons.group_rounded,
                      color: Colors.white, size: 40),
                ),
                const SizedBox(height: 16),
                Text(
                  chat.groupName ?? chat.otherUserName,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${memberIds.length} member${memberIds.length == 1 ? '' : 's'}',
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: Colors.white.withValues(alpha: 0.85)),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // ── Members ─────────────────────────────────────────────────────
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              'MEMBERS',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ),

          Container(
            color: theme.colorScheme.surface,
            child: membersAsync.when(
              loading: () => const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Could not load members.',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
              data: (members) {
                final sorted = [...members]..sort((a, b) {
                    // Put the signed-in user first, then alphabetical.
                    if (a.id == currentUser.id) return -1;
                    if (b.id == currentUser.id) return 1;
                    return a.displayName
                        .toLowerCase()
                        .compareTo(b.displayName.toLowerCase());
                  });

                return Column(
                  children: [
                    for (final member in sorted)
                      _MemberRow(
                        member: member,
                        isSelf: member.id == currentUser.id,
                      ),
                  ],
                );
              },
            ),
          ),

          const SizedBox(height: 24),

          // ── Leave ───────────────────────────────────────────────────────
          Container(
            color: theme.colorScheme.surface,
            child: ListTile(
              leading: const Icon(Icons.logout_rounded,
                  color: AppTheme.errorColor),
              title: const Text(
                'Leave group',
                style: TextStyle(
                  color: AppTheme.errorColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () => _confirmLeave(context, ref, currentUser.id),
            ),
          ),

          const SizedBox(height: 32),
        ],
      ),
    );
  }

  Future<void> _addMembers(
    BuildContext context,
    WidgetRef ref,
    List<String> existingIds,
  ) async {
    final added = await showModalBottomSheet<List<PickableUser>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _AddMembersSheet(excludeIds: existingIds.toSet()),
    );

    if (added == null || added.isEmpty) return;

    try {
      await ref.read(chatNotifierProvider.notifier).addParticipants(
            chatId: chatId,
            userIds: added.map((u) => u.id).toList(),
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              added.length == 1
                  ? '${added.first.name} added to the group.'
                  : '${added.length} people added to the group.',
            ),
            backgroundColor: AppTheme.successColor,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not add members. Please try again.'),
            backgroundColor: AppTheme.errorColor,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _confirmLeave(
    BuildContext context,
    WidgetRef ref,
    String userId,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave group'),
        content: const Text(
          "You'll stop receiving messages from this group. "
          'Someone still in it can add you back.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              'Leave',
              style: TextStyle(
                color: AppTheme.errorColor,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await ref
          .read(chatNotifierProvider.notifier)
          .leaveGroup(chatId: chatId, userId: userId);
      if (context.mounted) context.go('/chats');
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not leave the group. Please try again.'),
            backgroundColor: AppTheme.errorColor,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member, required this.isSelf});

  final UserModel member;
  final bool isSelf;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: UserAvatar(
        photoUrl: member.photoUrl,
        displayName: member.displayName,
        isOnline: member.isPresent,
        radius: 22,
      ),
      title: Text(
        isSelf ? 'You' : member.displayName,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: member.username.isEmpty
          ? null
          : Text('@${member.username}',
              maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }
}

/// Bottom sheet wrapper around [MemberPickerList] used by "Add members".
class _AddMembersSheet extends StatefulWidget {
  const _AddMembersSheet({required this.excludeIds});

  final Set<String> excludeIds;

  @override
  State<_AddMembersSheet> createState() => _AddMembersSheetState();
}

class _AddMembersSheetState extends State<_AddMembersSheet> {
  final Map<String, PickableUser> _selected = {};

  void _toggle(PickableUser user) {
    setState(() {
      if (_selected.containsKey(user.id)) {
        _selected.remove(user.id);
      } else {
        _selected[user.id] = user;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.85,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Add members',
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton(
                  onPressed: _selected.isEmpty
                      ? null
                      : () => Navigator.pop(
                            context,
                            _selected.values.toList(),
                          ),
                  child: Text(
                    _selected.isEmpty ? 'Add' : 'Add (${_selected.length})',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
          SelectedMembersStrip(selected: _selected, onRemove: _toggle),
          Expanded(
            child: MemberPickerList(
              selected: _selected,
              onToggle: _toggle,
              excludeIds: widget.excludeIds,
            ),
          ),
        ],
      ),
    );
  }
}
