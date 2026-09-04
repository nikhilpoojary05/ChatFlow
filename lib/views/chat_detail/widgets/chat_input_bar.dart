import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:real_time_chat/services/voice_recorder_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/providers/chat_provider.dart';
import 'package:real_time_chat/providers/media_provider.dart';

/// The message composition bar at the bottom of the chat screen.
///
/// Features:
/// - Text input with dynamic height expansion
/// - Attach button (opens gallery/camera chooser)
/// - Upload progress bar overlay
/// - Send button (disabled when empty, active when text is present)
class ChatInputBar extends ConsumerStatefulWidget {
  const ChatInputBar({
    super.key,
    required this.chatId,
    required this.senderId,
    required this.receiverId,
    this.isGroup = false,
    this.participants,
    this.senderName,
    this.senderPhotoUrl,
    this.replyingToMessage,
    this.onCancelReply,
  });

  final String chatId;
  final String senderId;
  final String receiverId;
  final bool isGroup;

  /// Group members, so unread badges can be incremented for each of them.
  final List<String>? participants;
  final String? senderName;
  final String? senderPhotoUrl;
  final String? replyingToMessage;
  final VoidCallback? onCancelReply;

  @override
  ConsumerState<ChatInputBar> createState() => _ChatInputBarState();
}

class _ChatInputBarState extends ConsumerState<ChatInputBar> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  bool _hasText = false;
  Timer? _typingTimeout;

  final _recorder = VoiceRecorderService();
  Timer? _recordTicker;
  Duration _recordElapsed = Duration.zero;
  bool _isRecording = false;
  bool _isUploadingVoice = false;

  /// How often the typing signal is refreshed while someone is actively
  /// typing. Comfortably inside CachedChatModel.typingTimeout, so the reader
  /// keeps seeing it; stop typing and it lapses on its own a few seconds later.
  static const _typingRefresh = Duration(seconds: 3);

  /// How long a composed-but-unsent draft keeps refreshing the signal before
  /// giving up, so an abandoned draft does not broadcast indefinitely.
  static const _typingLinger = Duration(seconds: 20);

  Timer? _typingHeartbeat;
  DateTime? _typingStartedAt;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
    // Repaints the field's focus ring.
    _focusNode.addListener(_onFocusChanged);
  }

  @override
  void dispose() {
    _recordTicker?.cancel();
    _recorder.dispose();
    _typingTimeout?.cancel();
    _typingHeartbeat?.cancel();
    // Best-effort clear on the way out. If it fails — or the process is killed
    // outright — the reader now expires the signal on its own.
    if (_hasText) _setTyping(false);
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    _focusNode.removeListener(_onFocusChanged);
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) setState(() {});
  }

  void _onTextChanged() {
    final hasText = _controller.text.trim().isNotEmpty;

    if (hasText != _hasText) {
      setState(() => _hasText = hasText);
      if (!hasText) {
        _stopTyping();
        return;
      }
    }

    if (!hasText) return;

    // Every keystroke pushes the lapse point back, and the heartbeat keeps the
    // signal alive in the meantime. A single write per keystroke would hammer
    // Firestore; refreshing on a timer costs one write every few seconds.
    _typingStartedAt = DateTime.now();
    if (_typingHeartbeat == null) {
      _setTyping(true);
      _typingHeartbeat = Timer.periodic(_typingRefresh, (_) {
        final since = _typingStartedAt;
        if (!mounted || since == null) return;
        if (DateTime.now().difference(since) > _typingLinger) {
          _stopTyping();
        } else {
          _setTyping(true);
        }
      });
    }
  }

  void _stopTyping() {
    _typingHeartbeat?.cancel();
    _typingHeartbeat = null;
    _typingStartedAt = null;
    _setTyping(false);
  }

  void _setTyping(bool isTyping) {
    // Fire-and-forget: a failed presence write must never surface to the user
    // or block typing.
    ref
        .read(chatNotifierProvider.notifier)
        .updateTypingStatus(
          chatId: widget.chatId,
          userId: widget.senderId,
          isTyping: isTyping,
        )
        .catchError((_) {});
  }

  // ── Send text ────────────────────────────────────────────────────────────

  Future<void> _sendText() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    final replyTo = widget.replyingToMessage;

    // Clear and hand off immediately. Firestore applies the write to its local
    // cache straight away, so the message appears in the thread on this frame,
    // marked pending until the server acknowledges it.
    //
    // The send is deliberately not awaited before re-enabling the composer.
    // While offline, commit() does not complete until a connection returns —
    // which used to leave the send button spinning indefinitely and made the
    // app feel broken exactly when it was working as designed.
    _controller.clear();
    _typingTimeout?.cancel();
    _stopTyping();
    widget.onCancelReply?.call();

    try {
      await ref.read(chatNotifierProvider.notifier).sendTextMessage(
            chatId: widget.chatId,
            senderId: widget.senderId,
            receiverId: widget.receiverId,
            text: text,
            replyToMessageText: replyTo,
            isGroup: widget.isGroup,
            participants: widget.participants,
            senderName: widget.senderName,
            senderPhotoUrl: widget.senderPhotoUrl,
          );
    } catch (e) {
      // A genuine rejection — a rules denial, say. Firestore rolls the local
      // write back, so the message disappears from the thread; hand the text
      // back rather than losing what the user wrote.
      if (!mounted) return;
      if (_controller.text.trim().isEmpty) {
        _controller.text = text;
        _controller.selection =
            TextSelection.collapsed(offset: _controller.text.length);
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_sendErrorMessage(e)),
          backgroundColor: AppTheme.errorColor,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 6),
        ),
      );
    }
  }

  /// Explains *why* a send failed. A single generic string told the user
  /// nothing and made remote reports impossible to act on.
  static String _sendErrorMessage(Object error) {
    final text = error.toString().toLowerCase();
    if (text.contains('permission-denied') ||
        text.contains('permission denied')) {
      return "You can't send to this chat. If it's new, reopen it and try again.";
    }
    if (text.contains('unavailable') ||
        text.contains('network') ||
        text.contains('timeout')) {
      return 'No connection. Your message will need resending.';
    }
    if (text.contains('unauthenticated')) {
      return 'Your session expired. Sign in again to send.';
    }
    return "Message couldn't be sent. Tap send to retry.";
  }

  // ── Voice notes ──────────────────────────────────────────────────────────

  Future<void> _startRecording() async {
    final started = await _recorder.start();
    if (!mounted) return;

    if (!started) {
      _showSnack(
        'Microphone access is needed to record a voice message.',
        isError: true,
      );
      return;
    }

    setState(() {
      _isRecording = true;
      _recordElapsed = Duration.zero;
    });

    _recordTicker =
        Timer.periodic(const Duration(milliseconds: 200), (_) async {
      if (!mounted) return;
      setState(() => _recordElapsed = _recorder.elapsed);

      // Stop at the cap rather than recording something too big to upload.
      if (_recordElapsed >= VoiceRecorderService.maxDuration) {
        await _finishRecording();
      }
    });
  }

  Future<void> _cancelRecording() async {
    _recordTicker?.cancel();
    await _recorder.cancel();
    if (mounted) {
      setState(() {
        _isRecording = false;
        _recordElapsed = Duration.zero;
      });
    }
  }

  Future<void> _finishRecording() async {
    _recordTicker?.cancel();
    final recording = await _recorder.stop();
    if (!mounted) return;

    setState(() {
      _isRecording = false;
      _recordElapsed = Duration.zero;
    });

    if (recording == null) {
      _showSnack('Hold on a little longer to record a message.');
      return;
    }

    setState(() => _isUploadingVoice = true);
    try {
      final url = await ref
          .read(mediaUploadNotifierProvider.notifier)
          .uploadVoiceNote(chatId: widget.chatId, filePath: recording.path);

      if (url == null) throw Exception('Upload returned no URL');
      if (!mounted) return;

      await ref.read(chatNotifierProvider.notifier).sendVoiceMessage(
            chatId: widget.chatId,
            senderId: widget.senderId,
            receiverId: widget.receiverId,
            mediaUrl: url,
            durationMs: recording.duration.inMilliseconds,
            isGroup: widget.isGroup,
            participants: widget.participants,
            senderName: widget.senderName,
            senderPhotoUrl: widget.senderPhotoUrl,
          );
    } catch (e) {
      if (mounted) _showSnack(_sendErrorMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _isUploadingVoice = false);
    }
  }

  void _showSnack(String message, {bool isError = false}) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? AppTheme.errorColor : null,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  static String _formatDuration(Duration d) {
    final minutes = d.inMinutes.toString().padLeft(2, '0');
    final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  // ── Attach media ─────────────────────────────────────────────────────────

  Future<void> _attachMedia(ImageSource source, {bool isVideo = false}) async {
    final url = await ref
        .read(mediaUploadNotifierProvider.notifier)
        .pickAndUpload(chatId: widget.chatId, source: source, isVideo: isVideo);

    if (url == null) return;

    if (isVideo) {
      await ref.read(chatNotifierProvider.notifier).sendVideoMessage(
            chatId: widget.chatId,
            senderId: widget.senderId,
            receiverId: widget.receiverId,
            mediaUrl: url,
            isGroup: widget.isGroup,
            participants: widget.participants,
            senderName: widget.senderName,
            senderPhotoUrl: widget.senderPhotoUrl,
          );
    } else {
      await ref.read(chatNotifierProvider.notifier).sendImageMessage(
            chatId: widget.chatId,
            senderId: widget.senderId,
            receiverId: widget.receiverId,
            mediaUrl: url,
            isGroup: widget.isGroup,
            participants: widget.participants,
            senderName: widget.senderName,
            senderPhotoUrl: widget.senderPhotoUrl,
          );
    }
  }

  void _showAttachMenu() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _AttachOption(
                  icon: Icons.photo_library_rounded,
                  label: 'Photo Gallery',
                  color: AppTheme.primaryColor,
                  onTap: () {
                    Navigator.pop(context);
                    _attachMedia(ImageSource.gallery);
                  },
                ),
                _AttachOption(
                  icon: Icons.video_library_rounded,
                  label: 'Video Gallery',
                  color: AppTheme.primaryColor,
                  onTap: () {
                    Navigator.pop(context);
                    _attachMedia(ImageSource.gallery, isVideo: true);
                  },
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _AttachOption(
                  icon: Icons.camera_alt_rounded,
                  label: 'Camera (Photo)',
                  color: AppTheme.secondaryColor,
                  onTap: () {
                    Navigator.pop(context);
                    _attachMedia(ImageSource.camera);
                  },
                ),
                _AttachOption(
                  icon: Icons.videocam_rounded,
                  label: 'Camera (Video)',
                  color: AppTheme.secondaryColor,
                  onTap: () {
                    Navigator.pop(context);
                    _attachMedia(ImageSource.camera, isVideo: true);
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final uploadProgress = ref.watch(uploadProgressProvider);
    final isUploading = ref.watch(isUploadingProvider);

    // The input bar previously hard-coded the light palette, so in dark mode it
    // rendered as a white slab with light-grey hint text at the bottom of a
    // black screen. Everything below reads from the active theme instead.
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final fieldColor =
        isDark ? AppTheme.surfaceDark : AppTheme.surfaceLight;
    final borderColor = isDark ? AppTheme.borderDark : AppTheme.borderLight;
    final textColor = isDark ? AppTheme.onSurfaceDark : AppTheme.onSurfaceLight;
    final mutedColor =
        isDark ? AppTheme.onSurfaceMutedDark : AppTheme.onSurfaceMutedLight;

    // Listen for upload errors
    ref.listen<AsyncValue<String?>>(
      mediaUploadNotifierProvider,
      (_, state) {
        if (state.hasError && !state.isLoading) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Upload failed: ${state.error}'),
              backgroundColor: AppTheme.errorColor,
            ),
          );
        }
      },
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ── Upload progress bar ────────────────────────────────────────────
        if (isUploading || uploadProgress != null)
          LinearProgressIndicator(
            // Null value renders the indeterminate sweep, which is honest:
            // we know an upload is running but not how far along it is.
            value: uploadProgress,
            backgroundColor: theme.colorScheme.surface,
            valueColor:
                const AlwaysStoppedAnimation<Color>(AppTheme.secondaryColor),
            minHeight: 3,
          ),

        // ── Reply banner ───────────────────────────────────────────────────
        if (widget.replyingToMessage != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: fieldColor,
              border: Border(top: BorderSide(color: borderColor)),
            ),
            child: Row(
              children: [
                const Icon(Icons.reply_rounded, color: AppTheme.primaryColor, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Replying to',
                        style: TextStyle(
                            color: AppTheme.primaryColor,
                            fontWeight: FontWeight.bold,
                            fontSize: 12),
                      ),
                      Text(
                        widget.replyingToMessage!,
                        style: TextStyle(color: textColor, fontSize: 13),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close_rounded, size: 20, color: mutedColor),
                  onPressed: widget.onCancelReply,
                ),
              ],
            ),
          ),

        // ── Recording bar ─────────────────────────────────────────────────
        if (_isRecording)
          Container(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
            decoration: BoxDecoration(color: theme.scaffoldBackgroundColor),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded,
                      color: AppTheme.errorColor),
                  onPressed: _cancelRecording,
                  tooltip: 'Discard',
                ),
                Container(
                  width: 10,
                  height: 10,
                  decoration: const BoxDecoration(
                    color: AppTheme.errorColor,
                    shape: BoxShape.circle,
                  ),
                )
                    .animate(onPlay: (c) => c.repeat(reverse: true))
                    .fadeIn(duration: 600.ms),
                const SizedBox(width: 12),
                Text(
                  _formatDuration(_recordElapsed),
                  style: TextStyle(
                    color: textColor,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Recording...',
                    style: TextStyle(color: mutedColor, fontSize: 14),
                  ),
                ),
                _SendButton(onTap: _finishRecording),
              ],
            ),
          )
        else
        // ── Input row ─────────────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            border: Border(top: BorderSide(color: borderColor)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Attach button
              _IconActionButton(
                icon: Icons.add_rounded,
                onTap: _showAttachMenu,
                tooltip: 'Attach',
              ),

              const SizedBox(width: 4),

              // Text field
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  decoration: BoxDecoration(
                    color: fieldColor,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: _focusNode.hasFocus
                          ? AppTheme.primaryColor
                          : borderColor,
                      width: _focusNode.hasFocus ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          focusNode: _focusNode,
                          maxLines: 5,
                          minLines: 1,
                          textInputAction: TextInputAction.newline,
                          style: TextStyle(color: textColor, fontSize: 16),
                          decoration: InputDecoration(
                            hintText: 'Type a message...',
                            hintStyle: TextStyle(color: mutedColor),
                            border: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                            fillColor: Colors.transparent,
                            filled: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 8),

              // Send / mic button
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (child, anim) =>
                    ScaleTransition(scale: anim, child: child),
                child: _hasText
                    ? _SendButton(
                        key: const ValueKey('send'),
                        onTap: _sendText,
                      )
                    : _MicButton(
                        key: const ValueKey('mic'),
                        onTap: _isUploadingVoice ? () {} : _startRecording,
                        isBusy: _isUploadingVoice,
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Sub-widgets ───────────────────────────────────────────────────────────

class _IconActionButton extends StatelessWidget {
  const _IconActionButton({
    required this.icon,
    required this.onTap,
    required this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppTheme.primaryColor.withValues(alpha: 0.10),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: AppTheme.primaryColor, size: 24),
        ),
      ),
    );
  }
}

