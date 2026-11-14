import 'dart:typed_data';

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

/// Values for [AuthResultMessage.status].
abstract final class AuthStatus {
  /// Session open. The token is new when the client was just paired.
  static const String ok = 'ok';

  /// Not trusted yet: send PairPin, or wait for the host user to approve.
  static const String pairingRequired = 'pairing_required';

  /// PairPin was wrong; [AuthResultMessage.attemptsLeft] remain.
  static const String wrongPin = 'wrong_pin';

  /// Pairing ended without success; [AuthResultMessage.reason] says why.
  static const String rejected = 'rejected';
}

/// Values for [AuthResultMessage.reason] when the status is rejected.
abstract final class PairingRejectReasons {
  static const String hostRejected = 'host_rejected';
  static const String tooManyAttempts = 'too_many_attempts';
  static const String timeout = 'pairing_timeout';
  static const String cooldown = 'cooldown';
}

/// Client → host. First message on every connection.
class HelloMessage {
  const HelloMessage({
    required this.protocolVersion,
    required this.clientId,
    required this.clientName,
    required this.platform,
    required this.screenWidth,
    required this.screenHeight,
    required this.codecs,
  });

  factory HelloMessage.fromJson(Map<String, Object?> json) => HelloMessage(
    protocolVersion: _field<int>(json, 'protocolVersion'),
    clientId: _field<String>(json, 'clientId'),
    clientName: _field<String>(json, 'clientName'),
    platform: _field<String>(json, 'platform'),
    screenWidth: _field<int>(json, 'screenWidth'),
    screenHeight: _field<int>(json, 'screenHeight'),
    codecs: _stringList(json, 'codecs'),
  );

  final int protocolVersion;

  /// Stable random identifier of this client installation.
  final String clientId;
  final String clientName;
  final String platform;

  /// Physical pixels.
  final int screenWidth;
  final int screenHeight;
  final List<String> codecs;

  Map<String, Object?> toJson() => {
    'protocolVersion': protocolVersion,
    'clientId': clientId,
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
    required this.hostId,
    required this.hostName,
    required this.reason,
    required this.message,
  });

  factory HelloAckMessage.fromJson(Map<String, Object?> json) =>
      HelloAckMessage(
        accepted: _field<bool>(json, 'accepted'),
        protocolVersion: _field<int>(json, 'protocolVersion'),
        hostId: _field<String>(json, 'hostId'),
        hostName: _field<String>(json, 'hostName'),
        reason: _field<String>(json, 'reason'),
        message: _field<String>(json, 'message'),
      );

  final bool accepted;
  final int protocolVersion;

  /// Stable identifier of the host; tokens are stored per host id.
  final String hostId;
  final String hostName;

  /// One of [RejectReasons]; empty when accepted.
  final String reason;

  /// Human-readable explanation; empty when accepted.
  final String message;

  Map<String, Object?> toJson() => {
    'accepted': accepted,
    'protocolVersion': protocolVersion,
    'hostId': hostId,
    'hostName': hostName,
    'reason': reason,
    'message': message,
  };
}

/// Client → host after an accepting HelloAck. Empty token when none is held.
class AuthMessage {
  const AuthMessage({required this.token});

  factory AuthMessage.fromJson(Map<String, Object?> json) =>
      AuthMessage(token: _field<String>(json, 'token'));

  final String token;

  Map<String, Object?> toJson() => {'token': token};
}

/// Host → client. Answer to Auth and PairPin, and the pairing decision.
class AuthResultMessage {
  const AuthResultMessage({
    required this.status,
    required this.token,
    required this.attemptsLeft,
    required this.reason,
  });

  factory AuthResultMessage.fromJson(Map<String, Object?> json) =>
      AuthResultMessage(
        status: _field<String>(json, 'status'),
        token: _field<String>(json, 'token'),
        attemptsLeft: _field<int>(json, 'attemptsLeft'),
        reason: _field<String>(json, 'reason'),
      );

  /// One of [AuthStatus].
  final String status;

  /// New token after pairing; empty otherwise.
  final String token;
  final int attemptsLeft;

  /// One of [PairingRejectReasons] when rejected; empty otherwise.
  final String reason;

  Map<String, Object?> toJson() => {
    'status': status,
    'token': token,
    'attemptsLeft': attemptsLeft,
    'reason': reason,
  };
}

/// Client → host while pairing.
class PairPinMessage {
  const PairPinMessage({required this.pin});

  factory PairPinMessage.fromJson(Map<String, Object?> json) =>
      PairPinMessage(pin: _field<String>(json, 'pin'));

  final String pin;

  Map<String, Object?> toJson() => {'pin': pin};
}

/// Host → client. Describes the video that follows.
class DisplayConfigMessage {
  const DisplayConfigMessage({
    required this.codec,
    required this.width,
    required this.height,
    required this.framesPerSecond,
    required this.bitrateKbps,
    required this.displayName,
  });

  factory DisplayConfigMessage.fromJson(Map<String, Object?> json) => DisplayConfigMessage(
    codec: _field<String>(json, 'codec'),
    width: _field<int>(json, 'width'),
    height: _field<int>(json, 'height'),
    framesPerSecond: _field<int>(json, 'framesPerSecond'),
    bitrateKbps: _field<int>(json, 'bitrateKbps'),
    displayName: _field<String>(json, 'displayName'),
  );

  final String codec;
  final int width;
  final int height;
  final int framesPerSecond;
  final int bitrateKbps;
  final String displayName;

  Map<String, Object?> toJson() => {
    'codec': codec,
    'width': width,
    'height': height,
    'framesPerSecond': framesPerSecond,
    'bitrateKbps': bitrateKbps,
    'displayName': displayName,
  };
}

/// Host → client. One encoded picture (binary payload, see docs/PROTOCOL.md).
class VideoFrameMessage {
  const VideoFrameMessage({required this.isKeyFrame, required this.timestampMicroseconds, required this.data});

  final bool isKeyFrame;
  final int timestampMicroseconds;

  /// One H.264 access unit, Annex B.
  final Uint8List data;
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
