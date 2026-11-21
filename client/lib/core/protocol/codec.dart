import 'dart:convert';
import 'dart:typed_data';

import '../protocol_info.dart';
import 'messages.dart';

/// Encodes and decodes the message envelope and control payloads described in
/// docs/PROTOCOL.md. The C# counterpart is
/// host/src/SpaceLink.Protocol/MessageCodec.cs.
abstract final class MessageCodec {
  /// Largest accepted message (envelope included).
  static const int maxMessageSize = 16 * 1024 * 1024;

  /// Exact payload size of Ping and Pong.
  static const int pingPayloadSize = 8;

  /// Builds one wire message: type byte followed by the payload.
  static Uint8List encodeFrame(MessageType type, List<int> payload) {
    if (payload.length + 1 > maxMessageSize) {
      throw ProtocolException('Message of ${payload.length + 1} bytes exceeds the $maxMessageSize byte limit.');
    }
    return Uint8List(payload.length + 1)
      ..[0] = type.wireValue
      ..setRange(1, payload.length + 1, payload);
  }

  /// Splits one wire message into type and payload. [Frame.type] is null for
  /// a type this version does not know; receivers ignore those.
  static Frame decodeFrame(Uint8List bytes) {
    if (bytes.isEmpty) {
      throw const ProtocolException('Empty message: the type byte is missing.');
    }
    if (bytes.length > maxMessageSize) {
      throw ProtocolException('Message of ${bytes.length} bytes exceeds the $maxMessageSize byte limit.');
    }
    return Frame(MessageType.fromWire(bytes[0]), Uint8List.sublistView(bytes, 1));
  }

  static Uint8List encodeHello(HelloMessage message) => _encodeJson(message.toJson());

  static HelloMessage decodeHello(Uint8List payload) => HelloMessage.fromJson(_decodeJson(payload, 'Hello'));

  static Uint8List encodeHelloAck(HelloAckMessage message) => _encodeJson(message.toJson());

  static HelloAckMessage decodeHelloAck(Uint8List payload) =>
      HelloAckMessage.fromJson(_decodeJson(payload, 'HelloAck'));

  static Uint8List encodeAuth(AuthMessage message) => _encodeJson(message.toJson());

  static AuthMessage decodeAuth(Uint8List payload) => AuthMessage.fromJson(_decodeJson(payload, 'Auth'));

  static Uint8List encodeAuthResult(AuthResultMessage message) => _encodeJson(message.toJson());

  static AuthResultMessage decodeAuthResult(Uint8List payload) =>
      AuthResultMessage.fromJson(_decodeJson(payload, 'AuthResult'));

  static Uint8List encodePairPin(PairPinMessage message) => _encodeJson(message.toJson());

  static PairPinMessage decodePairPin(Uint8List payload) => PairPinMessage.fromJson(_decodeJson(payload, 'PairPin'));

  static Uint8List encodeDisplayConfig(DisplayConfigMessage message) => _encodeJson(message.toJson());

  static DisplayConfigMessage decodeDisplayConfig(Uint8List payload) =>
      DisplayConfigMessage.fromJson(_decodeJson(payload, 'DisplayConfig'));

  /// Size of the VideoFrame header before the access unit.
  static const int videoFrameHeaderSize = 9;

  /// VideoFrame payload: flags, int64 LE microseconds, access unit.
  static Uint8List encodeVideoFrame(VideoFrameMessage message) {
    final payload = Uint8List(videoFrameHeaderSize + message.data.length);
    final header = ByteData.sublistView(payload);
    header.setUint8(0, message.isKeyFrame ? 1 : 0);
    // Two 32-bit halves: JavaScript (web builds) has no 64-bit integer access.
    header.setUint32(1, message.timestampMicroseconds & 0xFFFFFFFF, Endian.little);
    header.setUint32(5, (message.timestampMicroseconds ~/ 0x100000000) & 0xFFFFFFFF, Endian.little);
    payload.setRange(videoFrameHeaderSize, payload.length, message.data);
    return payload;
  }

  static VideoFrameMessage decodeVideoFrame(Uint8List payload) {
    if (payload.length <= videoFrameHeaderSize) {
      throw ProtocolException(
        'VideoFrame payload must be longer than its $videoFrameHeaderSize-byte header, got ${payload.length}.',
      );
    }
    final header = ByteData.sublistView(payload);
    final low = header.getUint32(1, Endian.little);
    final high = header.getUint32(5, Endian.little);
    return VideoFrameMessage(
      isKeyFrame: header.getUint8(0) & 1 != 0,
      timestampMicroseconds: high * 0x100000000 + low,
      data: Uint8List.sublistView(payload, videoFrameHeaderSize),
    );
  }

