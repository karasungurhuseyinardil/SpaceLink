import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/settings/client_settings.dart';

/// [ClientSettingsStore] on the platform's preferences.
class PrefsClientSettingsStore implements ClientSettingsStore {
  final _prefs = SharedPreferencesAsync();

  @override
  Future<String?> read(String key) => _prefs.getString(key);

  @override
  Future<void> write(String key, String value) => _prefs.setString(key, value);
}

/// The device's own name where the platform keeps one that apps can read
/// (Android: the name in Settings > About phone). Null elsewhere.
abstract final class SystemInfo {
  static const _channel = MethodChannel('spacelink/system');

  static Future<String?> deviceName() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    try {
      final name = await _channel.invokeMethod<String>('deviceName');
      return name == null || name.trim().isEmpty ? null : name.trim();
    } on Object {
      return null;
    }
  }
}

/// Keeping the display awake while a session is open: FLAG_KEEP_SCREEN_ON on
/// Android, SetThreadExecutionState on Windows (native side in MainActivity.kt
/// and windows/runner/video_decoder_plugin.cpp). Not available on the web yet.
abstract final class ScreenAwake {
  static const _channel = MethodChannel('spacelink/system');

  static bool get isSupported =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.windows);

  static Future<void> set(bool on) async {
    if (!isSupported) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('keepScreenOn', {'on': on});
    } on MissingPluginException {
      // Running in a test or an embedder without the native side.
    }
  }
}
