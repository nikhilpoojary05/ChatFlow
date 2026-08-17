import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/providers/auth_provider.dart';
import 'package:real_time_chat/providers/theme_provider.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // We use the theme explicitly to match current brightness
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? AppTheme.surfaceDark : AppTheme.surfaceLight;
    final backgroundColor = isDark ? AppTheme.backgroundDark : AppTheme.backgroundLight;

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        title: const Text('Settings'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => context.pop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: [
          _buildSettingsGroup(context, surfaceColor, [
            _SettingsItem(
              icon: Icons.vpn_key_rounded,
              color: Colors.blue,
              title: 'Account',
              onTap: () => context.push('/profile'),
            ),
            _SettingsItem(
              icon: Icons.lock_rounded,
              color: Colors.green,
              title: 'Privacy',
              onTap: () => context.push('/settings/privacy'),
            ),
            _SettingsItem(
              icon: Icons.security_rounded,
              color: Colors.redAccent,
              title: 'Security (2FA)',
              onTap: () => context.push('/settings/2fa'),
            ),
            _SettingsItem(
              icon: Icons.notifications_rounded,
              color: Colors.orange,
              title: 'Notifications',
              onTap: () => context.push('/settings/notifications'),
            ),
          ]),
          const SizedBox(height: 24),
          _buildSettingsGroup(context, surfaceColor, [
            _SettingsItem(
              icon: Icons.palette_rounded,
              color: Colors.purple,
              title: 'Appearance',
              onTap: () => _showAppearanceSheet(context, ref, surfaceColor),
            ),
            _SettingsItem(
              icon: Icons.chat_rounded,
              color: Colors.teal,
              title: 'Chat Settings',
              onTap: () => context.push('/settings/chat_settings'),
            ),
            _SettingsItem(
              icon: Icons.storage_rounded,
              color: Colors.blueGrey,
              title: 'Storage and Data',
              onTap: () => context.push('/settings/storage'),
            ),
          ]),
          const SizedBox(height: 24),
          _buildSettingsGroup(context, surfaceColor, [
            _SettingsItem(
              icon: Icons.help_rounded,
              color: Colors.indigo,
              title: 'Help',
              onTap: () => context.push('/settings/help'),
            ),
          ]),
          const SizedBox(height: 24),
          _buildSettingsGroup(context, surfaceColor, [
            _SettingsItem(
              icon: Icons.logout_rounded,
              color: AppTheme.errorColor,
              title: 'Log Out',
              hideChevron: true,
              onTap: () => _showLogoutConfirmation(context, ref),
            ),
          ]),
        ],
      ),
    );
  }

  void _showUnavailable(BuildContext context) {
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('Feature not yet available'),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        backgroundColor: AppTheme.primaryColor,
      ),
    );
  }

  void _showLogoutConfirmation(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Log Out'),
        content: const Text('Are you sure you want to log out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context); // Close dialog
              ref.read(authNotifierProvider.notifier).signOut();
            },
            child: const Text(
              'Log Out',
              style: TextStyle(color: AppTheme.errorColor, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _showAppearanceSheet(BuildContext context, WidgetRef ref, Color surfaceColor) {
    showModalBottomSheet(
      context: context,
      backgroundColor: surfaceColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return Consumer(
          builder: (context, ref, child) {
            final currentMode = ref.watch(themeProvider);
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Appearance',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 16),
                    ListTile(
                      leading: const Icon(Icons.brightness_auto_rounded),
                      title: const Text('System Default'),
                      trailing: currentMode == ThemeMode.system
                          ? const Icon(Icons.check_circle_rounded, color: AppTheme.primaryColor)
                          : null,
                      onTap: () => ref.read(themeProvider.notifier).setTheme(ThemeMode.system),
                    ),
                    ListTile(
                      leading: const Icon(Icons.light_mode_rounded),
                      title: const Text('Light'),
                      trailing: currentMode == ThemeMode.light
                          ? const Icon(Icons.check_circle_rounded, color: AppTheme.primaryColor)
                          : null,
                      onTap: () => ref.read(themeProvider.notifier).setTheme(ThemeMode.light),
                    ),
                    ListTile(
                      leading: const Icon(Icons.dark_mode_rounded),
                      title: const Text('Dark'),
                      trailing: currentMode == ThemeMode.dark
                          ? const Icon(Icons.check_circle_rounded, color: AppTheme.primaryColor)
                          : null,
                      onTap: () => ref.read(themeProvider.notifier).setTheme(ThemeMode.dark),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSettingsGroup(BuildContext context, Color surfaceColor, List<_SettingsItem> items) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: items.asMap().entries.map((entry) {
          final index = entry.key;
          final item = entry.value;
          return Column(
            children: [
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: item.color,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(item.icon, color: Colors.white, size: 20),
                ),
                title: Text(item.title, style: Theme.of(context).textTheme.titleMedium),
                trailing: item.hideChevron
                    ? null
                    : Icon(Icons.chevron_right_rounded,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? AppTheme.onSurfaceMutedDark
                            : AppTheme.onSurfaceMutedLight),
                onTap: item.onTap,
              ),
              if (index < items.length - 1)
                Divider(
                  indent: 60,
                  height: 1,
                  color: Theme.of(context).brightness == Brightness.dark
                      ? AppTheme.borderDark
                      : AppTheme.borderLight,
                ),
            ],
          );
        }).toList(),
      ),
    );
  }
}

class _SettingsItem {
  final IconData icon;
  final Color color;
  final String title;
  final VoidCallback onTap;
  final bool hideChevron;

  _SettingsItem({
    required this.icon,
    required this.color,
    required this.title,
    required this.onTap,
    this.hideChevron = false,
  });
}
