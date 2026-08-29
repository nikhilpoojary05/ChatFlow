import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/providers/auth_provider.dart';
import 'package:real_time_chat/providers/chat_provider.dart';
import 'package:real_time_chat/views/shared/user_avatar.dart';

/// A person who can be added to a group.
///
/// Candidates come from two places with different shapes — existing
/// conversations ([CachedChatModel]) and username lookups ([UserModel]) — so
/// they are normalised into this before being shown.
class PickableUser {
  const PickableUser({
    required this.id,
    required this.name,
    required this.photoUrl,
    this.isOnline = false,
  });

  final String id;
  final String name;
  final String photoUrl;
  final bool isOnline;

  @override
  bool operator ==(Object other) => other is PickableUser && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// The people the signed-in user already has a 1-on-1 conversation with.
///
/// This app deliberately has no browsable global user directory (see
/// [UsersScreen]), so prior conversations are what stands in for a contact
/// list. Anyone else is reachable by exact username through the search field.
final contactsProvider = Provider<List<PickableUser>>((ref) {
  final chats = ref.watch(chatListStreamProvider).valueOrNull ?? const [];

  final byId = <String, PickableUser>{};
  for (final chat in chats) {
    if (chat.isGroup) continue;
    byId[chat.otherUserId] = PickableUser(
      id: chat.otherUserId,
      name: chat.otherUserName,
      photoUrl: chat.otherUserPhotoUrl,
      isOnline: chat.isOtherUserOnline,
    );
  }

  final contacts = byId.values.toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return contacts;
});

/// A selectable list of people, backed by existing contacts plus username
/// search. Selection state is owned by the caller so it can be shown elsewhere
/// (a chip row, an app-bar counter) alongside the list.
class MemberPickerList extends ConsumerStatefulWidget {
  const MemberPickerList({
    super.key,
    required this.selected,
    required this.onToggle,
    this.excludeIds = const {},
  });

  /// Currently selected people, keyed by user id.
  final Map<String, PickableUser> selected;

  final void Function(PickableUser user) onToggle;

  /// People who can't be picked — the current user, and anyone already in the
  /// group when adding members to an existing one.
  final Set<String> excludeIds;

  @override
  ConsumerState<MemberPickerList> createState() => _MemberPickerListState();
}

class _MemberPickerListState extends ConsumerState<MemberPickerList> {
  final _searchController = TextEditingController();

  PickableUser? _searchResult;
  bool _isSearching = false;
  String? _searchError;
  bool _hasSearched = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;

    FocusScope.of(context).unfocus();
    setState(() {
      _isSearching = true;
      _hasSearched = true;
      _searchResult = null;
      _searchError = null;
    });

    try {
      final user =
          await ref.read(authRepositoryProvider).searchUserByUsername(query);
      if (!mounted) return;

      if (user == null) {
        setState(() => _searchError = 'No user with that username.');
      } else if (widget.excludeIds.contains(user.id)) {
        setState(() => _searchError = '${user.displayName} is already here.');
      } else {
        setState(() => _searchResult = PickableUser(
              id: user.id,
              name: user.displayName,
              photoUrl: user.photoUrl,
              isOnline: user.isPresent,
            ));
      }
    } catch (e) {
      if (mounted) setState(() => _searchError = 'Search failed. Try again.');
    } finally {
      if (mounted) setState(() => _isSearching = false);
    }
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {
      _searchResult = null;
      _searchError = null;
      _hasSearched = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final contacts = ref
        .watch(contactsProvider)
        .where((c) => !widget.excludeIds.contains(c.id))
        .toList();

    return Column(
      children: [
        // ── Username search ─────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              hintText: 'Add by username',
              prefixIcon: const Icon(Icons.alternate_email_rounded, size: 20),
              suffixIcon: _isSearching
                  ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : (_hasSearched
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 20),
                          onPressed: _clearSearch,
                          tooltip: 'Clear',
                        )
                      : IconButton(
                          icon: const Icon(Icons.search_rounded,
                              color: AppTheme.primaryColor),
                          onPressed: _search,
                          tooltip: 'Search',
                        )),
            ),
          ),
        ),

        if (_searchError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Row(
              children: [
                const Icon(Icons.info_outline_rounded,
                    size: 16, color: AppTheme.onSurfaceMutedLight),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _searchError!,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),

        if (_searchResult != null)
          _MemberTile(
            user: _searchResult!,
            isSelected: widget.selected.containsKey(_searchResult!.id),
            onTap: () => widget.onToggle(_searchResult!),
          ),

        const Divider(height: 1),

        // ── Existing contacts ───────────────────────────────────────────────
        Expanded(
          child: contacts.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.group_add_rounded,
                            size: 40, color: AppTheme.onSurfaceMutedLight),
                        const SizedBox(height: 12),
                        Text(
                          'No contacts yet',
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Search for someone by username to add them.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  itemCount: contacts.length,
                  itemBuilder: (context, index) {
                    final user = contacts[index];
                    return _MemberTile(
                      user: user,
                      isSelected: widget.selected.containsKey(user.id),
                      onTap: () => widget.onToggle(user),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile({
    required this.user,
    required this.isSelected,
    required this.onTap,
  });

  final PickableUser user;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: UserAvatar(
        photoUrl: user.photoUrl,
        displayName: user.name,
        isOnline: user.isOnline,
        radius: 20,
      ),
      title: Text(
        user.name,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      trailing: Icon(
        isSelected
            ? Icons.check_circle_rounded
            : Icons.radio_button_unchecked_rounded,
        color: isSelected
            ? AppTheme.primaryColor
            : Theme.of(context).textTheme.bodySmall?.color,
      ),
    );
  }
}

/// The horizontal strip of chosen members shown above the picker.
class SelectedMembersStrip extends StatelessWidget {
  const SelectedMembersStrip({
    super.key,
    required this.selected,
    required this.onRemove,
  });

  final Map<String, PickableUser> selected;
  final void Function(PickableUser user) onRemove;

  @override
  Widget build(BuildContext context) {
    if (selected.isEmpty) return const SizedBox.shrink();

    final members = selected.values.toList();
    return Container(
      height: 96,
      width: double.infinity,
      color: Theme.of(context).colorScheme.surface,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        itemCount: members.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final user = members[index];
          return SizedBox(
            width: 56,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    UserAvatar(
                      photoUrl: user.photoUrl,
                      displayName: user.name,
                      isOnline: false,
                      radius: 24,
                    ),
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: GestureDetector(
                        onTap: () => onRemove(user),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.cancel_rounded,
                              size: 18, color: AppTheme.onSurfaceMutedLight),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  user.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.labelSmall,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
