import 'package:real_time_chat/services/media_saver.dart';
import 'dart:async';
import 'package:real_time_chat/core/config/cloudinary_config.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:real_time_chat/services/media_cache_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';

/// A tappable video player thumbnail in the message bubble.
class VideoPreviewWidget extends StatefulWidget {
  const VideoPreviewWidget({
    super.key,
    required this.mediaUrl,
    required this.messageId,
  });

  final String mediaUrl;
  final String messageId;

  @override
  State<VideoPreviewWidget> createState() => _VideoPreviewWidgetState();
}

class _VideoPreviewWidgetState extends State<VideoPreviewWidget> {
  @override
  void initState() {
    super.initState();
    // Pull the video onto the device in the background so that tapping the
    // poster opens it immediately. Nothing on screen waits for this.
    unawaited(MediaCacheService.instance.fileFor(widget.mediaUrl));
  }

  @override
  Widget build(BuildContext context) {
    // A still frame, not a video player.
    //
    // Every bubble used to construct its own VideoPlayerController and
    // initialise it just to show one frame, which means fetching the video
    // itself. Ten videos in a conversation meant ten players alive at once and
    // ten downloads before anything appeared — the reason videos "kept
    // loading" every time the chat opened. Cloudinary can render frame zero as
    // an ordinary image, so the list shows a cached picture and the decoder is
    // only started when someone actually taps play.
    return GestureDetector(
      onTap: () => _openFullScreen(context),
      child: Hero(
        tag: 'video_${widget.messageId}',
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Container(
            width: 220,
            height: 220,
            color: Colors.black,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CachedNetworkImage(
                  imageUrl: CloudinaryConfig.videoPoster(widget.mediaUrl),
                  width: 220,
                  height: 220,
                  fit: BoxFit.cover,
                  placeholder: (context, url) => const Center(
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                  // A poster is a convenience. If Cloudinary cannot produce one
                  // the play button alone still communicates a video.
                  errorWidget: (context, url, error) => const SizedBox.shrink(),
                ),
                Container(
                  decoration: const BoxDecoration(
                    color: Colors.black45,
                    shape: BoxShape.circle,
                  ),
                  padding: const EdgeInsets.all(12),
                  child: const Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 32,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openFullScreen(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _FullScreenVideoView(
          mediaUrl: widget.mediaUrl,
          messageId: widget.messageId,
        ),
      ),
    );
  }
}

class _FullScreenVideoView extends StatefulWidget {
  const _FullScreenVideoView({
    required this.mediaUrl,
    required this.messageId,
  });

  final String mediaUrl;
  final String messageId;

  @override
  State<_FullScreenVideoView> createState() => _FullScreenVideoViewState();
}

class _FullScreenVideoViewState extends State<_FullScreenVideoView> {
  VideoPlayerController? _controller;
  bool _isPlaying = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  /// The thumbnail has almost always cached the file by the time anyone taps
  /// it, so opening full screen is instant rather than a second download of
  /// bytes already on the device.
  Future<void> _open() async {
    final cache = MediaCacheService.instance;

    var file = await cache.cachedOnly(widget.mediaUrl);
    file ??= await cache.fileFor(widget.mediaUrl);
    if (!mounted) return;

    _controller = file != null
        ? VideoPlayerController.file(file)
        : VideoPlayerController.networkUrl(Uri.parse(widget.mediaUrl));

    try {
      await _controller!.initialize();
    } catch (e) {
      // Offline with nothing cached lands here. Previously this returned
      // silently and left a spinner turning forever with no explanation.
      debugPrint('[Video] could not initialise ${widget.mediaUrl}: $e');
      if (mounted) setState(() => _failed = true);
      return;
    }
    if (!mounted) return;
    setState(() {});
    await _controller!.play();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _togglePlay() {
    final controller = _controller;
    if (controller == null) return;
    setState(() {
      if (controller.value.isPlaying) {
        controller.pause();
        _isPlaying = false;
      } else {
        controller.play();
        _isPlaying = true;
      }
    });
  }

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
          IconButton(
            icon: const Icon(Icons.download_rounded),
            tooltip: 'Save to gallery',
            onPressed: () => MediaSaver.save(
              context,
              url: widget.mediaUrl,
              isVideo: true,
            ),
          ),
        ],
      ),
      body: Hero(
        tag: 'video_${widget.messageId}',
        child: GestureDetector(
          onTap: _togglePlay,
          child: Center(
            child: _failed
                ? const _VideoUnavailable()
                : _controller?.value.isInitialized ?? false
                ? AspectRatio(
                    aspectRatio: _controller!.value.aspectRatio,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        VideoPlayer(_controller!),
                        if (!_isPlaying)
                          Container(
                            decoration: const BoxDecoration(
                              color: Colors.black45,
                              shape: BoxShape.circle,
                            ),
                            padding: const EdgeInsets.all(16),
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 48,
                            ),
                          ),
                      ],
                    ),
                  )
                : const CircularProgressIndicator(
                    color: AppTheme.primaryColor,
                  ),
          ),
        ),
      ),
    );
  }
}

/// Shown when a video cannot be opened — almost always offline with nothing
/// cached for it yet.
class _VideoUnavailable extends StatelessWidget {
  const _VideoUnavailable();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_off_rounded, color: Colors.white70, size: 44),
          SizedBox(height: 14),
          Text(
            "This video hasn't been downloaded yet",
            textAlign: TextAlign.center,
            style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w600),
          ),
          SizedBox(height: 6),
          Text(
            'Connect to the internet once and it will be saved for offline '
            'viewing.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white60, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
