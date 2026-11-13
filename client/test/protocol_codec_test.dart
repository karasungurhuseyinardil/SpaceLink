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

  const mismatchText =
      'Host uses protocol v1, client uses v2. Update SpaceLink on both devices to the same version.';
  const hellos = {
    'hello_android': HelloMessage(
      protocolVersion: 1,
      clientName: 'Pixel 8',
      platform: 'android',
      screenWidth: 2400,
      screenHeight: 1080,
      codecs: ['h264'],
    ),
    'hello_unicode_name': HelloMessage(
      protocolVersion: 1,
      clientName: 'Ardıl\'ın "Tablet" ✓ 🚀',
      platform: 'ios',
      screenWidth: 2732,
      screenHeight: 2048,
      codecs: ['h264'],
    ),
  };
  const acks = {
    'hello_ack_accepted': HelloAckMessage(
      accepted: true,
      protocolVersion: 1,
      hostName: 'DESKTOP-ARDIL',
      reason: '',
      message: '',
    ),
    'hello_ack_version_mismatch': HelloAckMessage(
      accepted: false,
      protocolVersion: 1,
      hostName: 'DESKTOP-ARDIL',
      reason: RejectReasons.versionMismatch,
      message: mismatchText,
    ),
  };
  final pingPayload = Uint8List.fromList([1, 0, 0, 0, 0, 0, 0, 0]);

  test('every fixture is covered by a test', () {
    expect(fixtures.keys.toSet(), {
      ...hellos.keys,
      ...acks.keys,
      'ping',
      'pong',
      'goodbye',
    });
  });

  for (final MapEntry(key: name, value: expected) in hellos.entries) {
    test('$name round-trips', () {
      final frame = MessageCodec.decodeFrame(fixtures[name]!);
      final decoded = MessageCodec.decodeHello(frame.payload);

      expect(frame.type, MessageType.hello);
      expect(decoded.toJson(), expected.toJson());
      expect(
        MessageCodec.encodeFrame(
          MessageType.hello,
          MessageCodec.encodeHello(expected),
        ),
        fixtures[name],
      );
    });
  }

  for (final MapEntry(key: name, value: expected) in acks.entries) {
    test('$name round-trips', () {
      final frame = MessageCodec.decodeFrame(fixtures[name]!);
      final decoded = MessageCodec.decodeHelloAck(frame.payload);

      expect(frame.type, MessageType.helloAck);
      expect(decoded.toJson(), expected.toJson());
      expect(
        MessageCodec.encodeFrame(
          MessageType.helloAck,
          MessageCodec.encodeHelloAck(expected),
        ),
        fixtures[name],
      );
    });
  }

  for (final (name, type) in [
    ('ping', MessageType.ping),
    ('pong', MessageType.pong),
  ]) {
    test('$name round-trips', () {
      final frame = MessageCodec.decodeFrame(fixtures[name]!);

      expect(frame.type, type);
      MessageCodec.validatePingPayload(frame.payload);
      expect(frame.payload, pingPayload);
      expect(MessageCodec.encodeFrame(type, pingPayload), fixtures[name]);
    });
  }

  test('goodbye round-trips', () {
    const expected = GoodbyeMessage(reason: 'user_disconnect');
    final frame = MessageCodec.decodeFrame(fixtures['goodbye']!);

    expect(frame.type, MessageType.goodbye);
    expect(MessageCodec.decodeGoodbye(frame.payload).reason, expected.reason);
    expect(
      MessageCodec.encodeFrame(
        MessageType.goodbye,
        MessageCodec.encodeGoodbye(expected),
      ),
      fixtures['goodbye'],
    );
  });

  test('empty message is rejected', () {
    expect(
      () => MessageCodec.decodeFrame(Uint8List(0)),
      throwsA(isA<ProtocolException>()),
    );
  });

  test('unknown type decodes with null type for the receiver to ignore', () {
    final frame = MessageCodec.decodeFrame(Uint8List.fromList([200, 1, 2]));

    expect(frame.type, isNull);
    expect(frame.payload, [1, 2]);
  });

  test('unknown JSON fields are ignored', () {
    final payload = utf8.encode(
      '{"accepted":true,"protocolVersion":1,"hostName":"h","reason":"","message":"","future":1}',
    );

    expect(MessageCodec.decodeHelloAck(payload).hostName, 'h');
  });

  for (final json in [
    'not json',
    'null',
    '{"accepted":true}',
    '{"accepted":"yes","protocolVersion":1,"hostName":"h","reason":"","message":""}',
    '{"accepted":true,"protocolVersion":1,"hostName":null,"reason":"","message":""}',
  ]) {
    test('malformed HelloAck is rejected: $json', () {
      expect(
        () => MessageCodec.decodeHelloAck(utf8.encode(json)),
        throwsA(isA<ProtocolException>()),
      );
    });
  }

  for (final size in [0, 7, 9]) {
    test('ping payload of $size bytes is rejected', () {
      expect(
        () => MessageCodec.validatePingPayload(Uint8List(size)),
        throwsA(isA<ProtocolException>()),
      );
    });
  }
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

Uint8List _fromHex(String hex) => Uint8List.fromList([
  for (var i = 0; i < hex.length; i += 2)
    int.parse(hex.substring(i, i + 2), radix: 16),
]);
