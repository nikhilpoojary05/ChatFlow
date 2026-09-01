import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:real_time_chat/core/router/app_router.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/providers/call_provider.dart';

/// Wraps the entire app to listen for incoming calls and display a full-screen overlay.
class IncomingCallOverlay extends ConsumerWidget {
  const IncomingCallOverlay({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final callState = ref.watch(callProvider);

    return Stack(
      children: [
        child,
        if (callState.isIncoming && callState.currentCall != null && !callState.isConnected)
          Positioned.fill(
            child: Material(
              color: Colors.black.withValues(alpha: 0.9),
              child: SafeArea(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Spacer(flex: 2),
                    // Caller Avatar Placeholder
                    Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                        border: Border.all(color: AppTheme.primaryColor, width: 2),
                      ),
                      child: const Icon(Icons.person, size: 60, color: AppTheme.primaryColor),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      // The person calling us — not our own name, which is what
                      // the old single-name model produced here.
                      callState.currentCall!.callerName,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      callState.currentCall!.hasVideo ? 'Incoming Video Call' : 'Incoming Voice Call',
                      style: const TextStyle(
                        fontSize: 16,
                        color: Colors.white70,
                      ),
                    ),
                    const Spacer(flex: 3),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        // Decline button
                        _CallButton(
                          icon: Icons.call_end,
                          color: Colors.red,
                          label: 'Decline',
                          onTap: () {
                            ref.read(callProvider.notifier).rejectCall();
                          },
                        ),
                        // Accept button
                        _CallButton(
                          icon: callState.currentCall!.hasVideo ? Icons.videocam : Icons.call,
                          color: Colors.green,
                          label: 'Accept',
                          onTap: () async {
                            // Navigate through the router directly rather than
                            // through this context. The overlay is mounted in
                            // MaterialApp.router's `builder`, which sits above
                            // the Navigator, so GoRouter is not in scope here
                            // and `context.push` throws — which is why
                            // answering a call never opened the call screen,
                            // leaving the person who answered with no way to
                            // hang up.
                            final router = ref.read(routerProvider);
                            try {
                              await ref
                                  .read(callProvider.notifier)
                                  .answerCall();
                              router.push('/call');
                            } catch (_) {
                              // answerCall has already reported the failure in
                              // its own state; the call screen renders it.
                              router.push('/call');
                            }
                          },
                        ),
                      ],
                    ),
                    const Spacer(),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _CallButton extends StatelessWidget {
  const _CallButton({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.4),
                  blurRadius: 16,
                  spreadRadius: 4,
                ),
              ],
            ),
            child: Icon(icon, color: Colors.white, size: 32),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          label,
          style: const TextStyle(color: Colors.white, fontSize: 14),
        ),
      ],
    );
  }
}
