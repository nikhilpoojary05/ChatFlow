import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/providers/settings_provider.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => context.pop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: [
          SwitchListTile(
            title: const Text('In-App Sounds'),
            subtitle: const Text('Play sounds for incoming and outgoing messages.'),
            value: settings.soundEnabled,
            activeColor: AppTheme.primaryColor,
            onChanged: notifier.updateSoundEnabled,
          ),
          const Divider(indent: 16, endIndent: 16),
          SwitchListTile(
            title: const Text('In-App Vibrate'),
            subtitle: const Text('Vibrate for incoming messages.'),
            value: settings.vibrateEnabled,
            activeColor: AppTheme.primaryColor,
            onChanged: notifier.updateVibrateEnabled,
          ),
        ],
      ),
    );
  }
}
