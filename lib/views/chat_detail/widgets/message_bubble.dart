import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/core/utils/app_date_utils.dart';
import 'package:real_time_chat/models/message_model.dart';
import 'package:real_time_chat/views/chat_detail/widgets/media_preview.dart';
import 'package:real_time_chat/views/chat_detail/widgets/video_preview.dart';
import 'package:real_time_chat/views/chat_detail/widgets/voice_message_bubble.dart';

/// A single message bubble that adapts its appearance based on whether
/// the message was sent by the current user or received from the other.
///
/// Supports text and image message types with read receipt icons.
class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.isOwn,
    this.showTimestamp = true,
    this.onReply,
    this.onForward,
    this.onReact,
    this.onDeleteForEveryone,
  });

  final MessageModel message;
  final bool isOwn;
  final bool showTimestamp;
  final VoidCallback? onReply;
  final VoidCallback? onForward;
  final Function(String emoji)? onReact;
  final VoidCallback? onDeleteForEveryone;

  @override
  Widget build(BuildContext context) {
    final bubble = _buildBubble(context);

    // Own messages hug the right edge. Received ones sit beside a small sender
    // avatar: in a group there was previously no way to tell who was speaking
    // without reading the name header on every message.
    if (isOwn) {
      return Align(alignment: Alignment.centerRight, child: bubble);
    }

    return Padding(
      padding: const EdgeInsets.only(left: 10, right: 72),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6, right: 8),
            child: _SenderAvatar(message: message),
          ),
          Flexible(child: bubble),
        ],
      ),
    );
  }

  Widget _buildBubble(BuildContext context) {
    return Align(
      alignment: isOwn ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: () => _showActionMenu(context),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.75,
            minWidth: 80,
          ),
          child: Container(
            margin: EdgeInsets.only(
              top: 3,
              bottom: 3,
              // Received bubbles get no left margin: the avatar row above
              // already provides the inset.
              left: isOwn ? 72 : 0,
              right: isOwn ? 12 : 0,
            ),
            decoration: BoxDecoration(
              gradient: isOwn ? AppTheme.primaryGradient : null,
              color: isOwn ? null : AppTheme.otherBubble(context),
              // Softer, larger corners with a single tightened tail pointing
              // back at the speaker.
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(20),
                topRight: const Radius.circular(20),
                bottomLeft: Radius.circular(isOwn ? 20 : 6),
                bottomRight: Radius.circular(isOwn ? 6 : 20),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isOwn ? 0.18 : 0.10),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!isOwn && message.senderName != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 12, right: 12, top: 8, bottom: 2),
                    child: Text(
                      message.senderName!,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.primaryColor,
                      ),
                    ),
                  ),
                ClipRRect(
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(16),
                    topRight: const Radius.circular(16),
                    bottomLeft: Radius.circular(isOwn ? 16 : 4),
                    bottomRight: Radius.circular(isOwn ? 4 : 16),
                  ),
                  child: message.deletedForEveryone
                      ? _DeletedContent(isOwn: isOwn)
                      : message.isImage
                          ? _ImageContent(message: message, isOwn: isOwn)
                          : message.isVideo
                              ? _VideoContent(message: message, isOwn: isOwn)
                              : message.isAudio
                                  ? VoiceMessageContent(
                                      message: message, isOwn: isOwn)
                                  : _TextContent(
                                  message: message,
                                  isOwn: isOwn,
                                  showTimestamp: showTimestamp,
                                  hasNameHeader: !isOwn && message.senderName != null,
                                ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showActionMenu(BuildContext context) {
    if (message.deletedForEveryone) return;

    final reactionsList = ['❤️', '😂', '👍', '😮', '😢', '🔥'];

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: Theme.of(context).dividerColor, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 16),
            // Reaction picker
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: reactionsList.map((emoji) {
                  return GestureDetector(
                    onTap: () {
                      Navigator.pop(context);
                      if (onReact != null) onReact!(emoji);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.surfaceContainerHighest,
                        shape: BoxShape.circle,
                      ),
                      child: Text(emoji, style: const TextStyle(fontSize: 24)),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),
            const Divider(),
            if (message.text != null && !message.isImage && !message.isVideo)
              ListTile(
                leading: const Icon(Icons.copy_rounded, color: AppTheme.primaryColor),
                title: const Text('Copy Text'),
                onTap: () {
                  Navigator.pop(context);
                  Clipboard.setData(ClipboardData(text: message.text!));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Message copied'), behavior: SnackBarBehavior.floating),
                  );
                },
              ),
            ListTile(
              leading: const Icon(Icons.reply_rounded, color: AppTheme.primaryColor),
              title: const Text('Reply'),
              onTap: () {
                Navigator.pop(context);
                if (onReply != null) onReply!();
              },
            ),
            ListTile(
              leading: const Icon(Icons.forward_rounded, color: AppTheme.primaryColor),
              title: const Text('Forward'),
              onTap: () {
                Navigator.pop(context);
                if (onForward != null) onForward!();
              },
            ),
            if (isOwn && onDeleteForEveryone != null)
              ListTile(
                leading: const Icon(Icons.delete_forever_rounded, color: AppTheme.errorColor),
                title: const Text('Delete for everyone', style: TextStyle(color: AppTheme.errorColor)),
                onTap: () {
                  Navigator.pop(context);
                  onDeleteForEveryone!();
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

// ── Deleted content ───────────────────────────────────────────────────────

/// Small circular initial beside a received message.
///
/// Falls back to the sender's initial when there is no photo, which is the
/// common case — most accounts here never set one.
class _SenderAvatar extends StatelessWidget {
  const _SenderAvatar({required this.message});

  final MessageModel message;

  @override
  Widget build(BuildContext context) {
    final name = (message.senderName ?? '').trim();
    final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();
    final photo = message.senderPhotoUrl ?? '';

    return Container(
      width: 28,
      height: 28,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppTheme.variant(context),
        shape: BoxShape.circle,
      ),
      child: photo.isEmpty
          ? Center(
              child: Text(
                initial,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.onSurfaceMuted(context),
                ),
              ),
            )
          : CachedNetworkImage(imageUrl: photo, fit: BoxFit.cover),
    );
  }
}

class _DeletedContent extends StatelessWidget {
  const _DeletedContent({required this.isOwn});
  final bool isOwn;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.block_rounded, size: 16, color: isOwn ? Colors.white54 : AppTheme.onSurfaceMuted(context)),
          const SizedBox(width: 8),
          Text(
            'This message was deleted',
            style: TextStyle(
              fontSize: 14,
              fontStyle: FontStyle.italic,
              color: isOwn ? Colors.white54 : AppTheme.onSurfaceMuted(context),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Text content ──────────────────────────────────────────────────────────

class _TextContent extends StatelessWidget {
  const _TextContent({
    required this.message,
    required this.isOwn,
    required this.showTimestamp,
    this.hasNameHeader = false,
  });

  final MessageModel message;
  final bool isOwn;
  final bool showTimestamp;
  final bool hasNameHeader;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(left: 12, right: 12, top: hasNameHeader ? 2 : 10, bottom: 8),
      child: Column(
        crossAxisAlignment: isOwn ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          if (message.isForwarded)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.forward_rounded, size: 12, color: isOwn ? Colors.white70 : AppTheme.onSurfaceMuted(context)),
                  const SizedBox(width: 4),
                  Text('Forwarded', style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: isOwn ? Colors.white70 : AppTheme.onSurfaceMuted(context))),
                ],
              ),
            ),
          if (message.replyToMessageText != null)
            Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: isOwn ? Colors.white.withValues(alpha: 0.2) : AppTheme.border(context),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                message.replyToMessageText!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: isOwn ? Colors.white : AppTheme.onSurfaceMuted(context),
                ),
              ),
            ),
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.end,
            children: [
              Text(
                message.text ?? '',
                style: TextStyle(
                  // Was onSurfaceLight — near-black text on a near-black
                  // bubble in dark mode, which made received messages almost
                  // invisible.
                  color: isOwn
                      ? Colors.white
                      : AppTheme.otherBubbleText(context),
                  fontSize: 16,
                  height: 1.3,
                ),
              ),
              const SizedBox(width: 8),
              if (showTimestamp)
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 2),
                  child: _MessageMeta(message: message, isOwn: isOwn),
                ),
            ],
          ),
          if (message.reactions != null && message.reactions!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                children: message.reactions!.entries.map((e) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: isOwn ? Colors.white.withValues(alpha: 0.2) : AppTheme.primaryColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: isOwn ? Colors.white24 : AppTheme.primaryColor.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(e.key, style: const TextStyle(fontSize: 12)),
                        if (e.value.length > 1) ...[
                          const SizedBox(width: 4),
                          Text('${e.value.length}', style: TextStyle(fontSize: 10, color: isOwn ? Colors.white : AppTheme.primaryColor, fontWeight: FontWeight.bold)),
                        ]
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Image content ─────────────────────────────────────────────────────────

class _ImageContent extends StatelessWidget {
  const _ImageContent({
    required this.message,
    required this.isOwn,
  });

  final MessageModel message;
  final bool isOwn;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        MediaPreviewWidget(
          mediaUrl: message.mediaUrl!,
          messageId: message.id,
        ),
        Positioned(
          bottom: 6,
          right: 6,
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.black45,
              borderRadius: BorderRadius.circular(12),
            ),
            child: _MessageMeta(
              message: message,
              isOwn: isOwn,
              lightText: true,
            ),
          ),
        ),
      ],
    );
  }
}

