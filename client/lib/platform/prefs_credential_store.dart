import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../core/session/credentials.dart';

/// [CredentialStore] kept in the platform's preferences (SharedPreferences
/// on Android, NSUserDefaults on iOS, a JSON file on Windows, localStorage
/// on the web).
///
/// Tokens are stored as plain values. They only let this client connect to
/// the hosts that issued them, and each host can revoke its token.
class PrefsCredentialStore implements CredentialStore {
  PrefsCredentialStore._(this._prefs, this.clientId, this._tokens, this._certificates);

  static const _clientIdKey = 'spacelink.clientId';
  static const _tokensKey = 'spacelink.tokens';
  static const _certificatesKey = 'spacelink.certificates';

  final SharedPreferencesAsync _prefs;
  final Map<String, String> _tokens;
  final Map<String, String> _certificates;

  @override
  final String clientId;

  static Future<PrefsCredentialStore> load() async {
    final prefs = SharedPreferencesAsync();
    var clientId = await prefs.getString(_clientIdKey);
    if (clientId == null || clientId.isEmpty) {
      clientId = newClientId();
      await prefs.setString(_clientIdKey, clientId);
    }

    // Unreadable maps start empty: hosts ask to pair again, certificates are pinned again.
    final tokens = _readMap(await prefs.getString(_tokensKey));
    final certificates = _readMap(await prefs.getString(_certificatesKey));
    return PrefsCredentialStore._(prefs, clientId, tokens, certificates);
  }

  static Map<String, String> _readMap(String? stored) {
    final map = <String, String>{};
    if (stored == null) {
      return map;
    }
    try {
      final decoded = jsonDecode(stored);
      if (decoded is Map<String, Object?>) {
        for (final MapEntry(:key, :value) in decoded.entries) {
          if (value is String) {
            map[key] = value;
          }
        }
      }
    } on FormatException {
      // Unreadable.
    }
    return map;
  }

  @override
  String? certificateFor(String hostId) => _certificates[hostId];

  @override
  Future<void> saveCertificate(String hostId, String fingerprint) async {
    _certificates[hostId] = fingerprint;
    await _prefs.setString(_certificatesKey, jsonEncode(_certificates));
  }

  @override
  Future<void> removeCertificate(String hostId) async {
    _certificates.remove(hostId);
    await _prefs.setString(_certificatesKey, jsonEncode(_certificates));
  }

  @override
  String? tokenFor(String hostId) => _tokens[hostId];

  @override
  Future<void> saveToken(String hostId, String token) async {
    _tokens[hostId] = token;
    await _prefs.setString(_tokensKey, jsonEncode(_tokens));
  }

  @override
  Future<void> removeToken(String hostId) async {
    _tokens.remove(hostId);
    await _prefs.setString(_tokensKey, jsonEncode(_tokens));
  }
}
