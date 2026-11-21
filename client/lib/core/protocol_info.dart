/// Wire protocol constants. Must stay in sync with docs/PROTOCOL.md and
/// host/src/SpaceLink.Protocol.
abstract final class ProtocolInfo {
  /// Incremented on any incompatible wire change.
  static const int version = 3;

  /// Default TCP port the host listens on for WebSocket connections.
  static const int defaultPort = 47800;

  /// mDNS service type advertised by the host.
  static const String mdnsServiceType = '_spacelink._tcp';
}

/// Message type identifiers. Values are part of the wire format: never
/// renumber, only append.
enum MessageType {
  hello(1),
  helloAck(2),
  displayConfig(3),
  videoFrame(4),
  inputEvent(5),
  ping(6),
  pong(7),
  goodbye(8),
  auth(9),
  authResult(10),
  pairPin(11),
  keyFrameRequest(12),
  inputPermission(13),
  cursorShape(14),
  cursorPosition(15),
  screenshotRequest(16),
  screenshot(17),
  clientDisplay(18);

  const MessageType(this.wireValue);

  final int wireValue;

  /// The type with this wire value, or null when unknown.
  static MessageType? fromWire(int value) {
    for (final type in values) {
      if (type.wireValue == value) {
        return type;
      }
    }
    return null;
  }
}
