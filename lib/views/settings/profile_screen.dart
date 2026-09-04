import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:real_time_chat/controllers/profile_controller.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/providers/auth_provider.dart';
import 'package:real_time_chat/views/shared/user_avatar.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentUser = ref.watch(currentUserProvider).valueOrNull;
    final profileState = ref.watch(profileControllerProvider);
    final isLoading = profileState is AsyncLoading;

    final name = currentUser?.displayName ?? 'User';
    final username = currentUser?.username ?? 'unknown';
    final about = currentUser?.about ?? 'Available';

    // Listen to profile controller for errors
    ref.listen<AsyncValue<void>>(
      profileControllerProvider,
      (_, state) {
        if (state.hasError && !state.isLoading) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(state.error.toString()),
              backgroundColor: AppTheme.errorColor,
            ),
          );
        }
      },
    );

    return Scaffold(
      backgroundColor: AppTheme.background(context),
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
          onPressed: () => context.pop(),
        ),
      ),
      // The gradient wraps the header rather than sitting behind it at a fixed
      // height. It used to be a 280px Positioned with the avatar, name and
      // username stacked on top — which came to roughly 280px on one device,
      // so the name landed exactly on the seam between the gradient and the
      // page. Status-bar height and the user's text-size setting both move
      // that content, so no fixed number could have been right. Wrapping means
      // the band is always exactly as tall as what it holds.
      body: Column(
        children: [
          Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: AppTheme.headerGradient,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
            ),
            child: SafeArea(
              bottom: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Clears the transparent AppBar floating above.
                  const SizedBox(height: kToolbarHeight),

                  // ── Interactive Avatar ─────────────────────────────────
                  Center(
                  child: GestureDetector(
                    onTap: isLoading
                        ? null
                        : () => ref.read(profileControllerProvider.notifier).pickAndUploadImage(),
                    child: Stack(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: UserAvatar(
                            photoUrl: currentUser?.photoUrl ?? '',
                            displayName: name,
                            isOnline: true,
                            radius: 65,
                          ),
                        ),

                        // Edit Badge
                        Positioned(
                          bottom: 4,
                          right: 4,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppTheme.surface(context),
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.15),
                                  blurRadius: 10,
                                  offset: Offset(0, 4),
                                )
                              ],
                            ),
                            child: const Icon(Icons.camera_alt_rounded,
                                color: AppTheme.primaryColor, size: 20),
                          ),
                        ),

                        // Loading Overlay
                        if (isLoading)
                          Positioned.fill(
                            child: Container(
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.4),
                                shape: BoxShape.circle,
                              ),
                              child: const Center(
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 3,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),

                  const SizedBox(height: 18),

                  // ── Header Text ───────────────────────────────────────────
                  Text(
                    name,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '@$username',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                  ),
                  const SizedBox(height: 28),
                ],
              ),
            ),
          ),

          // ── Settings Card ─────────────────────────────────────────────────
          Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppTheme.surface(context),
                      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
                    ),
                    child: ListView(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      children: [
                        _buildSectionHeader(context, 'Profile Details'),

                        _buildProfileTile(
                          context,
                          icon: Icons.person_outline_rounded,
                          title: 'Name',
                          subtitle: name,
                          onTap: isLoading ? null : () => _showEditNameDialog(context, ref, name),
                        ),

                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 32),
                          child: Divider(color: AppTheme.border(context), height: 1),
                        ),

                        _buildProfileTile(
                          context,
                          icon: Icons.alternate_email_rounded,
                          title: 'Username',
                          subtitle: username,
                          onTap: isLoading ? null : () => _showEditUsernameDialog(context, ref, username),
                        ),

                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 32),
                          child: Divider(color: AppTheme.border(context), height: 1),
                        ),

                        _buildProfileTile(
                          context,
                          icon: Icons.info_outline_rounded,
                          title: 'About',
                          subtitle: about,
                          onTap: isLoading ? null : () => _showEditAboutDialog(context, ref, about),
                        ),

                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: 32),
                          child: Divider(color: AppTheme.border(context), height: 1),
                        ),

                        _buildProfileTile(
                          context,
                          icon: Icons.tag_rounded,
                          title: 'User ID',
                          subtitle: currentUser?.id ?? '',
                          hideEditIcon: true,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  void _showEditNameDialog(BuildContext context, WidgetRef ref, String currentName) {
    final controller = TextEditingController(text: currentName);

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.surface(context),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text(
            'Edit Name',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
              color: AppTheme.onSurface(context),
            ),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            style: TextStyle(color: AppTheme.onSurface(context)),
            decoration: InputDecoration(
              hintText: 'Enter your name',
              filled: true,
              fillColor: AppTheme.background(context),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: AppTheme.primaryColor, width: 2),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancel', style: TextStyle(color: AppTheme.onSurfaceMuted(context))),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryColor,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () {
                ref.read(profileControllerProvider.notifier).updateName(controller.text);
                Navigator.pop(context);
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }

  void _showEditUsernameDialog(BuildContext context, WidgetRef ref, String currentUsername) {
    final controller = TextEditingController(text: currentUsername);

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.surface(context),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text(
            'Edit Username',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
              color: AppTheme.onSurface(context),
            ),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            style: TextStyle(color: AppTheme.onSurface(context)),
            decoration: InputDecoration(
              hintText: 'Enter new username',
              prefixText: '@',
              filled: true,
              fillColor: AppTheme.background(context),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: AppTheme.primaryColor, width: 2),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancel', style: TextStyle(color: AppTheme.onSurfaceMuted(context))),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryColor,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () {
                final val = controller.text.trim();
                final RegExp validCharacters = RegExp(r'^[a-zA-Z0-9_]+$');
                if (val.length < 3 || !validCharacters.hasMatch(val)) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Username must be at least 3 letters, numbers, or underscores.'),
                      backgroundColor: AppTheme.errorColor,
                    ),
                  );
                  return;
                }
                ref.read(profileControllerProvider.notifier).updateUsername(val);
                Navigator.pop(context);
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }

  void _showEditAboutDialog(BuildContext context, WidgetRef ref, String currentAbout) {
    final controller = TextEditingController(text: currentAbout);

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.surface(context),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text(
            'Edit About',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
              color: AppTheme.onSurface(context),
            ),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            style: TextStyle(color: AppTheme.onSurface(context)),
            decoration: InputDecoration(
              hintText: 'E.g. Available, At work',
              filled: true,
              fillColor: AppTheme.background(context),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: AppTheme.primaryColor, width: 2),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancel', style: TextStyle(color: AppTheme.onSurfaceMuted(context))),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primaryColor,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () {
                ref.read(profileControllerProvider.notifier).updateAbout(controller.text);
                Navigator.pop(context);
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: Text(
        title.toUpperCase(),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppTheme.onSurfaceMuted(context),
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
      ),
    );
  }

  Widget _buildProfileTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    VoidCallback? onTap,
    bool hideEditIcon = false,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: AppTheme.primaryColor, size: 22),
              ),
              SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppTheme.onSurfaceMuted(context),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: AppTheme.onSurface(context),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              if (!hideEditIcon)
                Icon(
                  Icons.edit_rounded,
                  size: 20,
                  color: AppTheme.onSurfaceMuted(context).withValues(alpha: 0.5),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
