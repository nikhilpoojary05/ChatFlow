import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/providers/connectivity_provider.dart';

/// A slim strip reporting the network state.
///
/// Two states, deliberately asymmetric. Offline persists, because it explains
/// something the user keeps needing to know: what they are looking at is
/// saved, and new messages are not arriving. Back online is transient, because
/// it is news for a moment and then it is just the normal state — a permanent
/// "you are online" strip would be noise occupying real screen space forever.
class ConnectionBanner extends ConsumerStatefulWidget {
  const ConnectionBanner({super.key});

  @override
  ConsumerState<ConnectionBanner> createState() => _ConnectionBannerState();
}

class _ConnectionBannerState extends ConsumerState<ConnectionBanner> {
  /// How long the reconnection notice stays before dismissing itself.
  static const _reconnectedFor = Duration(seconds: 3);

  bool _showReconnected = false;
  bool? _wasOffline;
  Timer? _hideTimer;

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  void _onConnectivityChanged(bool offline) {
    // Only announce a genuine offline → online transition. Without the
    // _wasOffline check this would flash "Back online" on every cold start,
    // announcing something that was never in doubt.
    if (_wasOffline == true && !offline) {
      _hideTimer?.cancel();
      setState(() => _showReconnected = true);
      _hideTimer = Timer(_reconnectedFor, () {
        if (mounted) setState(() => _showReconnected = false);
      });
    }

    // Going offline again supersedes the notice immediately.
    if (offline && _showReconnected) {
      _hideTimer?.cancel();
      setState(() => _showReconnected = false);
    }

    _wasOffline = offline;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<bool>(isOfflineProvider, (_, offline) {
      _onConnectivityChanged(offline);
    });

    final offline = ref.watch(isOfflineProvider);
    _wasOffline ??= offline;

    final Widget child;
    if (offline) {
      child = const _Strip(
        key: ValueKey('offline'),
        icon: Icons.cloud_off_rounded,
        label: 'Offline',
        // Amber: the colour this app reserves for things the user needs told.
        // Not red — nothing has gone wrong, and their messages are all here.
        tint: AppTheme.attentionColor,
      );
    } else if (_showReconnected) {
      child = const _Strip(
        key: ValueKey('online'),
        icon: Icons.cloud_done_rounded,
        label: 'Back online',
        tint: AppTheme.successColor,
      );
    } else {
      child = const SizedBox(key: ValueKey('none'), width: double.infinity);
    }

    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        child: child,
      ),
    );
  }
}

class _Strip extends StatelessWidget {
  const _Strip({
    super.key,
    required this.icon,
    required this.label,
    required this.tint,
  });

  final IconData icon;
  final String label;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: tint.withValues(alpha: 0.16),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 15, color: tint),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppTheme.onSurface(context),
            ),
          ),
        ],
      ),
    );
  }
}
