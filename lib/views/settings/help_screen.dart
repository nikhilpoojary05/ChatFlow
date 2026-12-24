import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Help'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
          onPressed: () => context.pop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: [
          const SizedBox(height: 32),
          Center(
            child: Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                gradient: AppTheme.primaryGradient,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(Icons.chat_bubble_rounded, color: Colors.white, size: 40),
            ),
          ),
          const SizedBox(height: 16),
          const Center(
            child: Text(
              'Konvo',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
          ),
          // Read from the running build rather than hardcoded.
          //
          // This said "Version 1.0.0+1" through fourteen releases, because it
          // was a string literal nobody updated. Anyone checking here to see
          // whether an update had installed would conclude it had not - which
          // makes every shipped fix look like no change at all.
          Center(
            child: FutureBuilder<PackageInfo>(
              future: PackageInfo.fromPlatform(),
              builder: (context, snapshot) {
                final info = snapshot.data;
                final label = info == null
                    ? 'Version…'
                    : 'Version ${info.version} (${info.buildNumber})';
                return Text(
                  label,
                  style: TextStyle(color: AppTheme.onSurfaceMuted(context)),
                );
              },
            ),
          ),
          const SizedBox(height: 48),
          _buildItem(context, 'Help Center', Icons.help_outline_rounded),
          const Divider(indent: 16, endIndent: 16),
          _buildItem(context, 'Contact Us', Icons.mail_outline_rounded),
          const Divider(indent: 16, endIndent: 16),
          _buildItem(context, 'Terms and Privacy Policy', Icons.description_outlined),
          const Divider(indent: 16, endIndent: 16),
          _buildItem(context, 'App Info', Icons.info_outline_rounded),
        ],
      ),
    );
  }

  Widget _buildItem(BuildContext context, String title, IconData icon) {
    return ListTile(
      leading: Icon(icon, color: AppTheme.primaryColor),
      title: Text(title),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () async {
        if (title == 'App Info') {
          final info = await PackageInfo.fromPlatform();
          if (!context.mounted) return;
          showAboutDialog(
            context: context,
            applicationName: 'Konvo',
            applicationVersion: '${info.version} (${info.buildNumber})',
            applicationIcon: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                gradient: AppTheme.primaryGradient,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.chat_bubble_rounded, color: Colors.white),
            ),
            children: const [
              Text('A beautifully designed real-time chat application built with Flutter and Firebase.'),
            ],
          );
        } else {
          showDialog(
            context: context,
            builder: (context) => AlertDialog(
              title: Text(title),
              content: Text('This is the content for $title.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close'),
                ),
              ],
            ),
          );
        }
      },
    );
  }
}
