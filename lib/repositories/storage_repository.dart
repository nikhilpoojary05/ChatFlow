import 'dart:io';
import 'dart:typed_data';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_compress/video_compress.dart';

final storageRepositoryProvider = Provider<StorageRepository>((ref) {
  return StorageRepository();
});

class StorageRepository {
  StorageRepository({FirebaseStorage? storage})
      : _storage = storage ?? FirebaseStorage.instance;

  final FirebaseStorage _storage;

  /// Uploads a profile picture.
  Future<String> uploadProfileImage({
    required String userId,
    File? file,
    Uint8List? webBytes,
    required String extension,
  }) async {
    final ref = _storage.ref().child('avatars').child('$userId.$extension');

    UploadTask uploadTask;
    if (webBytes != null) {
      uploadTask = ref.putData(
        webBytes,
        SettableMetadata(contentType: 'image/$extension'),
      );
    } else if (file != null) {
      uploadTask = ref.putFile(
        file,
        SettableMetadata(contentType: 'image/$extension'),
      );
    } else {
      throw ArgumentError('Must provide either file or webBytes');
    }

    final snapshot = await uploadTask;
    return await snapshot.ref.getDownloadURL();
  }

  /// Picks an image, uploads it, and tracks progress.
  Future<String?> pickCompressAndUpload({
    required String chatId,
    required ImageSource source,
    required Function(double) onProgress,
  }) async {
    final picker = ImagePicker();
    final xFile = await picker.pickImage(source: source, imageQuality: 70);
    if (xFile == null) return null;

    final ext = xFile.name.split('.').last;
    final extension = ext.isEmpty ? 'jpg' : ext;
    final fileName = '${DateTime.now().millisecondsSinceEpoch}.$extension';
    final ref = _storage.ref().child('chat_media').child(chatId).child(fileName);

    UploadTask uploadTask;
    if (kIsWeb) {
      final bytes = await xFile.readAsBytes();
      if (bytes.lengthInBytes > 50 * 1024 * 1024) {
        throw Exception('Image size exceeds 50MB limit');
      }
      uploadTask = ref.putData(
          bytes, SettableMetadata(contentType: 'image/$extension'));
    } else {
      final file = File(xFile.path);
      if (file.lengthSync() > 50 * 1024 * 1024) {
        throw Exception('Image size exceeds 50MB limit');
      }
      uploadTask = ref.putFile(
          file, SettableMetadata(contentType: 'image/$extension'));
    }

    uploadTask.snapshotEvents.listen((event) {
      final progress = event.bytesTransferred / event.totalBytes;
      onProgress(progress);
    });

    final snapshot = await uploadTask;
    return await snapshot.ref.getDownloadURL();
  }

  /// Picks a video, optionally compresses it, uploads it, and tracks progress.
  Future<String?> pickCompressAndUploadVideo({
    required String chatId,
    required ImageSource source,
    required Function(double) onProgress,
  }) async {
    final picker = ImagePicker();
    final xFile = await picker.pickVideo(source: source);
    if (xFile == null) return null;

    File videoFile = File(xFile.path);

    // Compress video if not on Web (video_compress doesn't support Web)
    if (!kIsWeb) {
      final info = await VideoCompress.compressVideo(
        videoFile.path,
        quality: VideoQuality.MediumQuality,
        deleteOrigin: false,
      );
      if (info != null && info.file != null) {
        videoFile = info.file!;
      }
    }

    final ext = 'mp4';
    final fileName = '${DateTime.now().millisecondsSinceEpoch}.$ext';
    final ref = _storage.ref().child('chat_media').child(chatId).child(fileName);

    UploadTask uploadTask;
    if (kIsWeb) {
      final bytes = await xFile.readAsBytes();
      if (bytes.lengthInBytes > 50 * 1024 * 1024) {
        throw Exception('Video size exceeds 50MB limit');
      }
      uploadTask = ref.putData(
          bytes, SettableMetadata(contentType: 'video/$ext'));
    } else {
      if (videoFile.lengthSync() > 50 * 1024 * 1024) {
        throw Exception('Video size exceeds 50MB limit after compression');
      }
      uploadTask = ref.putFile(
          videoFile, SettableMetadata(contentType: 'video/$ext'));
    }

    uploadTask.snapshotEvents.listen((event) {
      final progress = event.bytesTransferred / event.totalBytes;
      onProgress(progress);
    });

    final snapshot = await uploadTask;
    return await snapshot.ref.getDownloadURL();
  }
}
