import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:spacelink_client/core/discovery/host_discovery.dart';
import 'package:spacelink_client/core/protocol/codec.dart';
import 'package:spacelink_client/core/protocol/messages.dart';
import 'package:spacelink_client/core/protocol_info.dart';
import 'package:spacelink_client/core/session/credentials.dart';
import 'package:spacelink_client/core/session/host_channel.dart';
import 'package:spacelink_client/core/session/host_connection.dart';

/// Runs the real [HostConnection] over loopback against a scripted WebSocket
/// peer. The real C# host is exercised by client/tool/probe.dart.
void main() {
  const hostId = 'host-1';
  const hello = HelloMessage(
    protocolVersion: ProtocolInfo.version,
    clientId: 'client-1',
    clientName: 'Test client',
    platform: 'windows',
    screenWidth: 1920,
    screenHeight: 1080,
    codecs: ['h264'],
  );
  const accepted = HelloAckMessage(
    accepted: true,
    protocolVersion: ProtocolInfo.version,
    hostId: hostId,
    hostName: 'Test Host',
    reason: '',
    message: '',
  );
  const ok = AuthResultMessage(status: AuthStatus.ok, token: '', attemptsLeft: 0, reason: '');
  const pairingRequired = AuthResultMessage(status: AuthStatus.pairingRequired, token: '', attemptsLeft: 5, reason: '');
  const fast = Duration(milliseconds: 50);

  late _Peer peer;
  late MemoryCredentialStore credentials;
  setUp(() async {
    peer = await _Peer.start();
    credentials = MemoryCredentialStore(clientId: 'client-1');
  });
  tearDown(() => peer.stop());

  Future<HostConnection> connect({
    PairingHandler? onPairing,
    Duration handshakeTimeout = const Duration(seconds: 5),
    Duration pingInterval = const Duration(seconds: 2),
    String? presentedCertificate,
    bool rejectCertificate = false,
  }) => HostConnection.connect(
    peer.uri,
    hello,
    credentials: credentials,
    onPairing: onPairing ?? (_) => fail('unexpected pairing'),
    handshakeTimeout: handshakeTimeout,
    pingInterval: pingInterval,
    // The loopback peer is plain ws; this stands in for what TLS would report.
    open: (uri, {expectedCertificate}) => openPlainChannel(uri)
      ..certificate = presentedCertificate
      ..rejectedCertificate = rejectCertificate,
  );

  /// Answers Hello and Auth like a host that trusts every client.
  void acceptEveryone({void Function(WebSocket socket, Frame frame)? then}) {
    peer.onMessage = (socket, frame) {
      switch (frame.type) {
        case MessageType.hello:
          peer.receivedHello = MessageCodec.decodeHello(frame.payload);
          socket.sendAck(accepted);
        case MessageType.auth:
          peer.receivedAuth = MessageCodec.decodeAuth(frame.payload);
          socket.sendAuthResult(ok);
        default:
          then?.call(socket, frame);
      }
    };
  }

  group('handshake and session', () {
    test('sends Hello with the client id and opens the session', () async {
      acceptEveryone();

      final connection = await connect();

      expect(connection.hostName, 'Test Host');
      expect(peer.receivedHello!.toJson(), hello.toJson());
      await connection.close();
    });

    test('reports the host message on version mismatch', () async {
      const text = 'Host uses protocol v3, client uses v2. Update SpaceLink.';
      peer.onMessage = (socket, frame) {
        socket.sendAck(
          const HelloAckMessage(
            accepted: false,
            protocolVersion: 3,
            hostId: hostId,
            hostName: 'Test Host',
            reason: RejectReasons.versionMismatch,
            message: text,
          ),
        );
        socket.close();
      };

      await expectLater(
        connect(),
        throwsA(
          isA<ConnectionRejectedException>()
              .having((e) => e.reason, 'reason', RejectReasons.versionMismatch)
              .having((e) => e.message, 'message', text)
              .having((e) => e.hostProtocolVersion, 'hostProtocolVersion', 3),
        ),
      );
    });

    test('measures latency from its own Ping', () async {
      acceptEveryone(
        then: (socket, frame) {
          if (frame.type == MessageType.ping) {
            socket.add(MessageCodec.encodeFrame(MessageType.pong, frame.payload));
          }
        },
      );

      final connection = await connect(pingInterval: fast);
      final latencies = await connection.latency.take(2).toList();

      expect(latencies, everyElement(lessThan(const Duration(seconds: 5))));
      await connection.close();
    });

    test('answers a host Ping with the same payload', () async {
      final pong = Completer<Uint8List>();
      final payload = [9, 8, 7, 6, 5, 4, 3, 2];
      peer.onMessage = (socket, frame) {
        switch (frame.type) {
          case MessageType.hello:
            socket.sendAck(accepted);
          case MessageType.auth:
            socket.sendAuthResult(ok);
            socket.add(MessageCodec.encodeFrame(MessageType.ping, payload));
          case MessageType.pong when !pong.isCompleted:
            pong.complete(frame.payload);
          default:
            break;
        }
      };

      final connection = await connect();

      expect(await pong.future, payload);
      await connection.close();
    });

    test('says Goodbye on close', () async {
      final goodbye = Completer<GoodbyeMessage>();
      acceptEveryone(
        then: (socket, frame) {
          if (frame.type == MessageType.goodbye) {
            goodbye.complete(MessageCodec.decodeGoodbye(frame.payload));
          }
        },
      );

      final connection = await connect();
      await connection.close();

      expect((await goodbye.future).reason, 'user_disconnect');
      expect(await connection.closed, SessionEnd.userDisconnected);
    });

    test('reports when the host closes the connection', () async {
      peer.onMessage = (socket, frame) {
        switch (frame.type) {
          case MessageType.hello:
            socket.sendAck(accepted);
          case MessageType.auth:
            socket.sendAuthResult(ok);
            Timer(fast, socket.close);
          default:
            break;
        }
      };

      final connection = await connect();

      expect(await connection.closed, SessionEnd.hostClosed);
    });

    test('reports when the host says Goodbye', () async {
      peer.onMessage = (socket, frame) {
        switch (frame.type) {
          case MessageType.hello:
            socket.sendAck(accepted);
          case MessageType.auth:
            socket.sendAuthResult(ok);
            socket.add(
              MessageCodec.encodeFrame(
                MessageType.goodbye,
                MessageCodec.encodeGoodbye(const GoodbyeMessage(reason: 'host_disconnect')),
              ),
            );
          default:
            break;
        }
      };

      final connection = await connect();

      expect(await connection.closed, SessionEnd.hostEnded);
    });

    test('asks for a screenshot; an empty answer means none', () async {
      var empty = false;
      acceptEveryone(
        then: (socket, frame) {
          if (frame.type == MessageType.screenshotRequest) {
            socket.add(MessageCodec.encodeFrame(MessageType.screenshot, empty ? const [] : const [137, 80, 78, 71]));
          }
        },
      );
      final connection = await connect();

      expect(await connection.requestScreenshot(), [137, 80, 78, 71]);
      empty = true;
      expect(await connection.requestScreenshot(), isNull);
      await connection.close();
    });

    test('ignores unknown message types', () async {
      peer.onMessage = (socket, frame) {
        switch (frame.type) {
          case MessageType.hello:
            socket.sendAck(accepted);
          case MessageType.auth:
            socket.sendAuthResult(ok);
            socket.add(Uint8List.fromList([200, 1, 2, 3]));
          case MessageType.ping:
            socket.add(MessageCodec.encodeFrame(MessageType.pong, frame.payload));
          default:
            break;
        }
      };

      final connection = await connect();

      await connection.latency.first;
      await connection.close();
    });

    test('fails as "not SpaceLink" when the peer answers with something else', () async {
      peer.onMessage = (socket, frame) => socket.add(MessageCodec.encodeFrame(MessageType.ping, List.filled(8, 0)));

      await expectLater(
        connect(),
        throwsA(isA<ConnectionFailedException>().having((e) => e.kind, 'kind', ConnectionFailure.notSpaceLink)),
      );
    });

    test('fails with a clear message when the host never answers', () async {
      peer.onMessage = (_, _) {};

      await expectLater(
        connect(handshakeTimeout: fast),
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
        HostConnection.connect(uri, hello, credentials: credentials, onPairing: (_) {}),
        throwsA(
          isA<ConnectionFailedException>()
              .having((e) => e.kind, 'kind', ConnectionFailure.unreachable)
              .having((e) => e.message, 'message', contains('127.0.0.1')),
        ),
      );
    });
  });

  group('authentication and pairing', () {
    test('sends the stored token for this host', () async {
      await credentials.saveToken(hostId, 'stored-token');
      acceptEveryone();

      final connection = await connect();

      expect(peer.receivedAuth!.token, 'stored-token');
      await connection.close();
    });

    test('sends an empty token when not paired with this host', () async {
      await credentials.saveToken('another-host', 'other-token');
      acceptEveryone();

      final connection = await connect();

      expect(peer.receivedAuth!.token, '');
      await connection.close();
    });

    test('pairs with a PIN: wrong one counts down, right one stores the token', () async {
      peer.onMessage = (socket, frame) {
        switch (frame.type) {
          case MessageType.hello:
            socket.sendAck(accepted);
          case MessageType.auth:
            socket.sendAuthResult(pairingRequired);
          case MessageType.pairPin:
            final pin = MessageCodec.decodePairPin(frame.payload).pin;
            socket.sendAuthResult(
              pin == '424242'
                  ? const AuthResultMessage(status: AuthStatus.ok, token: 'new-token', attemptsLeft: 0, reason: '')
                  : const AuthResultMessage(status: AuthStatus.wrongPin, token: '', attemptsLeft: 4, reason: ''),
            );
          default:
            break;
        }
      };
      final answers = <int?>[];

      final connection = await connect(
        onPairing: (prompt) async {
          expect(prompt.hostName, 'Test Host');
          expect(prompt.attemptsLeft, 5);
          answers.add(await prompt.submitPin('000000'));
          answers.add(await prompt.submitPin('424242'));
        },
      );

      expect(answers, [4, null]);
      expect(credentials.tokenFor(hostId), 'new-token');
      await connection.close();
    });

    test('pairs when the host user approves, without a PIN', () async {
      peer.onMessage = (socket, frame) {
        switch (frame.type) {
          case MessageType.hello:
            socket.sendAck(accepted);
          case MessageType.auth:
            socket.sendAuthResult(pairingRequired);
            Timer(
              fast,
              () => socket.sendAuthResult(
                const AuthResultMessage(status: AuthStatus.ok, token: 'approved-token', attemptsLeft: 0, reason: ''),
              ),
            );
          default:
            break;
        }
      };
      var prompted = false;

      final connection = await connect(onPairing: (_) => prompted = true);

      expect(prompted, isTrue);
      expect(credentials.tokenFor(hostId), 'approved-token');
      await connection.close();
    });

    test('reports the reason when pairing is turned down', () async {
      peer.onMessage = (socket, frame) {
        switch (frame.type) {
          case MessageType.hello:
            socket.sendAck(accepted);
          case MessageType.auth:
            socket.sendAuthResult(pairingRequired);
          case MessageType.pairPin:
            socket.sendAuthResult(
              const AuthResultMessage(
                status: AuthStatus.rejected,
                token: '',
                attemptsLeft: 0,
                reason: PairingRejectReasons.tooManyAttempts,
              ),
            );
            socket.close();
          default:
            break;
        }
      };
      int? answer = -1;

      await expectLater(
        connect(onPairing: (prompt) async => answer = await prompt.submitPin('000000')),
        throwsA(
          isA<ConnectionRejectedException>().having((e) => e.reason, 'reason', PairingRejectReasons.tooManyAttempts),
        ),
      );
      await pumpEventQueue();
      expect(answer, isNull);
      expect(credentials.tokenFor(hostId), isNull);
    });

    test('a paired device waits for the host user and keeps its token either way', () async {
      await credentials.saveToken(hostId, 'stored-token');
      var reject = false;
      peer.onMessage = (socket, frame) {
        switch (frame.type) {
          case MessageType.hello:
            socket.sendAck(accepted);
          case MessageType.auth:
            socket.sendAuthResult(
              const AuthResultMessage(status: AuthStatus.approvalRequired, token: '', attemptsLeft: 0, reason: ''),
            );
            Timer(
              fast,
              () => socket.sendAuthResult(
                reject
                    ? const AuthResultMessage(
                        status: AuthStatus.rejected,
                        token: '',
                        attemptsLeft: 0,
                        reason: PairingRejectReasons.hostRejected,
                      )
                    : ok,
              ),
            );
          default:
            break;
        }
      };
      final prompts = <PairingPrompt>[];

      final connection = await connect(onPairing: prompts.add);
      expect(prompts.single.approvalOnly, isTrue);
      expect(credentials.tokenFor(hostId), 'stored-token');
      await connection.close();

      reject = true;
      await expectLater(
        connect(onPairing: prompts.add),
        throwsA(
          isA<ConnectionRejectedException>().having((e) => e.reason, 'reason', PairingRejectReasons.hostRejected),
        ),
      );
      expect(credentials.tokenFor(hostId), 'stored-token');
    });

    test('drops a token the host no longer accepts, and can be cancelled', () async {
      await credentials.saveToken(hostId, 'forgotten-token');
      final goodbye = Completer<void>();
      peer.onMessage = (socket, frame) {
        switch (frame.type) {
          case MessageType.hello:
            socket.sendAck(accepted);
          case MessageType.auth:
            socket.sendAuthResult(pairingRequired);
          case MessageType.goodbye:
            goodbye.complete();
          default:
            break;
        }
      };

      await expectLater(
        connect(onPairing: (prompt) => prompt.cancel()),
        throwsA(isA<ConnectionFailedException>().having((e) => e.kind, 'kind', ConnectionFailure.cancelled)),
      );
      expect(credentials.tokenFor(hostId), isNull);
      await goodbye.future.timeout(const Duration(seconds: 5));
    });
  });

  group('certificate pinning', () {
    test('the first trusted session pins the certificate', () async {
      acceptEveryone();

      final connection = await connect(presentedCertificate: 'aa11');

      expect(credentials.certificateFor(hostId), 'aa11');
      await connection.close();
    });

    test('a different certificate stops before the token is sent', () async {
      await credentials.saveToken(hostId, 'secret-token');
      await credentials.saveCertificate(hostId, 'aa11');
      acceptEveryone();

      await expectLater(
        connect(presentedCertificate: 'bb22'),
        throwsA(
          isA<ConnectionFailedException>()
              .having((e) => e.kind, 'kind', ConnectionFailure.certificateChanged)
              .having((e) => e.hostId, 'hostId', hostId),
        ),
      );
      expect(peer.receivedAuth, isNull, reason: 'the token must not reach an impostor');
      expect(credentials.certificateFor(hostId), 'aa11');
    });

    test('a refused certificate from a pairing link reads as changed', () async {
      // TLS fails when the callback refuses the certificate; nothing listening gives the same error here.
      await expectLater(
        HostConnection.connect(
          Uri.parse('ws://127.0.0.1:1/'),
          hello,
          credentials: credentials,
          onPairing: (_) => fail('unexpected pairing'),
          open: (uri, {expectedCertificate}) => openPlainChannel(uri)..rejectedCertificate = true,
        ),
        throwsA(isA<ConnectionFailedException>().having((e) => e.kind, 'kind', ConnectionFailure.certificateChanged)),
      );
    });

    test('the pairing prompt shows the certificate', () async {
      String? shown;
      peer.onMessage = (socket, frame) {
        switch (frame.type) {
          case MessageType.hello:
            socket.sendAck(accepted);
          case MessageType.auth:
            socket.sendAuthResult(pairingRequired);
          default:
            break;
        }
      };

      final attempt = connect(
        presentedCertificate: 'cc33',
        onPairing: (prompt) {
          shown = prompt.certificate;
          prompt.cancel();
        },
      );
      await expectLater(attempt, throwsA(isA<ConnectionFailedException>()));
      expect(shown, 'cc33');
    });
  });

  group('parseHostAddress', () {
    test('accepts host, host:port, IPv6 and ws:// forms', () {
      expect(parseHostAddress(' 192.168.1.20 ').toString(), 'wss://192.168.1.20:47800/');
      expect(parseHostAddress('desktop.local:5000').toString(), 'wss://desktop.local:5000/');
      expect(parseHostAddress('[fe80::1]:5000').toString(), 'wss://[fe80::1]:5000/');
      expect(parseHostAddress('ws://10.0.0.2').toString(), 'wss://10.0.0.2:47800/');
    });

    test('rejects unusable input', () {
      expect(parseHostAddress(''), isNull);
      expect(parseHostAddress('two words'), isNull);
      expect(parseHostAddress('http://10.0.0.2'), isNull);
    });
  });

  test('client ids are 32 random hex digits', () {
    final first = newClientId();
    expect(first, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(newClientId(), isNot(first));
  });
}

extension on WebSocket {
  void sendAck(HelloAckMessage ack) =>
      add(MessageCodec.encodeFrame(MessageType.helloAck, MessageCodec.encodeHelloAck(ack)));

  void sendAuthResult(AuthResultMessage result) =>
      add(MessageCodec.encodeFrame(MessageType.authResult, MessageCodec.encodeAuthResult(result)));
}

/// Scripted WebSocket server on a loopback port.
class _Peer {
  _Peer._(this._server);

  final HttpServer _server;
  final _sockets = <WebSocket>[];
  void Function(WebSocket socket, Frame frame) onMessage = (_, _) {};
  HelloMessage? receivedHello;
  AuthMessage? receivedAuth;

  Uri get uri => Uri.parse('ws://127.0.0.1:${_server.port}/');

  static Future<_Peer> start() async {
    final peer = _Peer._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));
    peer._server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      peer._sockets.add(socket);
      socket.listen(
        (message) => peer.onMessage(socket, MessageCodec.decodeFrame(Uint8List.fromList(message as List<int>))),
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
