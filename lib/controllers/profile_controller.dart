import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:real_time_chat/providers/auth_provider.dart';
import 'package:real_time_chat/repositories/storage_repository.dart';

final profileControllerProvider =
    AsyncNotifierProvider<ProfileController, void>(ProfileController.new);

class ProfileController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<void> updateName(String newName) async {
    final user = ref.read(currentUserProvider).valueOrNull;
    if (user == null || newName.trim().isEmpty) return;
    if (user.displayName == newName.trim()) return;

    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(authRepositoryProvider).updateProfile(
            userId: user.id,
            displayName: newName.trim(),
          );
    });
  }

  Future<void> updateUsername(String newUsername) async {
    final user = ref.read(currentUserProvider).valueOrNull;
    if (user == null || newUsername.trim().isEmpty) return;
    final cleanUsername = newUsername.trim().toLowerCase();
    if (user.username == cleanUsername) return;

    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final repo = ref.read(authRepositoryProvider);
      
      // Check uniqueness
      final isAvailable = await repo.isUsernameAvailable(cleanUsername);
      if (!isAvailable) {
        throw Exception('Username "@$cleanUsername" is already taken.');
      }

      await repo.updateProfile(
            userId: user.id,
            username: cleanUsername,
          );
    });
  }

  Future<void> updateAbout(String newAbout) async {
    final user = ref.read(currentUserProvider).valueOrNull;
    if (user == null || newAbout.trim().isEmpty) return;
    if (user.about == newAbout.trim()) return;

    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(authRepositoryProvider).updateProfile(
            userId: user.id,
            about: newAbout.trim(),
          );
    });
  }

  Future<void> pickAndUploadImage() async {
    final user = ref.read(currentUserProvider).valueOrNull;
    if (user == null) return;

    final picker = ImagePicker();
    final xFile = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 75,
    );

    if (xFile == null) return;

    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      String extension = xFile.name.split('.').last;
      if (extension.isEmpty) extension = 'jpg';

      Uint8List? bytes;
      File? file;

      if (kIsWeb) {
        bytes = await xFile.readAsBytes();
      } else {
        file = File(xFile.path);
      }

      final downloadUrl =
          await ref.read(storageRepositoryProvider).uploadProfileImage(
                userId: user.id,
                file: file,
                webBytes: bytes,
                extension: extension,
              );

      await ref.read(authRepositoryProvider).updateProfile(
            userId: user.id,
            photoUrl: downloadUrl,
          );
    });
  }
}
