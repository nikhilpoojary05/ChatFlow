import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:real_time_chat/repositories/storage_repository.dart';

// ── Repository provider ────────────────────────────────────────────────────

final storageRepositoryProvider = Provider<StorageRepository>((ref) {
  return StorageRepository();
});

// ── Upload progress ────────────────────────────────────────────────────────

/// True while a media upload is in flight.
///
/// Byte-level progress is no longer reported (see StorageRepository._upload),
/// so the bar is shown from this and left indeterminate.
final isUploadingProvider = StateProvider<bool>((ref) => false);

/// Tracks the current upload progress (0.0–1.0), or null when unknown.
final uploadProgressProvider = StateProvider<double?>((ref) => null);

// ── Media upload notifier ──────────────────────────────────────────────────

/// Encapsulates the pick → compress → upload pipeline.
///
/// Returns the Firebase Storage download URL on success, null if cancelled.
class MediaUploadNotifier extends AsyncNotifier<String?> {
  @override
  Future<String?> build() async => null;

  StorageRepository get _repo => ref.read(storageRepositoryProvider);

  /// Picks an image or video from the [source] (gallery or camera),
  /// compresses it, uploads it, and returns the download URL.
  Future<String?> pickAndUpload({
    required String chatId,
    ImageSource source = ImageSource.gallery,
    bool isVideo = false,
  }) async {
    state = const AsyncLoading();
    ref.read(isUploadingProvider.notifier).state = true;

    final url = await AsyncValue.guard(() async {
      if (isVideo) {
        return _repo.pickCompressAndUploadVideo(
          chatId: chatId,
          source: source,
          onProgress: (progress) {
            ref.read(uploadProgressProvider.notifier).state = progress;
          },
        );
      } else {
        return _repo.pickCompressAndUpload(
          chatId: chatId,
          source: source,
          onProgress: (progress) {
            ref.read(uploadProgressProvider.notifier).state = progress;
          },
        );
      }
    });

    // Clear progress indicator
    ref.read(uploadProgressProvider.notifier).state = null;
    ref.read(isUploadingProvider.notifier).state = false;

    state = url;
    return url.valueOrNull;
  }

  /// Uploads an already-recorded voice note from disk.
  Future<String?> uploadVoiceNote({
    required String chatId,
    required String filePath,
  }) async {
    state = const AsyncLoading();
    ref.read(isUploadingProvider.notifier).state = true;

    final url = await AsyncValue.guard(() => _repo.uploadVoiceNote(
          chatId: chatId,
          filePath: filePath,
          onProgress: (progress) {
            ref.read(uploadProgressProvider.notifier).state = progress;
          },
        ));

    ref.read(uploadProgressProvider.notifier).state = null;
    ref.read(isUploadingProvider.notifier).state = false;
    state = url;
    return url.valueOrNull;
  }
}

final mediaUploadNotifierProvider =
    AsyncNotifierProvider<MediaUploadNotifier, String?>(
        MediaUploadNotifier.new);
