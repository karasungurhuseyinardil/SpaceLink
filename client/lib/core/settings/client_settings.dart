import 'dart:convert';

import 'package:flutter/foundation.dart';

/// How the host's picture fills the client screen.
enum PictureFit {
  /// Whole picture visible, black bars where the shapes differ.
  contain,

  /// Screen filled, edges of the picture cropped.
  cover,
}

/// A host this client connected to.
class RecentHost {
  const RecentHost({required this.name, required this.address, required this.port, required this.lastConnected});

  factory RecentHost.fromJson(Map<String, Object?> json) => RecentHost(
    name: json['name']! as String,
    address: json['address']! as String,
    port: json['port']! as int,
    lastConnected: DateTime.fromMillisecondsSinceEpoch(json['lastConnected']! as int),
  );

  final String name;
  final String address;
  final int port;
  final DateTime lastConnected;

  Uri get uri => Uri(scheme: 'ws', host: address, port: port, path: '/');

  Map<String, Object?> toJson() => {
    'name': name,
    'address': address,
    'port': port,
    'lastConnected': lastConnected.millisecondsSinceEpoch,
  };
}

/// Where client preferences are kept. The persistent implementation is
/// PrefsClientSettingsStore in lib/platform/system_services.dart.
abstract interface class ClientSettingsStore {
  Future<String?> read(String key);

  Future<void> write(String key, String value);
}

class MemoryClientSettingsStore implements ClientSettingsStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;
}

/// Client preferences: picture fit, keep the screen on, language, recently used hosts.
class ClientSettings extends ChangeNotifier {
  ClientSettings(this._store);

  static const _fitKey = 'spacelink.pictureFit';
  static const _keepOnKey = 'spacelink.keepScreenOn';
  static const _recentKey = 'spacelink.recentHosts';
  static const _languageKey = 'spacelink.language';
  static const maxRecent = 10;

  final ClientSettingsStore _store;

  PictureFit pictureFit = PictureFit.contain;
  bool keepScreenOn = true;
  List<RecentHost> recentHosts = const [];

  /// Interface language code, or null to follow the system.
  String? languageCode;

  Future<void> load() async {
    pictureFit = PictureFit.values.asNameMap()[await _store.read(_fitKey)] ?? PictureFit.contain;
    keepScreenOn = (await _store.read(_keepOnKey)) != 'false';
    final language = await _store.read(_languageKey);
    languageCode = language == null || language.isEmpty ? null : language;
    final stored = await _store.read(_recentKey);
    if (stored != null) {
      try {
        recentHosts = [
          for (final entry in (jsonDecode(stored) as List).cast<Map<String, Object?>>()) RecentHost.fromJson(entry),
        ];
      } on Object {
        recentHosts = const [];
      }
    }
    notifyListeners();
  }

  Future<void> setPictureFit(PictureFit value) async {
    pictureFit = value;
    notifyListeners();
    await _store.write(_fitKey, value.name);
  }

  Future<void> setKeepScreenOn(bool value) async {
    keepScreenOn = value;
    notifyListeners();
    await _store.write(_keepOnKey, value.toString());
  }

  Future<void> setLanguage(String? code) async {
    languageCode = code;
    notifyListeners();
    await _store.write(_languageKey, code ?? '');
  }

  /// Moves the host to the top of the list (one entry per address and port).
  Future<void> rememberHost(String name, Uri uri) async {
    recentHosts = [
      RecentHost(name: name, address: uri.host, port: uri.port, lastConnected: DateTime.now()),
      for (final host in recentHosts)
        if (host.address != uri.host || host.port != uri.port) host,
    ].take(maxRecent).toList();
    notifyListeners();
    await _saveRecent();
  }

  Future<void> forgetHost(RecentHost host) async {
    recentHosts = [
      for (final other in recentHosts)
        if (other.address != host.address || other.port != host.port) other,
    ];
    notifyListeners();
    await _saveRecent();
  }

  Future<void> clearHistory() async {
    recentHosts = const [];
    notifyListeners();
    await _saveRecent();
  }

  Future<void> _saveRecent() => _store.write(_recentKey, jsonEncode([for (final host in recentHosts) host.toJson()]));
}
