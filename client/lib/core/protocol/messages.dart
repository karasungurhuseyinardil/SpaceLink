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

  /// Trusted, but the host user approves each connection: wait for the next result.
  static const String approvalRequired = 'approval_required';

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

  factory HelloAckMessage.fromJson(Map<String, Object?> json) => HelloAckMessage(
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

  factory AuthMessage.fromJson(Map<String, Object?> json) => AuthMessage(token: _field<String>(json, 'token'));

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

  factory AuthResultMessage.fromJson(Map<String, Object?> json) => AuthResultMessage(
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

  Map<String, Object?> toJson() => {'status': status, 'token': token, 'attemptsLeft': attemptsLeft, 'reason': reason};
}

/// Client → host while pairing.
class PairPinMessage {
  const PairPinMessage({required this.pin});

  factory PairPinMessage.fromJson(Map<String, Object?> json) => PairPinMessage(pin: _field<String>(json, 'pin'));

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

/// Values of [InputEventMessage.kind].
abstract final class InputKinds {
  /// Absolute pointer (mouse, touch, pen) at x, y.
  static const pointer = 'pointer';

  /// Relative mouse movement by deltaX, deltaY stream pixels (trackpad).
  static const move = 'move';

  /// Mouse button press or release at the current pointer position.
  static const button = 'button';

  /// Wheel by deltaX, deltaY: 120 per notch, positive is down and right.
  static const wheel = 'wheel';

  /// Physical key by W3C KeyboardEvent.code.
  static const key = 'key';

  /// Typed text.
  static const text = 'text';
}

abstract final class InputDevices {
  static const mouse = 'mouse';
  static const touch = 'touch';
  static const pen = 'pen';
}

abstract final class InputActions {
  static const down = 'down';
  static const move = 'move';
  static const up = 'up';
  static const cancel = 'cancel';

  /// Pen in range but not touching.
  static const hover = 'hover';
}

abstract final class InputButtons {
  static const left = 1;
  static const right = 2;
  static const middle = 4;

  /// Pen barrel button.
  static const barrel = 2;

  /// Pen used upside down.
  static const eraser = 32;
}

/// Client → host. One input event. Every field is always sent; fields a kind
/// does not use are zero or empty. Coordinates are 0–65535 across the
/// streamed picture.
class InputEventMessage {
  const InputEventMessage({
    required this.kind,
    this.device = '',
    this.action = '',
    this.pointerId = 0,
    this.x = 0,
    this.y = 0,
    this.buttons = 0,
    this.pressure = 0,
    this.deltaX = 0,
    this.deltaY = 0,
    this.code = '',
    this.text = '',
  });

  factory InputEventMessage.fromJson(Map<String, Object?> json) => InputEventMessage(
    kind: _field<String>(json, 'kind'),
    device: _field<String>(json, 'device'),
    action: _field<String>(json, 'action'),
    pointerId: _field<int>(json, 'pointerId'),
    x: _field<int>(json, 'x'),
    y: _field<int>(json, 'y'),
    buttons: _field<int>(json, 'buttons'),
    pressure: _field<int>(json, 'pressure'),
    deltaX: _field<int>(json, 'deltaX'),
    deltaY: _field<int>(json, 'deltaY'),
    code: _field<String>(json, 'code'),
    text: _field<String>(json, 'text'),
  );

  /// One of [InputKinds].
  final String kind;

  /// One of [InputDevices] for pointer events.
  final String device;

  /// One of [InputActions].
  final String action;
  final int pointerId;
  final int x;
  final int y;

  /// [InputButtons] bits held (pointer) or the one button (button kind).
  final int buttons;

  /// 0–1024.
  final int pressure;
  final int deltaX;
  final int deltaY;
  final String code;
  final String text;

  Map<String, Object?> toJson() => {
    'kind': kind,
    'device': device,
    'action': action,
    'pointerId': pointerId,
    'x': x,
    'y': y,
    'buttons': buttons,
    'pressure': pressure,
    'deltaX': deltaX,
    'deltaY': deltaY,
    'code': code,
    'text': text,
  };

  @override
  bool operator ==(Object other) =>
      other is InputEventMessage &&
      other.kind == kind &&
      other.device == device &&
      other.action == action &&
      other.pointerId == pointerId &&
      other.x == x &&
      other.y == y &&
      other.buttons == buttons &&
      other.pressure == pressure &&
      other.deltaX == deltaX &&
      other.deltaY == deltaY &&
      other.code == code &&
      other.text == text;

  @override
  int get hashCode => Object.hash(kind, device, action, pointerId, x, y, buttons, pressure, deltaX, deltaY, code, text);

  @override
  String toString() => 'InputEvent${toJson()}';
}

/// Host → client. Whether this client may control the host.
class InputPermissionMessage {
  const InputPermissionMessage({required this.allowed});

  factory InputPermissionMessage.fromJson(Map<String, Object?> json) =>
      InputPermissionMessage(allowed: _field<bool>(json, 'allowed'));

  final bool allowed;

  Map<String, Object?> toJson() => {'allowed': allowed};
}

/// Host → client. Where the host's pointer is, 0–65535 across the picture.
class CursorPositionMessage {
  const CursorPositionMessage({required this.x, required this.y, required this.visible});

  factory CursorPositionMessage.fromJson(Map<String, Object?> json) => CursorPositionMessage(
    x: _field<int>(json, 'x'),
    y: _field<int>(json, 'y'),
    visible: _field<bool>(json, 'visible'),
  );

  final int x;
  final int y;
  final bool visible;

  Map<String, Object?> toJson() => {'x': x, 'y': y, 'visible': visible};
}

/// Client → host. This device's screen in physical pixels, sent when it
/// changes (rotation); a host that made this device a monitor resizes it.
class ClientDisplayMessage {
  const ClientDisplayMessage({required this.width, required this.height});

  factory ClientDisplayMessage.fromJson(Map<String, Object?> json) =>
      ClientDisplayMessage(width: _field<int>(json, 'width'), height: _field<int>(json, 'height'));

  final int width;
  final int height;

  Map<String, Object?> toJson() => {'width': width, 'height': height};
}

/// Host → client. The pointer's image: straight-alpha RGBA, hotspot at the
/// pointer position, sized for a display [displayWidth] pixels wide.
class CursorShapeMessage {
  const CursorShapeMessage({
    required this.width,
    required this.height,
    required this.hotspotX,
    required this.hotspotY,
    required this.displayWidth,
    required this.rgba,
  });

  final int width;
  final int height;
  final int hotspotX;
  final int hotspotY;
  final int displayWidth;
  final Uint8List rgba;
}

/// Either direction. Sent before a clean close.
class GoodbyeMessage {
  const GoodbyeMessage({required this.reason});

  factory GoodbyeMessage.fromJson(Map<String, Object?> json) => GoodbyeMessage(reason: _field<String>(json, 'reason'));

  final String reason;

  Map<String, Object?> toJson() => {'reason': reason};
}

T _field<T>(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is T) {
    return value;
  }
  throw ProtocolException('Field "$key" is missing or not of type $T (got ${value.runtimeType}).');
}

List<String> _stringList(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is List && value.every((e) => e is String)) {
    return value.cast<String>();
  }
  throw ProtocolException('Field "$key" is missing or not a list of strings.');
}
