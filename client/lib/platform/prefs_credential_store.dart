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
  PrefsCredentialStore._(this._prefs, this.clientId, this._tokens);

  static const _clientIdKey = 'spacelink.clientId';
  static const _tokensKey = 'spacelink.tokens';

  final SharedPreferencesAsync _prefs;
  final Map<String, String> _tokens;

  @override
  final String clientId;

  static Future<PrefsCredentialStore> load() async {
    final prefs = SharedPreferencesAsync();
    var clientId = await prefs.getString(_clientIdKey);
    if (clientId == null || clientId.isEmpty) {
      clientId = newClientId();
      await prefs.setString(_clientIdKey, clientId);
    }

    final tokens = <String, String>{};
    final stored = await prefs.getString(_tokensKey);
    if (stored != null) {
      try {
        final decoded = jsonDecode(stored);
        if (decoded is Map<String, Object?>) {
          for (final MapEntry(:key, :value) in decoded.entries) {
            if (value is String) {
              tokens[key] = value;
            }
          }
        }
      } on FormatException {
        // Unreadable: start without tokens; hosts will ask to pair again.
      }
    }
    return PrefsCredentialStore._(prefs, clientId, tokens);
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
