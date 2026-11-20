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

  /// SHA-256 of the TLS certificate pinned for [hostId] (lowercase hex), or
  /// null when none is pinned yet.
  String? certificateFor(String hostId);

  Future<void> saveCertificate(String hostId, String fingerprint);

  Future<void> removeCertificate(String hostId);
}

/// [CredentialStore] that forgets everything when the process ends.
/// Used by tests and the command-line probe.
class MemoryCredentialStore implements CredentialStore {
  MemoryCredentialStore({String? clientId}) : clientId = clientId ?? newClientId();

  final Map<String, String> _tokens = {};
  final Map<String, String> _certificates = {};

  @override
  final String clientId;

  @override
  String? tokenFor(String hostId) => _tokens[hostId];

  @override
  Future<void> saveToken(String hostId, String token) async => _tokens[hostId] = token;

  @override
  Future<void> removeToken(String hostId) async => _tokens.remove(hostId);

  @override
  String? certificateFor(String hostId) => _certificates[hostId];

  @override
  Future<void> saveCertificate(String hostId, String fingerprint) async => _certificates[hostId] = fingerprint;

  @override
  Future<void> removeCertificate(String hostId) async => _certificates.remove(hostId);
}

/// 128 random bits as 32 lowercase hex digits.
String newClientId() {
  final random = Random.secure();
  return [for (var i = 0; i < 16; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
}
