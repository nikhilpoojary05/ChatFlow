import 'package:real_time_chat/services/media_saver.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:real_time_chat/core/config/cloudinary_config.dart';
import 'package:photo_view/photo_view.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';

/// A tappable image thumbnail in the message bubble.
///
/// Uses [CachedNetworkImage] with a shimmer placeholder. Tapping opens
/// the full-screen image viewer with hero animation and pinch-to-zoom.
class MediaPreviewWidget extends StatelessWidget {
  const MediaPreviewWidget({
    super.key,
    required this.mediaUrl,
    required this.messageId,
  });

  final String mediaUrl;
  final String messageId;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _openFullScreen(context),
      child: Hero(
        tag: 'media_$messageId',
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: CachedNetworkImage(
            imageUrl: CloudinaryConfig.thumbnail(mediaUrl),
            width: 220,
            height: 220,
            fit: BoxFit.cover,
            placeholder: (context, url) => Container(
              width: 220,
              height: 220,
              color: AppTheme.border(context),
              child: Center(
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppTheme.primaryColor,
                ),
              ),
            ),
            errorWidget: (context, url, error) => Container(
              width: 220,
              height: 220,
              color: AppTheme.border(context),
              child: Icon(
                Icons.broken_image_rounded,
                color: AppTheme.onSurfaceMuted(context),
                size: 48,
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openFullScreen(BuildContext context) {
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black87,
        pageBuilder: (context, animation, secondaryAnimation) {
          return FadeTransition(
            opacity: animation,
            child: _FullScreenImageView(
              mediaUrl: mediaUrl,
              messageId: messageId,
            ),
          );
        },
      ),
    );
  }
}

/// Full-screen image viewer with pinch-to-zoom and pan support.
class _FullScreenImageView extends StatelessWidget {
  const _FullScreenImageView({
    required this.mediaUrl,
    required this.messageId,
  });

  final String mediaUrl;
  final String messageId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
        actions: [
          // Until now a received photo could only be viewed inside the app.
          // This copies it into the phone's own gallery, where Photos and the
          // file manager can see it and where it outlives the app.
          IconButton(
            icon: const Icon(Icons.download_rounded),
            tooltip: 'Save to gallery',
            onPressed: () => MediaSaver.save(
              context,
              url: mediaUrl,
              isVideo: false,
            ),
          ),
        ],
      ),
      body: Hero(
        tag: 'media_$messageId',
        child: PhotoView(
          imageProvider:
              CachedNetworkImageProvider(CloudinaryConfig.fullSize(mediaUrl)),
          minScale: PhotoViewComputedScale.contained,
          maxScale: PhotoViewComputedScale.covered * 3,
          backgroundDecoration:
              const BoxDecoration(color: Colors.black),
          loadingBuilder: (context, event) => Center(
            child: CircularProgressIndicator(
              value: event?.expectedTotalBytes != null
                  ? event!.cumulativeBytesLoaded /
                      event.expectedTotalBytes!
                  : null,
              color: AppTheme.primaryColor,
            ),
          ),
        ),
      ),
    );
  }
}
