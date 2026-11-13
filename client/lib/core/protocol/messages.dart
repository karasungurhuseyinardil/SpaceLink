// Control message payloads. Key order in toJson is the canonical order of
// docs/PROTOCOL.md; do not reorder.

/// Thrown when received bytes do not follow docs/PROTOCOL.md.
class ProtocolException implements Exception {
  const ProtocolException(this.message);

  final String message;

  @override
  String toString() => 'ProtocolException: $message';
}

/// Machine-readable values for [HelloAckMessage.reason].
abstract final class RejectReasons {
  static const String none = '';
  static const String versionMismatch = 'version_mismatch';
}

/// Client → host. First message on every connection.
class HelloMessage {
  const HelloMessage({
    required this.protocolVersion,
    required this.clientName,
    required this.platform,
    required this.screenWidth,
    required this.screenHeight,
    required this.codecs,
  });

  factory HelloMessage.fromJson(Map<String, Object?> json) => HelloMessage(
    protocolVersion: _field<int>(json, 'protocolVersion'),
    clientName: _field<String>(json, 'clientName'),
    platform: _field<String>(json, 'platform'),
    screenWidth: _field<int>(json, 'screenWidth'),
    screenHeight: _field<int>(json, 'screenHeight'),
    codecs: _stringList(json, 'codecs'),
  );

  final int protocolVersion;
  final String clientName;
  final String platform;

  /// Physical pixels.
  final int screenWidth;
  final int screenHeight;
  final List<String> codecs;

  Map<String, Object?> toJson() => {
    'protocolVersion': protocolVersion,
    'clientName': clientName,
    'platform': platform,
    'screenWidth': screenWidth,
    'screenHeight': screenHeight,
    'codecs': codecs,
  };
}

/// Host → client. Reply to [HelloMessage].
class HelloAckMessage {
  const HelloAckMessage({
    required this.accepted,
    required this.protocolVersion,
    required this.hostName,
    required this.reason,
    required this.message,
  });

  factory HelloAckMessage.fromJson(Map<String, Object?> json) =>
      HelloAckMessage(
        accepted: _field<bool>(json, 'accepted'),
        protocolVersion: _field<int>(json, 'protocolVersion'),
        hostName: _field<String>(json, 'hostName'),
        reason: _field<String>(json, 'reason'),
        message: _field<String>(json, 'message'),
      );

  final bool accepted;
  final int protocolVersion;
  final String hostName;

  /// One of [RejectReasons]; empty when accepted.
  final String reason;

  /// Human-readable explanation; empty when accepted.
  final String message;

  Map<String, Object?> toJson() => {
    'accepted': accepted,
    'protocolVersion': protocolVersion,
    'hostName': hostName,
    'reason': reason,
    'message': message,
  };
}

/// Either direction. Sent before a clean close.
class GoodbyeMessage {
  const GoodbyeMessage({required this.reason});

  factory GoodbyeMessage.fromJson(Map<String, Object?> json) =>
      GoodbyeMessage(reason: _field<String>(json, 'reason'));

  final String reason;

  Map<String, Object?> toJson() => {'reason': reason};
}

T _field<T>(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is T) {
    return value;
  }
  throw ProtocolException(
    'Field "$key" is missing or not of type $T (got ${value.runtimeType}).',
  );
}

List<String> _stringList(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is List && value.every((e) => e is String)) {
    return value.cast<String>();
  }
  throw ProtocolException('Field "$key" is missing or not a list of strings.');
}
