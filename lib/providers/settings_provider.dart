import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:real_time_chat/providers/theme_provider.dart';

class AppSettings {
  final bool readReceipts;
  final String lastSeenVisibility; // 'everyone', 'contacts', 'nobody'
  final String profilePhotoVisibility; // 'everyone', 'contacts', 'nobody'
  final bool soundEnabled;
  final bool vibrateEnabled;
  final bool enterToSend;
  final String textSize; // 'small', 'medium', 'large'
  final String chatWallpaper; // 'default', 'solid', 'image'
  final bool autoDownloadMedia;

  AppSettings({
    this.readReceipts = true,
    this.lastSeenVisibility = 'everyone',
    this.profilePhotoVisibility = 'everyone',
    this.soundEnabled = true,
    this.vibrateEnabled = true,
    this.enterToSend = false,
    this.textSize = 'medium',
    this.chatWallpaper = 'default',
    this.autoDownloadMedia = true,
  });

  AppSettings copyWith({
    bool? readReceipts,
    String? lastSeenVisibility,
    String? profilePhotoVisibility,
    bool? soundEnabled,
    bool? vibrateEnabled,
    bool? enterToSend,
    String? textSize,
    String? chatWallpaper,
    bool? autoDownloadMedia,
  }) {
    return AppSettings(
      readReceipts: readReceipts ?? this.readReceipts,
      lastSeenVisibility: lastSeenVisibility ?? this.lastSeenVisibility,
      profilePhotoVisibility: profilePhotoVisibility ?? this.profilePhotoVisibility,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      vibrateEnabled: vibrateEnabled ?? this.vibrateEnabled,
      enterToSend: enterToSend ?? this.enterToSend,
      textSize: textSize ?? this.textSize,
      chatWallpaper: chatWallpaper ?? this.chatWallpaper,
      autoDownloadMedia: autoDownloadMedia ?? this.autoDownloadMedia,
    );
  }
}

class SettingsNotifier extends Notifier<AppSettings> {
  @override
  AppSettings build() {
    final prefs = ref.watch(sharedPreferencesProvider);
    return AppSettings(
      readReceipts: prefs.getBool('readReceipts') ?? true,
      lastSeenVisibility: prefs.getString('lastSeenVisibility') ?? 'everyone',
      profilePhotoVisibility: prefs.getString('profilePhotoVisibility') ?? 'everyone',
      soundEnabled: prefs.getBool('soundEnabled') ?? true,
      vibrateEnabled: prefs.getBool('vibrateEnabled') ?? true,
      enterToSend: prefs.getBool('enterToSend') ?? false,
      textSize: prefs.getString('textSize') ?? 'medium',
      chatWallpaper: prefs.getString('chatWallpaper') ?? 'default',
      autoDownloadMedia: prefs.getBool('autoDownloadMedia') ?? true,
    );
  }

  void updateReadReceipts(bool value) {
    state = state.copyWith(readReceipts: value);
    ref.read(sharedPreferencesProvider).setBool('readReceipts', value);
  }

  void updateLastSeenVisibility(String value) {
    state = state.copyWith(lastSeenVisibility: value);
    ref.read(sharedPreferencesProvider).setString('lastSeenVisibility', value);
  }

  void updateProfilePhotoVisibility(String value) {
    state = state.copyWith(profilePhotoVisibility: value);
    ref.read(sharedPreferencesProvider).setString('profilePhotoVisibility', value);
  }

  void updateSoundEnabled(bool value) {
    state = state.copyWith(soundEnabled: value);
    ref.read(sharedPreferencesProvider).setBool('soundEnabled', value);
  }

  void updateVibrateEnabled(bool value) {
    state = state.copyWith(vibrateEnabled: value);
    ref.read(sharedPreferencesProvider).setBool('vibrateEnabled', value);
  }

  void updateEnterToSend(bool value) {
    state = state.copyWith(enterToSend: value);
    ref.read(sharedPreferencesProvider).setBool('enterToSend', value);
  }

  void updateTextSize(String value) {
    state = state.copyWith(textSize: value);
    ref.read(sharedPreferencesProvider).setString('textSize', value);
  }

  void updateChatWallpaper(String value) {
    state = state.copyWith(chatWallpaper: value);
    ref.read(sharedPreferencesProvider).setString('chatWallpaper', value);
  }

  void updateAutoDownloadMedia(bool value) {
    state = state.copyWith(autoDownloadMedia: value);
    ref.read(sharedPreferencesProvider).setBool('autoDownloadMedia', value);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);
