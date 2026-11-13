import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:spacelink_client/core/discovery/host_discovery.dart';
import 'package:spacelink_client/core/protocol/codec.dart';
import 'package:spacelink_client/core/protocol/messages.dart';
import 'package:spacelink_client/core/protocol_info.dart';
import 'package:spacelink_client/core/session/host_connection.dart';

/// Runs the real [HostConnection] over loopback against a scripted WebSocket
/// peer. The real C# host is exercised by client/tool/probe.dart.
void main() {
  const hello = HelloMessage(
    protocolVersion: ProtocolInfo.version,
    clientName: 'Test client',
    platform: 'windows',
    screenWidth: 1920,
    screenHeight: 1080,
    codecs: ['h264'],
  );
  const accepted = HelloAckMessage(
    accepted: true,
    protocolVersion: ProtocolInfo.version,
    hostName: 'Test Host',
    reason: '',
    message: '',
  );
  const fast = Duration(milliseconds: 50);

  late _Peer peer;
  setUp(() async => peer = await _Peer.start());
  tearDown(() => peer.stop());

  test('sends Hello and connects when the host accepts', () async {
    peer.onMessage = (socket, frame) {
      if (frame.type == MessageType.hello) {
        peer.receivedHello = MessageCodec.decodeHello(frame.payload);
        socket.sendAck(accepted);
      }
    };

    final connection = await HostConnection.connect(peer.uri, hello);

    expect(connection.hostName, 'Test Host');
    expect(peer.receivedHello!.toJson(), hello.toJson());
    await connection.close();
  });

  test('reports the host message on version mismatch', () async {
    const text = 'Host uses protocol v2, client uses v1. Update SpaceLink.';
    peer.onMessage = (socket, frame) {
      socket.sendAck(
        const HelloAckMessage(
          accepted: false,
          protocolVersion: 2,
          hostName: 'Test Host',
          reason: RejectReasons.versionMismatch,
          message: text,
        ),
      );
      socket.close();
    };

    await expectLater(
      HostConnection.connect(peer.uri, hello),
      throwsA(
        isA<ConnectionRejectedException>()
            .having((e) => e.reason, 'reason', RejectReasons.versionMismatch)
            .having((e) => e.message, 'message', text)
            .having((e) => e.hostProtocolVersion, 'hostProtocolVersion', 2),
      ),
    );
  });

  test('measures latency from its own Ping', () async {
    peer.onMessage = (socket, frame) {
      if (frame.type == MessageType.hello) {
        socket.sendAck(accepted);
      } else if (frame.type == MessageType.ping) {
        socket.add(MessageCodec.encodeFrame(MessageType.pong, frame.payload));
      }
    };

    final connection = await HostConnection.connect(
      peer.uri,
      hello,
      pingInterval: fast,
    );
    final latencies = await connection.latency.take(2).toList();

    expect(latencies, everyElement(lessThan(const Duration(seconds: 5))));
    await connection.close();
  });

  test('answers a host Ping with the same payload', () async {
    final pong = Completer<Uint8List>();
    final payload = [9, 8, 7, 6, 5, 4, 3, 2];
    peer.onMessage = (socket, frame) {
      if (frame.type == MessageType.hello) {
        socket.sendAck(accepted);
        socket.add(MessageCodec.encodeFrame(MessageType.ping, payload));
      } else if (frame.type == MessageType.pong && !pong.isCompleted) {
        pong.complete(frame.payload);
      }
    };

    final connection = await HostConnection.connect(peer.uri, hello);

    expect(await pong.future, payload);
    await connection.close();
  });

  test('says Goodbye on close', () async {
    final goodbye = Completer<GoodbyeMessage>();
    peer.onMessage = (socket, frame) {
      if (frame.type == MessageType.hello) {
        socket.sendAck(accepted);
      } else if (frame.type == MessageType.goodbye) {
        goodbye.complete(MessageCodec.decodeGoodbye(frame.payload));
      }
    };

    final connection = await HostConnection.connect(peer.uri, hello);
    await connection.close();

    expect((await goodbye.future).reason, 'user_disconnect');
    expect(await connection.closed, SessionEnd.userDisconnected);
  });

  test('reports when the host closes the connection', () async {
    peer.onMessage = (socket, frame) {
      if (frame.type == MessageType.hello) {
        socket.sendAck(accepted);
        Timer(fast, socket.close);
      }
    };

    final connection = await HostConnection.connect(peer.uri, hello);

    expect(await connection.closed, SessionEnd.hostClosed);
  });

  test('reports when the host says Goodbye', () async {
    peer.onMessage = (socket, frame) {
      if (frame.type == MessageType.hello) {
        socket.sendAck(accepted);
        socket.add(
          MessageCodec.encodeFrame(
            MessageType.goodbye,
            MessageCodec.encodeGoodbye(
              const GoodbyeMessage(reason: 'host_disconnect'),
            ),
          ),
        );
      }
    };

    final connection = await HostConnection.connect(peer.uri, hello);

    expect(await connection.closed, SessionEnd.hostEnded);
  });

  test('fails as "not SpaceLink" when the peer answers with something else', () async {
    peer.onMessage = (socket, frame) =>
        socket.add(MessageCodec.encodeFrame(MessageType.ping, List.filled(8, 0)));

    await expectLater(
      HostConnection.connect(peer.uri, hello),
      throwsA(
        isA<ConnectionFailedException>().having(
          (e) => e.kind,
          'kind',
          ConnectionFailure.notSpaceLink,
        ),
      ),
    );
  });

  test('ignores unknown message types', () async {
    peer.onMessage = (socket, frame) {
      if (frame.type == MessageType.hello) {
        socket.sendAck(accepted);
        socket.add(Uint8List.fromList([200, 1, 2, 3]));
      } else if (frame.type == MessageType.ping) {
        socket.add(MessageCodec.encodeFrame(MessageType.pong, frame.payload));
      }
    };

    final connection = await HostConnection.connect(peer.uri, hello);

    await connection.latency.first;
    await connection.close();
  });

  test('fails with a clear message when the host never answers', () async {
    peer.onMessage = (_, _) {};

    await expectLater(
      HostConnection.connect(peer.uri, hello, handshakeTimeout: fast),
      throwsA(
        isA<ConnectionFailedException>()
            .having((e) => e.kind, 'kind', ConnectionFailure.timeout)
            .having((e) => e.message, 'message', contains('127.0.0.1')),
      ),
    );
  });

  test('fails with a clear message when nothing is listening', () async {
    final uri = peer.uri;
    await peer.stop();

    await expectLater(
      HostConnection.connect(uri, hello),
      throwsA(
        isA<ConnectionFailedException>()
            .having((e) => e.kind, 'kind', ConnectionFailure.unreachable)
            .having((e) => e.message, 'message', contains('127.0.0.1')),
      ),
    );
  });

  group('parseHostAddress', () {
    test('accepts host, host:port, IPv6 and ws:// forms', () {
      expect(
        parseHostAddress(' 192.168.1.20 ').toString(),
        'ws://192.168.1.20:47800/',
      );
      expect(
        parseHostAddress('desktop.local:5000').toString(),
        'ws://desktop.local:5000/',
      );
      expect(parseHostAddress('[fe80::1]:5000').toString(), 'ws://[fe80::1]:5000/');
      expect(parseHostAddress('ws://10.0.0.2').toString(), 'ws://10.0.0.2:47800/');
    });

    test('rejects unusable input', () {
      expect(parseHostAddress(''), isNull);
      expect(parseHostAddress('two words'), isNull);
      expect(parseHostAddress('http://10.0.0.2'), isNull);
    });
  });
}

extension on WebSocket {
  void sendAck(HelloAckMessage ack) => add(
    MessageCodec.encodeFrame(
      MessageType.helloAck,
      MessageCodec.encodeHelloAck(ack),
    ),
  );
}

/// Scripted WebSocket server on a loopback port.
class _Peer {
  _Peer._(this._server);

  final HttpServer _server;
  final _sockets = <WebSocket>[];
  void Function(WebSocket socket, Frame frame) onMessage = (_, _) {};
  HelloMessage? receivedHello;

  Uri get uri => Uri.parse('ws://127.0.0.1:${_server.port}/');

  static Future<_Peer> start() async {
    final peer = _Peer._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    peer._server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      peer._sockets.add(socket);
      socket.listen(
        (message) => peer.onMessage(
          socket,
          MessageCodec.decodeFrame(Uint8List.fromList(message as List<int>)),
        ),
      );
    });
    return peer;
  }

  Future<void> stop() async {
    for (final socket in _sockets) {
      unawaited(socket.close());
    }
    await _server.close(force: true);
  }
}
