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
  VideoPlayerController? _controller;
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  /// Plays from the on-disk copy when there is one, and downloads it when
  /// there is not.
  ///
  /// This used to go straight to `VideoPlayerController.networkUrl`, so the
  /// same video was re-fetched from Cloudinary every time its bubble scrolled
  /// into view and on every app launch — a spinner each time, repeated mobile
  /// data, and nothing playable offline. A cached file opens immediately.
  Future<void> _open() async {
    final cache = MediaCacheService.instance;

    var file = await cache.cachedOnly(widget.mediaUrl);
    file ??= await cache.fileFor(widget.mediaUrl);
    if (!mounted) return;

    // Falling back to the network keeps a failed download from turning into a
    // video that simply never plays.
    _controller = file != null
        ? VideoPlayerController.file(file)
        : VideoPlayerController.networkUrl(Uri.parse(widget.mediaUrl));

    try {
      await _controller!.initialize();
    } catch (e) {
      debugPrint('[Video] could not initialise ${widget.mediaUrl}: $e');
      return;
    }
    if (mounted) setState(() => _isInitialized = true);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
                if (_isInitialized && _controller != null)
                  AspectRatio(
                    aspectRatio: _controller!.value.aspectRatio,
                    child: VideoPlayer(_controller!),
                  )
                else
                  const CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppTheme.primaryColor,
                  ),
                if (_isInitialized)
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
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black87,
        pageBuilder: (context, animation, secondaryAnimation) {
          return FadeTransition(
            opacity: animation,
            child: _FullScreenVideoView(
              mediaUrl: widget.mediaUrl,
              messageId: widget.messageId,
            ),
          );
        },
      ),
    );
  }
}

/// Full-screen video player with play/pause controls.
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
      debugPrint('[Video] could not initialise ${widget.mediaUrl}: $e');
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
      ),
      body: Hero(
        tag: 'video_${widget.messageId}',
        child: GestureDetector(
          onTap: _togglePlay,
          child: Center(
            child: _controller?.value.isInitialized ?? false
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
