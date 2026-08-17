import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/providers/settings_provider.dart';

class PrivacyScreen extends ConsumerWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Privacy'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => context.pop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: [
          SwitchListTile(
            title: const Text('Read Receipts'),
            subtitle: const Text('If turned off, you won\'t send or receive read receipts.'),
            value: settings.readReceipts,
            activeColor: AppTheme.primaryColor,
            onChanged: notifier.updateReadReceipts,
          ),
          const Divider(indent: 16, endIndent: 16),
          ListTile(
            title: const Text('Last Seen'),
            subtitle: Text(settings.lastSeenVisibility.toUpperCase()),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _showLastSeenDialog(context, settings.lastSeenVisibility, notifier),
          ),
          const Divider(indent: 16, endIndent: 16),
          ListTile(
            title: const Text('Profile Photo'),
            subtitle: Text(settings.profilePhotoVisibility.toUpperCase()),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _showProfilePhotoDialog(context, settings.profilePhotoVisibility, notifier),
          ),
        ],
      ),
    );
  }

  void _showLastSeenDialog(BuildContext context, String currentValue, SettingsNotifier notifier) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Last Seen Visibility'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: ['everyone', 'contacts', 'nobody'].map((val) {
              return RadioListTile<String>(
                title: Text(val.toUpperCase()),
                value: val,
                groupValue: currentValue,
                activeColor: AppTheme.primaryColor,
                onChanged: (newValue) {
                  if (newValue != null) notifier.updateLastSeenVisibility(newValue);
                  Navigator.pop(context);
                },
              );
            }).toList(),
          ),
        );
      },
    );
  }
  void _showProfilePhotoDialog(BuildContext context, String currentValue, SettingsNotifier notifier) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Profile Photo Visibility'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: ['everyone', 'contacts', 'nobody'].map((val) {
              return RadioListTile<String>(
                title: Text(val.toUpperCase()),
                value: val,
                groupValue: currentValue,
                activeColor: AppTheme.primaryColor,
                onChanged: (newValue) {
                  if (newValue != null) notifier.updateProfilePhotoVisibility(newValue);
                  Navigator.pop(context);
                },
              );
            }).toList(),
          ),
        );
      },
    );
  }
}