// ── Video content ─────────────────────────────────────────────────────────

class _VideoContent extends StatelessWidget {
  const _VideoContent({
    required this.message,
    required this.isOwn,
  });

  final MessageModel message;
  final bool isOwn;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        VideoPreviewWidget(
          mediaUrl: message.mediaUrl!,
          messageId: message.id,
        ),
        Positioned(
          bottom: 6,
          right: 6,
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.black45,
              borderRadius: BorderRadius.circular(12),
            ),
            child: _MessageMeta(
              message: message,
              isOwn: isOwn,
              lightText: true,
            ),
          ),
        ),
      ],
    );
  }
}

// ── Message meta (time + status) ──────────────────────────────────────────

class _MessageMeta extends StatelessWidget {
  const _MessageMeta({
    required this.message,
    required this.isOwn,
    this.lightText = false,
  });

  final MessageModel message;
  final bool isOwn;
  final bool lightText;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          AppDateUtils.formatMessageTime(message.timestamp),
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            color: lightText
                ? Colors.white
                : (isOwn
                    ? Colors.white.withValues(alpha: 0.9)
                    : AppTheme.onSurfaceMuted(context)),
          ),
        ),
        if (isOwn) ...[
          const SizedBox(width: 4),
          if (message.isPending)
            Icon(
              Icons.schedule_rounded,
              size: 14,
              color: lightText
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.9),
            )
          else
            _StatusIcon(status: message.status, lightText: lightText),
        ],
      ],
    );
  }
}

