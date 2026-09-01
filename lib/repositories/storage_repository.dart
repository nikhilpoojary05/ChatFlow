import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:real_time_chat/core/config/cloudinary_config.dart';
import 'package:video_compress/video_compress.dart';

final storageRepositoryProvider = Provider<StorageRepository>((ref) {
  return StorageRepository();
});

/// Thrown when an upload fails, with a message fit to show a user.
class MediaUploadException implements Exception {
  MediaUploadException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Uploads chat media and avatars to Cloudinary.
///
/// See [CloudinaryConfig] for why this isn't Firebase Storage and what the
/// trade-offs are.
class StorageRepository {
  StorageRepository({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  static const int _maxBytes = 50 * 1024 * 1024;

  // ── Core upload ────────────────────────────────────────────────────────────

  /// POSTs [bytes] to Cloudinary and returns the delivery URL.
  ///
  /// [resourceType] is Cloudinary's own term: `image`, `video` (which also
  /// covers audio) or `raw`.
  Future<String> _upload({
    required List<int> bytes,
    required String fileName,
    required String resourceType,
    required String folder,
    void Function(double)? onProgress,
  }) async {
    if (!CloudinaryConfig.isConfigured) {
      throw MediaUploadException(
        'Media uploads are not configured yet. Add your Cloudinary cloud name '
        'and upload preset — see lib/core/config/cloudinary_config.dart.',
      );
    }
    if (bytes.length > _maxBytes) {
      throw MediaUploadException('That file is larger than the 50 MB limit.');
    }

    final uri = CloudinaryConfig.uploadUri(resourceType);

    final multipart = http.MultipartRequest('POST', uri)
      ..fields['upload_preset'] = CloudinaryConfig.uploadPreset
      ..fields['folder'] = folder
      ..files.add(http.MultipartFile.fromBytes('file', bytes,
          filename: fileName));

    // MultipartRequest gives no progress signal, so the finalised body is piped
    // through a StreamedRequest and counted on the way past. Without this the
    // progress bar would sit at zero and jump to done, which on a slow phone
    // upload looks indistinguishable from a hang.
    final total = multipart.contentLength;
    final streamed = http.StreamedRequest('POST', uri)
      ..headers.addAll(multipart.headers)
      ..contentLength = total;

    var sent = 0;
    multipart.finalize().listen(
      (chunk) {
        sent += chunk.length;
        if (total > 0) onProgress?.call(sent / total);
        streamed.sink.add(chunk);
      },
      onDone: streamed.sink.close,
      onError: (Object e) => streamed.sink.addError(e),
      cancelOnError: true,
    );

    final http.StreamedResponse response;
    try {
      response = await _client.send(streamed);
    } catch (e) {
      throw MediaUploadException(
          'Upload failed. Check your connection and try again.');
    }

    final body = await response.stream.bytesToString();
    if (response.statusCode < 200 || response.statusCode >= 300) {
      debugPrint('[Cloudinary] ${response.statusCode}: $body');
      throw MediaUploadException(_readableError(response.statusCode, body));
    }

    final decoded = jsonDecode(body) as Map<String, dynamic>;
    final url = decoded['secure_url'] as String?;
    if (url == null) {
      throw MediaUploadException('Upload succeeded but returned no URL.');
    }
    return url;
  }

  static String _readableError(int status, String body) {
    String detail = '';
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['error'] is Map) {
        detail = (decoded['error']['message'] as String?) ?? '';
      }
    } catch (_) {
      // Non-JSON error body; fall through to the generic message.
    }

    if (status == 401 || status == 403) {
      return 'Upload was rejected. The upload preset may not be unsigned.';
    }
    if (status == 413) {
      return 'That file is too large for the upload preset.';
    }
    if (detail.isNotEmpty) return 'Upload failed: $detail';
    return 'Upload failed. Please try again.';
  }

  static String _stamp() => DateTime.now().millisecondsSinceEpoch.toString();

  // ── Avatars ────────────────────────────────────────────────────────────────

  /// Uploads a profile picture.
  Future<String> uploadProfileImage({
    required String userId,
    File? file,
    Uint8List? webBytes,
    required String extension,
  }) async {
    final bytes = webBytes ?? await file?.readAsBytes();
    if (bytes == null) {
      throw ArgumentError('Must provide either file or webBytes');
    }

    return _upload(
      bytes: bytes,
      fileName: '$userId.$extension',
      resourceType: 'image',
      folder: 'avatars',
    );
  }

  // ── Chat media ─────────────────────────────────────────────────────────────

  /// Picks an image, uploads it, and tracks progress.
  Future<String?> pickCompressAndUpload({
    required String chatId,
    required ImageSource source,
    required Function(double) onProgress,
  }) async {
    final picker = ImagePicker();
    final xFile = await picker.pickImage(source: source, imageQuality: 70);
    if (xFile == null) return null;

    final rawExt = xFile.name.split('.').last;
    final extension = rawExt.isEmpty ? 'jpg' : rawExt;
    final bytes = await xFile.readAsBytes();

    return _upload(
      bytes: bytes,
      fileName: '${_stamp()}.$extension',
      resourceType: 'image',
      folder: 'chat_media/$chatId',
      onProgress: onProgress,
    );
  }

  /// Picks a video, compresses it where supported, uploads it, and tracks
  /// progress.
  Future<String?> pickCompressAndUploadVideo({
    required String chatId,
    required ImageSource source,
    required Function(double) onProgress,
  }) async {
    final picker = ImagePicker();
    final xFile = await picker.pickVideo(source: source);
    if (xFile == null) return null;

    List<int> bytes;
    if (kIsWeb) {
      bytes = await xFile.readAsBytes();
    } else {
      // video_compress has no web implementation, and compression is what keeps
      // a phone recording under the size cap.
      File videoFile = File(xFile.path);
      try {
        final info = await VideoCompress.compressVideo(
          videoFile.path,
          quality: VideoQuality.MediumQuality,
          deleteOrigin: false,
        );
        if (info?.file != null) videoFile = info!.file!;
      } catch (e) {
        debugPrint('[Video] Compression failed ($e); uploading the original.');
      }
      bytes = await videoFile.readAsBytes();
    }

    return _upload(
      bytes: bytes,
      fileName: '${_stamp()}.mp4',
      resourceType: 'video',
      folder: 'chat_media/$chatId',
      onProgress: onProgress,
    );
  }

  /// Uploads a recorded voice note. Cloudinary serves audio under its `video`
  /// resource type.
  Future<String> uploadVoiceNote({
    required String chatId,
    required String filePath,
    void Function(double)? onProgress,
  }) async {
    final bytes = await File(filePath).readAsBytes();
    final ext = filePath.split('.').last;

    return _upload(
      bytes: bytes,
      fileName: '${_stamp()}.${ext.isEmpty ? 'm4a' : ext}',
      resourceType: 'video',
      folder: 'chat_media/$chatId',
      onProgress: onProgress,
    );
  }
}
