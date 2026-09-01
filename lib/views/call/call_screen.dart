import 'dart:async';
import 'dart:ui' show FontFeature;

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
                    _CallStatus(state: callState),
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
                  // Each toggle now reflects its state. Previously they all
                  // looked identical whether on or off, so there was no way to
                  // tell whether you were muted.
                  _ControlButton(
                    icon: callState.isMuted
                        ? Icons.mic_off_rounded
                        : Icons.mic_rounded,
                    isActive: callState.isMuted,
                    label: callState.isMuted ? 'Unmute' : 'Mute',
                    onTap: notifier.toggleMute,
                  ),
                  _ControlButton(
                    icon: callState.isSpeakerOn
                        ? Icons.volume_up_rounded
                        : Icons.phone_in_talk_rounded,
                    isActive: callState.isSpeakerOn,
                    label: callState.isSpeakerOn ? 'Speaker' : 'Earpiece',
                    onTap: notifier.toggleSpeaker,
                  ),
                  if (isVideo) ...[
                    _ControlButton(
                      icon: callState.isCameraOff
                          ? Icons.videocam_off_rounded
                          : Icons.videocam_rounded,
                      isActive: callState.isCameraOff,
                      label: callState.isCameraOff ? 'Camera on' : 'Camera off',
                      onTap: notifier.toggleCamera,
                    ),
                    _ControlButton(
                      icon: Icons.cameraswitch_rounded,
                      label: 'Flip',
                      onTap: notifier.switchCamera,
                    ),
                  ],
                  _ControlButton(
                    icon: Icons.call_end_rounded,
                    color: Colors.red,
                    label: 'End',
                    onTap: notifier.hangUp,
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

/// Ringing, connecting, or the running call duration.
///
/// Its own widget with its own ticker: the duration advances with the clock
/// rather than with provider updates, and nothing else on this screen needs to
/// rebuild once a second to show it.
class _CallStatus extends StatefulWidget {
  const _CallStatus({required this.state});

  final CallState state;

  @override
  State<_CallStatus> createState() => _CallStatusState();
}

class _CallStatusState extends State<_CallStatus> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text(
      _statusLine(widget.state),
      style: const TextStyle(
        fontSize: 16,
        color: Colors.white70,
        fontFeatures: [FontFeature.tabularFigures()],
      ),
    );
  }
}

String _statusLine(CallState state) {
  if (state.isReconnecting) return 'Reconnecting...';
  if (!state.isConnected) {
    return state.isIncoming ? 'Connecting...' : 'Ringing...';
  }

  final since = state.connectedAt;
  if (since == null) return 'Connected';

  final elapsed = DateTime.now().difference(since);
  final minutes = elapsed.inMinutes.toString().padLeft(2, '0');
  final seconds = (elapsed.inSeconds % 60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}

class _ControlButton extends StatelessWidget {
  const _ControlButton({
    required this.icon,
    this.color = Colors.white24,
    required this.onTap,
    this.isActive = false,
    this.label,
  });

  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  /// Filled rather than translucent, so an engaged toggle is obvious.
  final bool isActive;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: isActive ? Colors.white : color,
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              color: isActive ? Colors.black87 : Colors.white,
              size: 26,
            ),
          ),
          if (label != null) ...[
            const SizedBox(height: 6),
            Text(
              label!,
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ],
        ],
      ),
    );
  }
}
