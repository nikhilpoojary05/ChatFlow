import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/models/cached_chat_model.dart';
import 'package:real_time_chat/providers/auth_provider.dart';
import 'package:real_time_chat/providers/chat_provider.dart';
import 'package:real_time_chat/views/chat_list/widgets/member_picker.dart';

class CreateGroupScreen extends ConsumerStatefulWidget {
  const CreateGroupScreen({super.key});

  @override
  ConsumerState<CreateGroupScreen> createState() => _CreateGroupScreenState();
}

class _CreateGroupScreenState extends ConsumerState<CreateGroupScreen> {
  final _groupNameController = TextEditingController();
  final Map<String, PickableUser> _selected = {};
  bool _isCreating = false;

  @override
  void initState() {
    super.initState();
    // Keeps the Create button's enabled state in sync as the name is typed.
    _groupNameController.addListener(_onNameChanged);
  }

  @override
  void dispose() {
    _groupNameController.removeListener(_onNameChanged);
    _groupNameController.dispose();
    super.dispose();
  }

  void _onNameChanged() => setState(() {});

  bool get _canCreate =>
      _groupNameController.text.trim().isNotEmpty && _selected.isNotEmpty;

  void _toggle(PickableUser user) {
    setState(() {
      if (_selected.containsKey(user.id)) {
        _selected.remove(user.id);
      } else {
        _selected[user.id] = user;
      }
    });
  }

  Future<void> _createGroup() async {
    if (_isCreating) return;

    final groupName = _groupNameController.text.trim();
    final currentUser = ref.read(currentUserProvider).valueOrNull;
    if (currentUser == null) return;

    if (groupName.isEmpty) {
      _showError('Please enter a group name.');
      return;
    }
    if (_selected.isEmpty) {
      _showError('Add at least one other person.');
      return;
    }

    setState(() => _isCreating = true);

    final participants = [currentUser.id, ..._selected.keys];

    try {
      final chatId =
          await ref.read(chatNotifierProvider.notifier).createGroupChat(
                groupName: groupName,
                participants: participants,
              );

      if (!mounted) return;

      // Hand the new group to the chat screen directly. It could resolve the
      // conversation from its id alone, but the chat-list stream needs a beat
      // to catch up, and without this the screen would briefly render its
      // "conversation not found" state on the way in.
      final chat = CachedChatModel(
        chatId: chatId,
        // Groups have no single "other user"; the chat id stands in, matching
        // what ChatRepository.getChatsStream produces.
        otherUserId: chatId,
        otherUserName: groupName,
        otherUserPhotoUrl: '',
        lastMessage: 'Group created',
        lastMessageTime: DateTime.now(),
        isOtherUserOnline: false,
        isGroup: true,
        groupName: groupName,
        participants: participants,
      );

      // Drop straight into the new conversation instead of returning to the
      // list — creating a group and then having to hunt for it was the most
      // jarring part of the old flow. `pushReplacement` keeps Back going to
      // the chat list rather than back into this form.
      context.pushReplacement('/chat/$chatId', extra: chat);
    } catch (e) {
      if (mounted) {
        setState(() => _isCreating = false);
        _showError('Could not create the group. Please try again.');
      }
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: AppTheme.errorColor,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(currentUserProvider).valueOrNull;
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('New Group'),
        actions: [
          if (_isCreating)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            TextButton(
              onPressed: _canCreate ? _createGroup : null,
              child: const Text(
                'Create',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          // ── Group name ──────────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(16),
            color: theme.colorScheme.surface,
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: AppTheme.variant(context),
                    shape: BoxShape.circle,
                    border: Border.all(color: AppTheme.border(context)),
                  ),
                  child: const Icon(Icons.group_rounded,
                      color: AppTheme.primaryColor),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: TextField(
                    controller: _groupNameController,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: 'Group name',
                      border: UnderlineInputBorder(
                        borderSide: BorderSide(
                          color: AppTheme.primaryColor.withValues(alpha: 0.5),
                        ),
                      ),
                      enabledBorder: UnderlineInputBorder(
                        borderSide: BorderSide(color: AppTheme.border(context)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          SelectedMembersStrip(selected: _selected, onRemove: _toggle),

          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: theme.colorScheme.surfaceContainerHighest
                .withValues(alpha: 0.3),
            child: Text(
              _selected.isEmpty
                  ? 'ADD MEMBERS'
                  : '${_selected.length} MEMBER${_selected.length == 1 ? '' : 'S'} ADDED',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                letterSpacing: 1,
              ),
            ),
          ),

          Expanded(
            child: MemberPickerList(
              selected: _selected,
              onToggle: _toggle,
              excludeIds: {if (currentUser != null) currentUser.id},
            ),
          ),
        ],
      ),
    );
  }
}
