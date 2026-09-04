import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:gal/gal.dart';
import 'package:real_time_chat/core/config/cloudinary_config.dart';
import 'package:real_time_chat/core/theme/app_theme.dart';
import 'package:real_time_chat/services/media_cache_service.dart';

/// Saves a photo or video out of the app and into the phone's own gallery.
///
/// Everything the app downloads otherwise lives in its private cache
/// directory, which is invisible to the gallery and to a file manager, and is
/// deleted with the app. Saving copies the file into the shared media store,
/// where Photos and Files can see it and where it survives uninstalling.
class MediaSaver {
  MediaSaver._();

  /// Saves the media at [url] and reports the outcome to the user.
  ///
  /// [isVideo] picks the right gallery bucket. Images are saved at full size
  /// rather than at the thumbnail transformation the bubble displays — saving
  /// a deliberately shrunk copy of someone's photo would be a poor surprise.
  static Future<void> save(
    BuildContext context, {
    required String url,
    required bool isVideo,
  }) async {
    final messenger = ScaffoldMessenger.of(context);

    void report(String message, {bool error = false}) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(message),
            behavior: SnackBarBehavior.floating,
            backgroundColor: error ? AppTheme.errorColor : null,
          ),
        );
    }

    // gal talks to the Android and iOS media stores and has no web
    // implementation, so on web this would throw MissingPluginException and be
    // swallowed by the catch below as a misleading "could not save". Browsers
    // already have their own save-image affordance, so say what is true.
    if (kIsWeb) {
      report('Use your browser to save this file', error: true);
      return;
    }

    try {
      // Android 13+ grants this without a prompt for the app's own additions;
      // older versions ask once.
      if (!await Gal.hasAccess(toAlbum: true)) {
        final granted = await Gal.requestAccess(toAlbum: true);
        if (!granted) {
          report('Konvo needs permission to save to your gallery',
              error: true);
          return;
        }
      }

      report(isVideo ? 'Saving video…' : 'Saving photo…');

      final String? path;
      if (isVideo) {
        // Usually already on disk: the bubble prefetches it.
        path = (await MediaCacheService.instance.fileFor(url))?.path;
      } else {
        final file =
            await DefaultCacheManager().getSingleFile(CloudinaryConfig.fullSize(url));
        path = file.path;
      }

      if (path == null) {
        report('Could not download this file', error: true);
        return;
      }

      // A named album keeps saved media together rather than scattering it
      // through the camera roll.
      if (isVideo) {
        await Gal.putVideo(path, album: 'Konvo');
      } else {
        await Gal.putImage(path, album: 'Konvo');
      }

      report(isVideo ? 'Video saved to your gallery' : 'Photo saved to your gallery');
    } on GalException catch (e) {
      report('Could not save: ${e.type.message}', error: true);
    } catch (e) {
      report('Could not save this file', error: true);
      debugPrint('[MediaSaver] $url failed: $e');
    }
  }
}
