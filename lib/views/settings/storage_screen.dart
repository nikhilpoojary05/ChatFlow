import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/providers/settings_provider.dart';

class StorageScreen extends ConsumerWidget {
  const StorageScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Storage and Data'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => context.pop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: [
          ListTile(
            title: const Text('Manage Storage'),
            subtitle: const Text('23.4 MB used'),
            leading: const Icon(Icons.pie_chart_rounded, color: AppTheme.primaryColor),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () {
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Storage Usage'),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildStorageRow('Photos', '12.4 MB', AppTheme.primaryColor),
                      const SizedBox(height: 8),
                      _buildStorageRow('Videos', '8.1 MB', AppTheme.accentViolet),
                      const SizedBox(height: 8),
                      _buildStorageRow('Documents', '2.9 MB', AppTheme.attentionColor),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close'),
                    ),
                  ],
                ),
              );
            },
          ),
          const Divider(indent: 16, endIndent: 16),
          SwitchListTile(
            title: const Text('Auto-Download Media'),
            subtitle: const Text('Automatically download photos and videos over Wi-Fi.'),
            value: settings.autoDownloadMedia,
            activeColor: AppTheme.primaryColor,
            onChanged: notifier.updateAutoDownloadMedia,
          ),
        ],
      ),
    );
  }

  Widget _buildStorageRow(String title, String size, Color color) {
    return Row(
      children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 12),
        Expanded(child: Text(title)),
        Text(size, style: const TextStyle(fontWeight: FontWeight.bold)),
      ],
    );
  }
}
