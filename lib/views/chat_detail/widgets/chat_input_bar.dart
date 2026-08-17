import 'package:flutter/material.dart';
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
    this.senderName,
    this.senderPhotoUrl,
    this.replyingToMessage,
    this.onCancelReply,
  });

  final String chatId;
  final String senderId;
  final String receiverId;
  final bool isGroup;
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

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      final hasText = _controller.text.trim().isNotEmpty;
      if (hasText != _hasText) {
        setState(() => _hasText = hasText);
        ref.read(chatNotifierProvider.notifier).updateTypingStatus(
              chatId: widget.chatId,
              userId: widget.senderId,
              isTyping: hasText,
            );
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  // ── Send text ────────────────────────────────────────────────────────────

  Future<void> _sendText() async {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    _controller.clear();

    await ref.read(chatNotifierProvider.notifier).sendTextMessage(
          chatId: widget.chatId,
          senderId: widget.senderId,
          receiverId: widget.receiverId,
          text: text,
          replyToMessageText: widget.replyingToMessage,
          isGroup: widget.isGroup,
          senderName: widget.senderName,
          senderPhotoUrl: widget.senderPhotoUrl,
        );
        
    if (widget.onCancelReply != null) {
      widget.onCancelReply!();
    }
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
            senderName: widget.senderName,
            senderPhotoUrl: widget.senderPhotoUrl,
          );
    }
  }

  void _showAttachMenu() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.surfaceLight,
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
        if (uploadProgress != null)
          LinearProgressIndicator(
            value: uploadProgress,
            backgroundColor: AppTheme.surfaceLight,
            valueColor:
                const AlwaysStoppedAnimation<Color>(AppTheme.secondaryColor),
            minHeight: 3,
          ),

        // ── Reply banner ───────────────────────────────────────────────────
        if (widget.replyingToMessage != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.surfaceLight,
              border: Border(top: BorderSide(color: AppTheme.borderLight)),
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
                        style: const TextStyle(color: AppTheme.onSurfaceLight, fontSize: 13),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, size: 20, color: AppTheme.onSurfaceMutedLight),
                  onPressed: widget.onCancelReply,
                ),
              ],
            ),
          ),

        // ── Input row ─────────────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 24),
          decoration: BoxDecoration(
            color: AppTheme.backgroundLight,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              // Attach button
              _IconActionButton(
                id: 'attach_button',
                icon: Icons.add_rounded,
                onTap: _showAttachMenu,
                tooltip: 'Attach',
              ),

              const SizedBox(width: 4),

              // Text field
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceLight,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: AppTheme.borderLight),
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
                          style: const TextStyle(
                              color: AppTheme.onSurfaceLight, fontSize: 16),
                          decoration: const InputDecoration(
                            hintText: 'Type a message...',
                            hintStyle:
                                TextStyle(color: AppTheme.onSurfaceMutedLight),
                            border: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(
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
                        onTap: () {},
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
    super.key,
    required this.id,
    required this.icon,
    required this.onTap,
    required this.tooltip,
  });

  final String id;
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
          width: 48,
          height: 48,
          alignment: Alignment.center,
          child: Icon(icon, color: AppTheme.primaryColor, size: 28),
        ),
      ),
    );
  }
}

class _MicButton extends StatelessWidget {
  const _MicButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        decoration: const BoxDecoration(
          color: AppTheme.primaryColor,
          shape: BoxShape.circle,
        ),
        child: const Icon(Icons.mic_rounded, color: Colors.white, size: 24),
      ),
    );
  }
}

class _SendButton extends StatelessWidget {
  const _SendButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        decoration: const BoxDecoration(
          gradient: AppTheme.primaryGradient,
          shape: BoxShape.circle,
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
              color: color.withOpacity(0.15),
              shape: BoxShape.circle,
              border: Border.all(color: color.withOpacity(0.4)),
            ),
            child: Icon(icon, color: color, size: 30),
          ),
          const SizedBox(height: 10),
          Text(
            label,
            style: const TextStyle(
                color: AppTheme.onSurfaceLight,
                fontSize: 13,
                fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}