class _MicButton extends StatelessWidget {
  const _MicButton({
    super.key,
    required this.onTap,
    this.isBusy = false,
  });

  final VoidCallback onTap;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isBusy ? null : onTap,
      child: Container(
        width: 48,
        height: 48,
        decoration: const BoxDecoration(
          color: AppTheme.primaryColor,
          shape: BoxShape.circle,
        ),
        child: isBusy
            ? const Padding(
                padding: EdgeInsets.all(14),
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                ),
              )
            : const Icon(Icons.mic_rounded, color: Colors.white, size: 24),
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // No busy state: sending is now instantaneous from the composer's point of
    // view, and the message's own pending clock reports delivery progress.
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          gradient: AppTheme.primaryGradient,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: AppTheme.primaryColor.withValues(alpha: 0.4),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: const Icon(Icons.send_rounded, color: Colors.white, size: 22),
      ),
    );
  }
}

class _AttachOption extends StatelessWidget {
  const _AttachOption({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              shape: BoxShape.circle,
              border: Border.all(color: color.withValues(alpha: 0.4)),
            ),
            child: Icon(icon, color: color, size: 30),
          ),
          const SizedBox(height: 10),
          Text(
            label,
            style: TextStyle(
                color: Theme.of(context).colorScheme.onSurface,
                fontSize: 13,
                fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}
