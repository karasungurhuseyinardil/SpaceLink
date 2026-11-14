import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:spacelink_client/core/protocol/codec.dart';
import 'package:spacelink_client/core/protocol/messages.dart';
import 'package:spacelink_client/core/protocol_info.dart';

/// Round-trips every message in protocol-fixtures/messages.json. The C# host
/// runs the same fixtures (host/tests/SpaceLink.Core.Tests/MessageCodecTests.cs).
void main() {
  final fixtures = _loadFixtures();

  const clientId = '3f2a9c1e5b7d4a608e1f2c3b4d5e6f70';
  const hostId = '9d8c7b6a5f4e3d2c1b0a998877665544';
  const token = 'q1w2e3r4t5y6u7i8o9p0a1s2d3f4g5h6j7k8l9z0x1c';
  const mismatchText = 'Host uses protocol v2, client uses v3. Update SpaceLink on both devices to the same version.';

  final hellos = {
    'hello_android': const HelloMessage(
      protocolVersion: 2,
      clientId: clientId,
      clientName: 'Pixel 8',
      platform: 'android',
      screenWidth: 2400,
      screenHeight: 1080,
      codecs: ['h264'],
    ),
    'hello_unicode_name': const HelloMessage(
      protocolVersion: 2,
      clientId: clientId,
      clientName: 'Ardıl\'ın "Tablet" ✓ 🚀',
      platform: 'ios',
      screenWidth: 2732,
      screenHeight: 2048,
      codecs: ['h264'],
    ),
  };
  final acks = {
    'hello_ack_accepted': const HelloAckMessage(
      accepted: true,
      protocolVersion: 2,
      hostId: hostId,
      hostName: 'DESKTOP-ARDIL',
      reason: '',
      message: '',
    ),
    'hello_ack_version_mismatch': const HelloAckMessage(
      accepted: false,
      protocolVersion: 2,
      hostId: hostId,
      hostName: 'DESKTOP-ARDIL',
      reason: RejectReasons.versionMismatch,
      message: mismatchText,
    ),
  };
  final auths = {
    'auth_with_token': const AuthMessage(token: token),
    'auth_without_token': const AuthMessage(token: ''),
  };
  final authResults = {
    'auth_result_ok': const AuthResultMessage(status: AuthStatus.ok, token: '', attemptsLeft: 0, reason: ''),
    'auth_result_paired': const AuthResultMessage(status: AuthStatus.ok, token: token, attemptsLeft: 0, reason: ''),
    'auth_result_pairing_required': const AuthResultMessage(
      status: AuthStatus.pairingRequired,
      token: '',
      attemptsLeft: 5,
      reason: '',
    ),
    'auth_result_wrong_pin': const AuthResultMessage(
      status: AuthStatus.wrongPin,
      token: '',
      attemptsLeft: 3,
      reason: '',
    ),
    'auth_result_rejected': const AuthResultMessage(
      status: AuthStatus.rejected,
      token: '',
      attemptsLeft: 0,
      reason: PairingRejectReasons.tooManyAttempts,
    ),
  };
  final pingPayload = Uint8List.fromList([1, 0, 0, 0, 0, 0, 0, 0]);

  /// Decodes [name], checks its type and fields, and re-encodes it to the same bytes.
  void roundTrip<T>(
    String name,
    MessageType type,
    T expected,
    T Function(Uint8List) decode,
    Uint8List Function(T) encode,
    Map<String, Object?> Function(T) toJson,
  ) {
    final frame = MessageCodec.decodeFrame(fixtures[name]!);
    expect(frame.type, type);
    expect(toJson(decode(frame.payload)), toJson(expected));
    expect(MessageCodec.encodeFrame(type, encode(expected)), fixtures[name]);
  }

  const inputs = {
    'input_pointer_touch_down': InputEventMessage(
      kind: InputKinds.pointer,
      device: InputDevices.touch,
      action: InputActions.down,
      pointerId: 1,
      x: 32768,
      y: 16384,
      pressure: 512,
    ),
    'input_pointer_mouse_move': InputEventMessage(
      kind: InputKinds.pointer,
      device: InputDevices.mouse,
      action: InputActions.move,
      x: 65535,
      buttons: InputButtons.left,
    ),
    'input_wheel': InputEventMessage(kind: InputKinds.wheel, deltaY: -120),
    'input_key': InputEventMessage(kind: InputKinds.key, action: InputActions.down, code: 'KeyA'),
    'input_text_unicode': InputEventMessage(kind: InputKinds.text, text: 'ğ✓🚀'),
  };

  test('every fixture is covered by a test', () {
    expect(fixtures.keys.toSet(), {
      ...hellos.keys,
      ...acks.keys,
      ...auths.keys,
      ...authResults.keys,
      'pair_pin',
      'ping',
      'pong',
      'goodbye',
      'display_config',
      'video_frame_key',
      'video_frame_delta',
      'key_frame_request',
      ...inputs.keys,
      'input_permission',
      'cursor_position',
      'cursor_shape',
    });
  });

  for (final MapEntry(key: name, value: expected) in inputs.entries) {
    test('$name round-trips', () {
      roundTrip(
        name,
        MessageType.inputEvent,
        expected,
        MessageCodec.decodeInputEvent,
        MessageCodec.encodeInputEvent,
        (m) => m.toJson(),
      );
    });
  }

  test('input_permission round-trips', () {
    roundTrip(
      'input_permission',
      MessageType.inputPermission,
      const InputPermissionMessage(allowed: true),
      MessageCodec.decodeInputPermission,
      MessageCodec.encodeInputPermission,
      (m) => m.toJson(),
    );
  });

  test('cursor_position round-trips', () {
    roundTrip(
      'cursor_position',
      MessageType.cursorPosition,
      const CursorPositionMessage(x: 1000, y: 65535, visible: false),
      MessageCodec.decodeCursorPosition,
      MessageCodec.encodeCursorPosition,
      (m) => m.toJson(),
    );
  });

  test('cursor_shape round-trips', () {
    final frame = MessageCodec.decodeFrame(fixtures['cursor_shape']!);
    expect(frame.type, MessageType.cursorShape);
    final shape = MessageCodec.decodeCursorShape(frame.payload);
    expect([shape.width, shape.height, shape.hotspotX, shape.hotspotY, shape.displayWidth], [2, 1, 1, 0, 1920]);
    expect(shape.rgba, [255, 0, 0, 255, 0, 0, 0, 0]);
    expect(
      MessageCodec.encodeFrame(MessageType.cursorShape, MessageCodec.encodeCursorShape(shape)),
      fixtures['cursor_shape'],
    );
  });

  for (final size in [0, 9, 17]) {
    test('cursor shape payload of $size bytes is rejected', () {
      final payload = Uint8List(size);
      if (size >= 4) {
        payload[0] = 1;
        payload[2] = 1;
      }
      expect(() => MessageCodec.decodeCursorShape(payload), throwsA(isA<ProtocolException>()));
    });
  }

  for (final MapEntry(key: name, value: expected) in hellos.entries) {
    test('$name round-trips', () {
      roundTrip(
        name,
        MessageType.hello,
        expected,
        MessageCodec.decodeHello,
        MessageCodec.encodeHello,
        (m) => m.toJson(),
      );
    });
  }

  for (final MapEntry(key: name, value: expected) in acks.entries) {
    test('$name round-trips', () {
      roundTrip(
        name,
        MessageType.helloAck,
        expected,
        MessageCodec.decodeHelloAck,
        MessageCodec.encodeHelloAck,
        (m) => m.toJson(),
      );
    });
  }

  for (final MapEntry(key: name, value: expected) in auths.entries) {
    test('$name round-trips', () {
      roundTrip(name, MessageType.auth, expected, MessageCodec.decodeAuth, MessageCodec.encodeAuth, (m) => m.toJson());
    });
  }

  for (final MapEntry(key: name, value: expected) in authResults.entries) {
    test('$name round-trips', () {
      roundTrip(
        name,
        MessageType.authResult,
        expected,
        MessageCodec.decodeAuthResult,
        MessageCodec.encodeAuthResult,
        (m) => m.toJson(),
      );
    });
  }

  test('pair_pin round-trips', () {
    roundTrip(
      'pair_pin',
      MessageType.pairPin,
      const PairPinMessage(pin: '042917'),
      MessageCodec.decodePairPin,
      MessageCodec.encodePairPin,
      (m) => m.toJson(),
    );
  });

  for (final (name, type) in [('ping', MessageType.ping), ('pong', MessageType.pong)]) {
    test('$name round-trips', () {
      final frame = MessageCodec.decodeFrame(fixtures[name]!);

      expect(frame.type, type);
      MessageCodec.validatePingPayload(frame.payload);
      expect(frame.payload, pingPayload);
      expect(MessageCodec.encodeFrame(type, pingPayload), fixtures[name]);
    });
  }

  test('goodbye round-trips', () {
    roundTrip(
      'goodbye',
      MessageType.goodbye,
      const GoodbyeMessage(reason: 'user_disconnect'),
      MessageCodec.decodeGoodbye,
      MessageCodec.encodeGoodbye,
      (m) => m.toJson(),
    );
  });

  test('display_config round-trips', () {
    roundTrip(
      'display_config',
      MessageType.displayConfig,
      const DisplayConfigMessage(
        codec: 'h264',
        width: 1280,
        height: 720,
        framesPerSecond: 30,
        bitrateKbps: 6000,
        displayName: 'DISPLAY1',
      ),
      MessageCodec.decodeDisplayConfig,
      MessageCodec.encodeDisplayConfig,
      (m) => m.toJson(),
    );
  });

  for (final (name, isKey, time, hex) in [
    ('video_frame_key', true, 1234567, '0000000167 42c01f 0000000168ce3c80 000000016588 84'),
    ('video_frame_delta', false, 1267900, '00000001419a02'),
  ]) {
    test('$name round-trips', () {
      final accessUnit = _fromHex(hex.replaceAll(' ', ''));
      final frame = MessageCodec.decodeFrame(fixtures[name]!);
      final decoded = MessageCodec.decodeVideoFrame(frame.payload);

      expect(frame.type, MessageType.videoFrame);
      expect(decoded.isKeyFrame, isKey);
      expect(decoded.timestampMicroseconds, time);
      expect(decoded.data, accessUnit);
      final encoded = MessageCodec.encodeVideoFrame(
        VideoFrameMessage(isKeyFrame: isKey, timestampMicroseconds: time, data: accessUnit),
      );
      expect(MessageCodec.encodeFrame(MessageType.videoFrame, encoded), fixtures[name]);
    });
  }

  test('key_frame_request is an empty message', () {
    final frame = MessageCodec.decodeFrame(fixtures['key_frame_request']!);

    expect(frame.type, MessageType.keyFrameRequest);
    expect(frame.payload, isEmpty);
    expect(MessageCodec.encodeFrame(MessageType.keyFrameRequest, const []), fixtures['key_frame_request']);
  });

  test('video frame timestamps beyond 32 bits survive', () {
    const time = 0x1234567890; // about 21 hours
    final encoded = MessageCodec.encodeVideoFrame(
      VideoFrameMessage(isKeyFrame: false, timestampMicroseconds: time, data: Uint8List.fromList([1])),
    );
    expect(MessageCodec.decodeVideoFrame(encoded).timestampMicroseconds, time);
  });

  for (final size in [0, 9]) {
    test('video frame payload of $size bytes is rejected', () {
      expect(() => MessageCodec.decodeVideoFrame(Uint8List(size)), throwsA(isA<ProtocolException>()));
    });
  }

  test('empty message is rejected', () {
    expect(() => MessageCodec.decodeFrame(Uint8List(0)), throwsA(isA<ProtocolException>()));
  });

  test('unknown type decodes with null type for the receiver to ignore', () {
    final frame = MessageCodec.decodeFrame(Uint8List.fromList([200, 1, 2]));

    expect(frame.type, isNull);
    expect(frame.payload, [1, 2]);
  });

  test('unknown JSON fields are ignored', () {
    final payload = utf8.encode(
      '{"accepted":true,"protocolVersion":2,"hostId":"x","hostName":"h","reason":"","message":"","future":1}',
    );

    expect(MessageCodec.decodeHelloAck(payload).hostName, 'h');
  });

  for (final json in [
    'not json',
    'null',
    '{"accepted":true}',
    '{"accepted":"yes","protocolVersion":2,"hostId":"x","hostName":"h","reason":"","message":""}',
    '{"accepted":true,"protocolVersion":2,"hostId":"x","hostName":null,"reason":"","message":""}',
    '{"accepted":true,"protocolVersion":2,"hostName":"h","reason":"","message":""}',
  ]) {
    test('malformed HelloAck is rejected: $json', () {
      expect(() => MessageCodec.decodeHelloAck(utf8.encode(json)), throwsA(isA<ProtocolException>()));
    });
  }

  for (final json in ['{"status":"ok"}', '{"status":"ok","token":"","attemptsLeft":"0","reason":""}']) {
    test('malformed AuthResult is rejected: $json', () {
      expect(() => MessageCodec.decodeAuthResult(utf8.encode(json)), throwsA(isA<ProtocolException>()));
    });
  }

  for (final size in [0, 7, 9]) {
    test('ping payload of $size bytes is rejected', () {
      expect(() => MessageCodec.validatePingPayload(Uint8List(size)), throwsA(isA<ProtocolException>()));
    });
  }

  test('fixtures are for this protocol version', () {
    final json = jsonDecode(File('../protocol-fixtures/messages.json').readAsStringSync()) as Map<String, Object?>;
    expect(json['protocolVersion'], ProtocolInfo.version);
  });
}

Map<String, Uint8List> _loadFixtures() {
  // `flutter test` runs with the package root (client/) as working directory.
  final file = File('../protocol-fixtures/messages.json');
  final json = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
  return {
    for (final message in (json['messages']! as List).cast<Map<String, Object?>>())
      message['name']! as String: _fromHex(message['hex']! as String),
  };
}

Uint8List _fromHex(String hex) =>
    Uint8List.fromList([for (var i = 0; i < hex.length; i += 2) int.parse(hex.substring(i, i + 2), radix: 16)]);
