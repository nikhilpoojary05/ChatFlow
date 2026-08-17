import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/providers/settings_provider.dart';

class ChatSettingsScreen extends ConsumerWidget {
  const ChatSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chat Settings'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => context.pop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: [
          SwitchListTile(
            title: const Text('Enter is Send'),
            subtitle: const Text('Enter key will send your message.'),
            value: settings.enterToSend,
            activeColor: AppTheme.primaryColor,
            onChanged: notifier.updateEnterToSend,
          ),
          const Divider(indent: 16, endIndent: 16),
          ListTile(
            title: const Text('Chat Wallpaper'),
            subtitle: Text(settings.chatWallpaper.startsWith('image:') ? 'IMAGE' : settings.chatWallpaper.toUpperCase()),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _showWallpaperDialog(context, settings.chatWallpaper, notifier),
          ),
          const Divider(indent: 16, endIndent: 16),
          ListTile(
            title: const Text('Text Size'),
            subtitle: Text(settings.textSize.toUpperCase()),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _showTextSizeDialog(context, settings.textSize, notifier),
          ),
        ],
      ),
    );
  }
  void _showWallpaperDialog(BuildContext context, String currentValue, SettingsNotifier notifier) {
    // Determine the radio group value so it highlights 'image' even if it contains base64 data
    String groupValue = currentValue;
    if (currentValue.startsWith('image:')) {
      groupValue = 'image';
    }

    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Chat Wallpaper'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: ['default', 'solid', 'image'].map((val) {
              return RadioListTile<String>(
                title: Text(val.toUpperCase()),
                value: val,
                groupValue: groupValue,
                activeColor: AppTheme.primaryColor,
                onChanged: (newValue) async {
                  if (newValue == 'image') {
                    // Close the dialog first so we can show the picker
                    Navigator.pop(context);
                    
                    final picker = ImagePicker();
                    final XFile? image = await picker.pickImage(source: ImageSource.gallery);
                    if (image != null) {
                      final bytes = await image.readAsBytes();
                      final base64Str = base64Encode(bytes);
                      notifier.updateChatWallpaper('image:$base64Str');
                    }
                  } else if (newValue != null) {
                    notifier.updateChatWallpaper(newValue);
                    Navigator.pop(context);
                  }
                },
              );
            }).toList(),
          ),
        );
      },
    );
  }

  void _showTextSizeDialog(BuildContext context, String currentValue, SettingsNotifier notifier) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Text Size'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: ['small', 'medium', 'large'].map((val) {
              return RadioListTile<String>(
                title: Text(val.toUpperCase()),
                value: val,
                groupValue: currentValue,
                activeColor: AppTheme.primaryColor,
                onChanged: (newValue) {
                  if (newValue != null) notifier.updateTextSize(newValue);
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
