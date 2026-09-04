import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/providers/connectivity_provider.dart';

/// A slim strip shown while the device has no connection.
///
/// Being offline is a state the user needs told, not an error to be apologised
/// for: their conversations are all still here, messages they send will go out
/// on their own, and the only thing that will not work is fetching something
/// never downloaded. Saying that plainly is the difference between an app that
/// looks broken without signal and one that looks like it is coping.
class OfflineBanner extends ConsumerWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final offline = ref.watch(isOfflineProvider);

    // Animated so the strip slides in rather than snapping the layout, and so
    // it disappears cleanly the moment signal returns.
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
      alignment: Alignment.topCenter,
      child: offline
          ? Container(
              width: double.infinity,
              // Amber, the colour this app reserves for things that need the
              // user. Not red: nothing has gone wrong.
              color: AppTheme.attentionColor.withValues(alpha: 0.16),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.cloud_off_rounded,
                      size: 15, color: AppTheme.attentionColor),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Offline — showing saved messages',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.onSurface(context),
                      ),
                    ),
                  ),
                ],
              ),
            )
          : const SizedBox(width: double.infinity),
    );
  }
}
