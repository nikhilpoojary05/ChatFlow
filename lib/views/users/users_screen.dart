import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/models/cached_chat_model.dart';
import 'package:real_time_chat/models/user_model.dart';
import 'package:real_time_chat/providers/auth_provider.dart';
import 'package:real_time_chat/views/shared/user_avatar.dart';

/// Screen that allows searching for a specific user by username.
/// Replaces the global user list for privacy reasons.
class UsersScreen extends ConsumerStatefulWidget {
  const UsersScreen({super.key});

  @override
  ConsumerState<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends ConsumerState<UsersScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _isLoading = false;
  UserModel? _searchedUser;
  bool _hasSearched = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _performSearch() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) return;

    setState(() {
      _isLoading = true;
      _hasSearched = true;
      _searchedUser = null;
    });

    final repo = ref.read(authRepositoryProvider);
    final user = await repo.searchUserByUsername(query);

    setState(() {
      _searchedUser = user;
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(currentUserProvider).valueOrNull;

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppTheme.backgroundLight,
        centerTitle: true,
        title: Text(
          'Add Contact',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
                color: AppTheme.onSurfaceLight,
              ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: AppTheme.primaryColor),
          onPressed: () => context.pop(),
        ),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.person_add_alt_1_rounded),
            color: AppTheme.primaryColor,
            tooltip: 'Invite Friends',
            onPressed: () {
              Clipboard.setData(const ClipboardData(
                  text: 'Hey! Join me on ChatFlow: https://chatflow-ff577.web.app'));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Invite link copied!'),
                  backgroundColor: AppTheme.successColor,
                  behavior: SnackBarBehavior.floating,
                ),
              );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Container(
        margin: const EdgeInsets.only(top: 8),
        decoration: const BoxDecoration(
          color: AppTheme.surfaceLight,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Search by Username',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppTheme.onSurfaceMutedLight,
                    ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _searchController,
                keyboardType: TextInputType.text,
                decoration: InputDecoration(
                  hintText: 'john_doe',
                  prefixIcon: const Icon(Icons.alternate_email_rounded),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.arrow_forward_rounded, color: AppTheme.primaryColor),
                    onPressed: _performSearch,
                  ),
                ),
                onSubmitted: (_) => _performSearch(),
              ),
              const SizedBox(height: 32),
              
              if (_isLoading)
                const Center(child: CircularProgressIndicator())
              else if (_hasSearched && _searchedUser == null)
                Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.person_off_rounded, size: 64, color: AppTheme.borderLight),
                      const SizedBox(height: 16),
                      Text(
                        'User not found',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Check the username and try again.',
                        style: TextStyle(color: AppTheme.onSurfaceMutedLight),
                      ),
                    ],
                  ),
                ).animate().fadeIn()
              else if (_searchedUser != null)
                if (_searchedUser!.id == currentUser?.id)
                  Center(
                    child: Text(
                      'You cannot start a chat with yourself.',
                      style: TextStyle(color: AppTheme.onSurfaceMutedLight),
                    ),
                  ).animate().fadeIn()
                else
                  _UserTile(
                    user: _searchedUser!,
                    currentUserId: currentUser?.id ?? '',
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UserTile extends StatelessWidget {
  const _UserTile({
    required this.user,
    required this.currentUserId,
  });

  final UserModel user;
  final String currentUserId;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.backgroundLight,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          // Build the deterministic chat ID and navigate to the chat
          final chatId = CachedChatModel.buildChatId(currentUserId, user.id);
          final chat = CachedChatModel(
            chatId: chatId,
            otherUserId: user.id,
            otherUserName: user.displayName,
            otherUserPhotoUrl: user.photoUrl,
            lastMessage: '',
            lastMessageTime: DateTime.now(),
            isOtherUserOnline: user.isOnline,
          );
          context.push('/chat/$chatId', extra: chat);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          decoration: BoxDecoration(
            border: Border.all(color: AppTheme.primaryColor.withOpacity(0.2)),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              UserAvatar(
                photoUrl: user.photoUrl,
                displayName: user.displayName,
                isOnline: user.isOnline,
                radius: 26,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.displayName,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppTheme.onSurfaceLight,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Tap to chat',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w400,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chat_bubble_outline_rounded,
                color: AppTheme.primaryColor,
                size: 24,
              ),
            ],
          ),
        ),
      ),
    ).animate().fadeIn().slideY(begin: 0.1, end: 0);
  }
}
