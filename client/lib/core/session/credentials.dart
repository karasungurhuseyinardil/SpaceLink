import 'dart:math';

/// This client's identity and the tokens hosts issued to it when pairing.
/// Implementations: [MemoryCredentialStore] here, a persistent one in
/// lib/platform/.
abstract interface class CredentialStore {
  /// Stable random identifier of this installation, sent in every Hello.
  String get clientId;

  /// Token issued by the host with [hostId], or null when not paired.
  String? tokenFor(String hostId);

  Future<void> saveToken(String hostId, String token);

  Future<void> removeToken(String hostId);
}

/// [CredentialStore] that forgets everything when the process ends.
/// Used by tests and the command-line probe.
class MemoryCredentialStore implements CredentialStore {
  MemoryCredentialStore({String? clientId}) : clientId = clientId ?? newClientId();

  final Map<String, String> _tokens = {};

  @override
  final String clientId;

  @override
  String? tokenFor(String hostId) => _tokens[hostId];

  @override
  Future<void> saveToken(String hostId, String token) async => _tokens[hostId] = token;

  @override
  Future<void> removeToken(String hostId) async => _tokens.remove(hostId);
}

/// 128 random bits as 32 lowercase hex digits.
String newClientId() {
  final random = Random.secure();
  return [for (var i = 0; i < 16; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
}
