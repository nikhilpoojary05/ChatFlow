import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:go_router/go_router.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:real_time_chat/providers/auth_provider.dart';
import 'package:real_time_chat/providers/call_provider.dart';

class CallScreen extends ConsumerWidget {
  const CallScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final callState = ref.watch(callProvider);
    final notifier = ref.read(callProvider.notifier);

    // If call ended unexpectedly, pop
    ref.listen(callProvider, (previous, next) {
      if (previous?.currentCall != null && next.currentCall == null) {
        if (context.canPop()) {
          context.pop();
        }
      }
    });

    if (callState.error != null) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.phone_disabled_rounded,
                      color: AppTheme.errorColor, size: 48),
                  const SizedBox(height: 16),
                  Text(
                    callState.error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 16),
                  ),
                  const SizedBox(height: 24),
                  TextButton(
                    onPressed: () =>
                        context.canPop() ? context.pop() : context.go('/chats'),
                    child: const Text('Close'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (callState.currentCall == null) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final isVideo = callState.currentCall!.hasVideo;
    // Show whoever is on the other end. Reading `callerName` unconditionally
    // meant the person who placed the call saw their own name on screen.
    final myId = ref.watch(currentUserProvider).valueOrNull?.id ?? '';
    final name = callState.currentCall!.otherPartyName(myId);

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            // Remote video
            if (isVideo && callState.isConnected)
              Positioned.fill(
                child: RTCVideoView(
                  notifier.remoteRenderer,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                ),
              )
            else if (!isVideo || !callState.isConnected)
              Positioned.fill(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        if (!callState.isConnected)
                          Container(
                            width: 120,
                            height: 120,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: AppTheme.primaryColor.withValues(alpha: 0.5), width: 2),
                            ),
                          )
                              .animate(onPlay: (c) => c.repeat())
                              .scale(begin: const Offset(1, 1), end: const Offset(1.5, 1.5), duration: 1500.ms)
                              .fade(begin: 1, end: 0, duration: 1500.ms),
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
                      ],
                    ),
                    const SizedBox(height: 24),
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      callState.isConnected ? 'Connected' : 'Connecting...',
                      style: const TextStyle(fontSize: 16, color: Colors.white70),
                    ),
                  ],
                ),
              ),

            // Local video (PIP)
            if (isVideo && callState.isConnected)
              Positioned(
                top: 16,
                right: 16,
                child: Container(
                  width: 100,
                  height: 150,
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: RTCVideoView(
                      notifier.localRenderer,
                      mirror: true,
                      objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                    ),
                  ),
                ),
              ),

            // Controls
            Positioned(
              bottom: 32,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _ControlButton(
                    icon: Icons.mic_off_rounded,
                    onTap: () => notifier.toggleMute(),
                  ),
                  _ControlButton(
                    icon: Icons.call_end_rounded,
                    color: Colors.red,
                    onTap: () {
                      notifier.hangUp();
                    },
                  ),
                  if (isVideo)
                    _ControlButton(
                      icon: Icons.switch_camera_rounded,
                      onTap: () => notifier.switchCamera(),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    this.color = Colors.white24,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 28),
      ),
    );
  }
}