  static Uint8List encodeInputEvent(InputEventMessage message) => _encodeJson(message.toJson());

  static InputEventMessage decodeInputEvent(Uint8List payload) =>
      InputEventMessage.fromJson(_decodeJson(payload, 'InputEvent'));

  static Uint8List encodeInputPermission(InputPermissionMessage message) => _encodeJson(message.toJson());

  static InputPermissionMessage decodeInputPermission(Uint8List payload) =>
      InputPermissionMessage.fromJson(_decodeJson(payload, 'InputPermission'));

  static Uint8List encodeCursorPosition(CursorPositionMessage message) => _encodeJson(message.toJson());

  static Uint8List encodeClientDisplay(ClientDisplayMessage message) => _encodeJson(message.toJson());

  static ClientDisplayMessage decodeClientDisplay(Uint8List payload) =>
      ClientDisplayMessage.fromJson(_decodeJson(payload, 'ClientDisplay'));

  static CursorPositionMessage decodeCursorPosition(Uint8List payload) =>
      CursorPositionMessage.fromJson(_decodeJson(payload, 'CursorPosition'));

  /// Size of the CursorShape header before the pixels.
  static const int cursorShapeHeaderSize = 10;

  /// Largest cursor side accepted.
  static const int maxCursorSize = 256;

  static Uint8List encodeCursorShape(CursorShapeMessage message) {
    if (message.rgba.length != message.width * message.height * 4) {
      throw const ProtocolException('Cursor pixels do not match its size.');
    }
    final payload = Uint8List(cursorShapeHeaderSize + message.rgba.length);
    ByteData.sublistView(payload)
      ..setUint16(0, message.width, Endian.little)
      ..setUint16(2, message.height, Endian.little)
      ..setUint16(4, message.hotspotX, Endian.little)
      ..setUint16(6, message.hotspotY, Endian.little)
      ..setUint16(8, message.displayWidth, Endian.little);
    payload.setRange(cursorShapeHeaderSize, payload.length, message.rgba);
    return payload;
  }

  static CursorShapeMessage decodeCursorShape(Uint8List payload) {
    if (payload.length < cursorShapeHeaderSize) {
      throw ProtocolException('CursorShape payload is shorter than its $cursorShapeHeaderSize-byte header.');
    }
    final header = ByteData.sublistView(payload, 0, cursorShapeHeaderSize);
    final width = header.getUint16(0, Endian.little);
    final height = header.getUint16(2, Endian.little);
    if (width < 1 ||
        width > maxCursorSize ||
        height < 1 ||
        height > maxCursorSize ||
        payload.length != cursorShapeHeaderSize + width * height * 4) {
      throw ProtocolException('CursorShape of ${width}x$height does not match its ${payload.length}-byte payload.');
    }
    return CursorShapeMessage(
      width: width,
      height: height,
      hotspotX: header.getUint16(4, Endian.little),
      hotspotY: header.getUint16(6, Endian.little),
      displayWidth: header.getUint16(8, Endian.little),
      rgba: Uint8List.sublistView(payload, cursorShapeHeaderSize),
    );
  }

  static Uint8List encodeGoodbye(GoodbyeMessage message) => _encodeJson(message.toJson());

  static GoodbyeMessage decodeGoodbye(Uint8List payload) => GoodbyeMessage.fromJson(_decodeJson(payload, 'Goodbye'));

  /// Checks a Ping or Pong payload: exactly 8 opaque bytes.
  static void validatePingPayload(Uint8List payload) {
    if (payload.length != pingPayloadSize) {
      throw ProtocolException('Ping/Pong payload must be $pingPayloadSize bytes, got ${payload.length}.');
    }
  }

  static Uint8List _encodeJson(Map<String, Object?> json) => utf8.encode(jsonEncode(json));

  static Map<String, Object?> _decodeJson(Uint8List payload, String name) {
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(payload));
    } on FormatException catch (e) {
      throw ProtocolException('Malformed $name payload: ${e.message}');
    }
    if (decoded is Map<String, Object?>) {
      return decoded;
    }
    throw ProtocolException('$name payload is not a JSON object.');
  }
}

/// One decoded wire message.
class Frame {
  const Frame(this.type, this.payload);

  /// Null when the type byte is not a known [MessageType].
  final MessageType? type;
  final Uint8List payload;
}
