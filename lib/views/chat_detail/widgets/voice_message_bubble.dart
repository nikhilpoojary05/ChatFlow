import 'package:real_time_chat/services/media_cache_service.dart';
import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/models/message_model.dart';

/// Playback control for a voice note inside a message bubble.
///
/// Each bubble owns its own [AudioPlayer]. That is deliberate: a single shared
/// player would need every bubble to track whether the clip currently loaded is
/// theirs, and getting that wrong means tapping one message scrubs another.
class VoiceMessageContent extends StatefulWidget {
  const VoiceMessageContent({
    super.key,
    required this.message,
    required this.isOwn,
  });

  final MessageModel message;
  final bool isOwn;

  @override
  State<VoiceMessageContent> createState() => _VoiceMessageContentState();
}

class _VoiceMessageContentState extends State<VoiceMessageContent> {
  final AudioPlayer _player = AudioPlayer();
  final List<StreamSubscription<dynamic>> _subs = [];

  PlayerState _playerState = PlayerState.stopped;
  Duration _position = Duration.zero;
  Duration? _total;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();

    // The recorded length travels with the message, so the bubble can show a
    // duration before anything has been downloaded.
    final recorded = widget.message.voiceDuration;
    if (recorded != null) _total = Duration(milliseconds: recorded);

    _subs.addAll([
      _player.onPlayerStateChanged.listen((state) {
        if (mounted) setState(() => _playerState = state);
      }),
      _player.onPositionChanged.listen((position) {
        if (mounted) setState(() => _position = position);
      }),
      _player.onDurationChanged.listen((duration) {
        if (mounted && duration > Duration.zero) {
          setState(() => _total = duration);
        }
      }),
      _player.onPlayerComplete.listen((_) {
        if (mounted) setState(() => _position = Duration.zero);
      }),
    ]);
  }

  @override
  void dispose() {
    for (final sub in _subs) {
      sub.cancel();
    }
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    final url = widget.message.mediaUrl;
    if (url == null) return;

    if (_playerState == PlayerState.playing) {
      await _player.pause();
      return;
    }

    setState(() => _isLoading = true);
    try {
      if (_playerState == PlayerState.paused) {
        await _player.resume();
      } else {
        // A voice note is small but was re-downloaded on every single play,
        // which is why there was a pause before it started even on one you had
        // just listened to. Cached, it starts immediately and works offline.
        final file = await MediaCacheService.instance.fileFor(url);
        await _player.play(
          file != null ? DeviceFileSource(file.path) : UrlSource(url),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text("Couldn't play this voice message."),
            backgroundColor: AppTheme.errorColor,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  static String _format(Duration d) {
    final minutes = d.inMinutes.toString().padLeft(2, '0');
    final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final foreground = widget.isOwn
        ? Colors.white
        : AppTheme.otherBubbleText(context);
    final track = foreground.withValues(alpha: 0.25);

    final total = _total ?? Duration.zero;
    final progress = total.inMilliseconds == 0
        ? 0.0
        : (_position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);

    // Once playing, count down against the elapsed position; before that, show
    // how long the clip is.
    final label = _position > Duration.zero ? _position : total;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: _isLoading ? null : _toggle,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: foreground.withValues(alpha: 0.18),
                shape: BoxShape.circle,
              ),
              child: _isLoading
                  ? Padding(
                      padding: const EdgeInsets.all(11),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(foreground),
                      ),
                    )
                  : Icon(
                      _playerState == PlayerState.playing
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: foreground,
                      size: 24,
                    ),
            ),
          ),
          const SizedBox(width: 12),
          SizedBox(
            width: 140,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 4,
                    backgroundColor: track,
                    valueColor: AlwaysStoppedAnimation<Color>(foreground),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(Icons.mic_rounded,
                        size: 12, color: foreground.withValues(alpha: 0.7)),
                    const SizedBox(width: 4),
                    Text(
                      _format(label),
                      style: TextStyle(
                        color: foreground.withValues(alpha: 0.7),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