// ── Read receipt icon ─────────────────────────────────────────────────────

class _StatusIcon extends StatelessWidget {
  const _StatusIcon({required this.status, this.lightText = false});

  final MessageStatus status;
  final bool lightText;

  @override
  Widget build(BuildContext context) {
    // A read receipt used to be Colors.blue, drawn on a blue gradient bubble.
    // It was the same colour as the thing behind it, so "seen" and "delivered"
    // were indistinguishable — the tick was there, it just could not be seen.
    //
    // A literally blue tick cannot work on a blue bubble. Contrast carries the
    // distinction instead: read is full-strength and a touch larger, while
    // sent and delivered are held back. Against this gradient that reads at a
    // glance, which is the entire job of a receipt.
    final isRead = status == MessageStatus.read;

    final Color color;
    if (lightText) {
      color = isRead ? Colors.white : Colors.white.withValues(alpha: 0.62);
    } else {
      color = isRead
          ? AppTheme.primaryColor
          : AppTheme.onSurfaceMuted(context);
    }

    final size = isRead ? 16.0 : 14.0;

    switch (status) {
      case MessageStatus.sent:
        return Icon(Icons.check_rounded, size: size, color: color);
      case MessageStatus.delivered:
        return Icon(Icons.done_all_rounded, size: size, color: color);
      case MessageStatus.read:
        return Icon(Icons.done_all_rounded, size: size, color: color);
    }
  }
}

/// A date separator shown between messages from different days.
class DateSeparator extends StatelessWidget {
  const DateSeparator({super.key, required this.date});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: AppTheme.surface(context),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.border(context)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 2,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Text(
            AppDateUtils.formatSectionDate(date),
            style: TextStyle(
              color: AppTheme.onSurfaceMuted(context),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}
