import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:real_time_chat/core/config/cloudinary_config.dart';
import 'package:real_time_chat/models/message_model.dart';

/// On-disk cache for message media.
///
/// Images already came through `CachedNetworkImage`, but video and voice notes
/// did not: the video player was handed a network URL and the audio player a
/// `UrlSource`, so every time a bubble scrolled into view — or the app was
/// reopened — the file was fetched from Cloudinary again. That is a spinner on
/// every view, repeated mobile data for bytes already downloaded, and nothing
/// playable at all when offline.
///
/// Everything here is best effort. A cache miss or a failed download must never
/// break playback: callers fall back to streaming from the network.
class MediaCacheService {
  MediaCacheService._();

  static final MediaCacheService instance = MediaCacheService._();

  /// Kept separate from the image cache so a burst of video does not evict
  /// avatars and photos, which are far cheaper to keep.
  static final CacheManager _manager = CacheManager(
    Config(
      'konvo_media',
      stalePeriod: const Duration(days: 30),
      maxNrOfCacheObjects: 300,
    ),
  );

  /// URLs currently downloading, so two bubbles for the same file — or a
  /// prefetch racing a tap — do not fetch it twice.
  final Map<String, Future<File?>> _inFlight = {};

  /// The already-downloaded file for [url], or null if it is not cached yet.
  ///
  /// Never touches the network. Use this on the first build so a cached video
  /// starts instantly instead of flashing a spinner while the cache is asked.
  Future<File?> cachedOnly(String url) async {
    if (url.isEmpty) return null;
    try {
      final info = await _manager.getFileFromCache(url);
      return info?.file;
    } catch (e) {
      debugPrint('[MediaCache] lookup failed for $url: $e');
      return null;
    }
  }

  /// The file for [url], downloading it if this is the first time.
  ///
  /// Returns null rather than throwing when the download fails, so the caller
  /// can fall back to streaming.
  Future<File?> fileFor(String url) {
    if (url.isEmpty) return Future.value(null);

    final existing = _inFlight[url];
    if (existing != null) return existing;

    final future = _download(url).whenComplete(() => _inFlight.remove(url));
    _inFlight[url] = future;
    return future;
  }

  Future<File?> _download(String url) async {
    try {
      final info = await _manager.getSingleFile(url);
      return info;
    } catch (e) {
      debugPrint('[MediaCache] download failed for $url: $e');
      return null;
    }
  }

  /// How many media files are fetched at once while warming the cache.
  ///
  /// Prefetching is background work and must not starve the request the user
  /// is actually waiting on, nor saturate a phone's connection.
  static const int _prefetchConcurrency = 3;

  /// Downloads anything in [urls] that is not cached yet.
  ///
  /// Awaiting this is optional — the point is that by the time the user scrolls
  /// to a video, it is already on disk.
  Future<void> warm(Iterable<String> urls) async {
    final pending = <String>[];
    for (final url in urls) {
      if (url.isEmpty || _inFlight.containsKey(url)) continue;
      if (await cachedOnly(url) == null) pending.add(url);
    }
    if (pending.isEmpty) return;

    debugPrint('[MediaCache] warming ${pending.length} file(s)');
    for (var i = 0; i < pending.length; i += _prefetchConcurrency) {
      final batch = pending.skip(i).take(_prefetchConcurrency);
      await Future.wait(batch.map(fileFor));
    }
  }

  /// Warms the image cache for [urls].
  ///
  /// Images are served by `CachedNetworkImage`, which reads its own
  /// `DefaultCacheManager` — not the store above. Warming them into the wrong
  /// manager downloads bytes nothing will ever look at, which is exactly what
  /// the first version of this did.
  Future<void> warmImages(Iterable<String> urls) async {
    final pending = <String>[];
    for (final url in urls) {
      if (url.isEmpty) continue;
      try {
        if (await DefaultCacheManager().getFileFromCache(url) == null) {
          pending.add(url);
        }
      } catch (_) {
        pending.add(url);
      }
    }
    if (pending.isEmpty) return;

    debugPrint('[MediaCache] warming ${pending.length} image(s)');
    for (var i = 0; i < pending.length; i += _prefetchConcurrency) {
      await Future.wait(
        pending.skip(i).take(_prefetchConcurrency).map((url) async {
          try {
            await DefaultCacheManager().downloadFile(url);
          } catch (e) {
            debugPrint('[MediaCache] image warm failed for $url: $e');
          }
        }),
      );
    }
  }

  /// Everything worth having on disk before the user scrolls to it.
  ///
  /// Split by destination because the two caches are different: pictures — a
  /// photo's thumbnail, a video's poster frame — belong in the image cache at
  /// the exact transformed URL the widget will ask for, while the video and
  /// audio files themselves belong in the media store, at their raw URL.
  static ({List<String> images, List<String> files}) prefetchTargets(
    List<MessageModel> messages, {
    int limit = 12,
  }) {
    final images = <String>[];
    final files = <String>[];

    for (final message in messages.reversed) {
      final url = message.mediaUrl;
      if (url == null || url.isEmpty || !url.startsWith('http')) continue;

      if (message.isImage) {
        // The thumbnail is what the bubble renders. The raw URL is a different
        // URL and warming it would not help.
        final thumb = CloudinaryConfig.thumbnail(url);
        if (!images.contains(thumb)) images.add(thumb);
      } else if (message.isVideo) {
        final poster = CloudinaryConfig.videoPoster(url);
        if (!images.contains(poster)) images.add(poster);
        if (!files.contains(url)) files.add(url);
      } else if (message.isAudio) {
        if (!files.contains(url)) files.add(url);
      }

      if (images.length + files.length >= limit) break;
    }

    return (images: images, files: files);
  }

  /// Warms both caches for [messages].
  Future<void> warmForMessages(List<MessageModel> messages, {int limit = 12}) async {
    final targets = prefetchTargets(messages, limit: limit);
    // Pictures first: they are small, and they are what the user sees on the
    // way to everything else.
    await warmImages(targets.images);
    await warm(targets.files);
  }

  /// Clears every cached media file. Wired to the storage screen.
  Future<void> clear() async {
    try {
      await _manager.emptyCache();
    } catch (e) {
      debugPrint('[MediaCache] clear failed: $e');
    }
  }
}
