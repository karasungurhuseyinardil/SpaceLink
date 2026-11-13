import 'dart:async';
import 'dart:typed_data';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../protocol/codec.dart';
import '../protocol/messages.dart';
import '../protocol_info.dart';

/// The host answered Hello with a rejection.
class ConnectionRejectedException implements Exception {
  const ConnectionRejectedException({
    required this.reason,
    required this.message,
    required this.hostProtocolVersion,
  });

  /// One of [RejectReasons].
  final String reason;

  /// Human-readable explanation, suitable for display.
  final String message;
  final int hostProtocolVersion;

  @override
  String toString() => message;
}

/// Why a connection attempt failed before a session existed.
enum ConnectionFailure {
  /// Nothing answered within the handshake timeout.
  timeout,

  /// The address could not be reached or refused the connection.
  unreachable,

  /// Something answered, but not as a SpaceLink host.
  notSpaceLink,
}

/// The host could not be reached or did not complete the handshake.
class ConnectionFailedException implements Exception {
  const ConnectionFailedException(this.kind, this.message);

  final ConnectionFailure kind;

  /// English description, for logs and command-line tools. UIs present
  /// [kind] in the user's language instead.
  final String message;

  @override
  String toString() => message;
}

/// Why an established session ended.
enum SessionEnd {
  /// [HostSession.close] was called.
  userDisconnected,

  /// The host said Goodbye.
  hostEnded,

  /// The host closed the connection without saying Goodbye.
  hostClosed,

  /// The connection broke.
  connectionLost,

  /// The host sent something that is not valid protocol.
  protocolError,
}

/// An established session with a host.
abstract interface class HostSession {
  String get hostName;

  /// Round-trip time of each answered Ping.
  Stream<Duration> get latency;

  /// Completes when the session ends.
  Future<SessionEnd> get closed;

  /// Says Goodbye and closes.
  Future<void> close();
}

/// Opens a session. Throws [ConnectionRejectedException] or
/// [ConnectionFailedException].
typedef HostConnector = Future<HostSession> Function(Uri uri, HelloMessage hello);

/// WebSocket session with a SpaceLink host: handshake, then Ping/Pong.
/// Pure Dart; works on every platform including web.
class HostConnection implements HostSession {
  HostConnection._(this._channel, this._pingInterval);

  final WebSocketChannel _channel;
  final Duration _pingInterval;
  final _latency = StreamController<Duration>.broadcast();
  final _closed = Completer<SessionEnd>();
  final _handshake = Completer<HelloAckMessage>();
  final _pingClock = Stopwatch();
  StreamSubscription<Object?>? _subscription;
  Timer? _pingTimer;
  int _pingId = 0;
  bool _awaitingPong = false;

  @override
  late final String hostName;

  @override
  Stream<Duration> get latency => _latency.stream;

  @override
  Future<SessionEnd> get closed => _closed.future;

  static Future<HostConnection> connect(
    Uri uri,
    HelloMessage hello, {
    Duration handshakeTimeout = const Duration(seconds: 5),
    Duration pingInterval = const Duration(seconds: 2),
  }) async {
    final channel = WebSocketChannel.connect(uri);
    final connection = HostConnection._(channel, pingInterval);
    try {
      await channel.ready.timeout(handshakeTimeout);
      connection._listen();
      channel.sink.add(
        MessageCodec.encodeFrame(
          MessageType.hello,
          MessageCodec.encodeHello(hello),
        ),
      );
      final ack = await connection._handshake.future.timeout(handshakeTimeout);
      if (!ack.accepted) {
        throw ConnectionRejectedException(
          reason: ack.reason,
          message: ack.message.isNotEmpty
              ? ack.message
              : 'The host refused the connection (${ack.reason}).',
          hostProtocolVersion: ack.protocolVersion,
        );
      }
      connection.hostName = ack.hostName;
      connection._startPinging();
      return connection;
    } on ConnectionRejectedException {
      connection._shutDown(SessionEnd.hostEnded);
      rethrow;
    } on TimeoutException {
      connection._shutDown(SessionEnd.connectionLost);
      throw ConnectionFailedException(
        ConnectionFailure.timeout,
        'No answer from ${uri.host}:${uri.port}. Check the address and that SpaceLink Host is running.',
      );
    } on ProtocolException catch (e) {
      connection._shutDown(SessionEnd.protocolError);
      throw ConnectionFailedException(
        ConnectionFailure.notSpaceLink,
        '${uri.host}:${uri.port} did not answer as a SpaceLink host (${e.message}).',
      );
    } on Object catch (e) {
      // WebSocketChannelException, SocketException, or a browser error event.
      connection._shutDown(SessionEnd.connectionLost);
      throw ConnectionFailedException(
        ConnectionFailure.unreachable,
        'Cannot connect to ${uri.host}:${uri.port}. Check the address and that SpaceLink Host is running. ($e)',
      );
    }
  }

  @override
  Future<void> close() async {
    if (_closed.isCompleted) {
      return;
    }
    _channel.sink.add(
      MessageCodec.encodeFrame(
        MessageType.goodbye,
        MessageCodec.encodeGoodbye(
          const GoodbyeMessage(reason: 'user_disconnect'),
        ),
      ),
    );
    _shutDown(SessionEnd.userDisconnected);
  }

  void _listen() {
    _subscription = _channel.stream.listen(
      _onMessage,
      onError: (Object error) {
        _failHandshake(error);
        _shutDown(SessionEnd.connectionLost);
      },
      onDone: () {
        _failHandshake(
          const ProtocolException('connection closed before HelloAck'),
        );
        _shutDown(SessionEnd.hostClosed);
      },
    );
  }

  void _onMessage(Object? message) {
    try {
      if (message is! List<int>) {
        throw const ProtocolException(
          'Text WebSocket frames are not part of the protocol.',
        );
      }
      final frame = MessageCodec.decodeFrame(
        message is Uint8List ? message : Uint8List.fromList(message),
      );

      if (!_handshake.isCompleted) {
        if (frame.type != MessageType.helloAck) {
          throw const ProtocolException(
            'Expected HelloAck as first message.',
          );
        }
        _handshake.complete(MessageCodec.decodeHelloAck(frame.payload));
        return;
      }

      switch (frame.type) {
        case MessageType.ping:
          MessageCodec.validatePingPayload(frame.payload);
          _channel.sink.add(
            MessageCodec.encodeFrame(MessageType.pong, frame.payload),
          );
        case MessageType.pong:
          MessageCodec.validatePingPayload(frame.payload);
          _onPong(frame.payload);
        case MessageType.goodbye:
          _shutDown(SessionEnd.hostEnded);
        default:
          // Unknown or not-yet-handled types are ignored (forward compatibility).
          break;
      }
    } on ProtocolException catch (e) {
      _failHandshake(e);
      _shutDown(SessionEnd.protocolError);
    }
  }

  void _startPinging() {
    _sendPing();
    _pingTimer = Timer.periodic(_pingInterval, (_) => _sendPing());
  }

  void _sendPing() {
    // Payload is opaque to the host. A 32-bit counter keeps this web-safe
    // (JavaScript has no 64-bit integers).
    _pingId = (_pingId + 1) & 0xFFFFFFFF;
    final payload = ByteData(MessageCodec.pingPayloadSize)
      ..setUint32(0, _pingId, Endian.little);
    _awaitingPong = true;
    _pingClock
      ..reset()
      ..start();
    _channel.sink.add(
      MessageCodec.encodeFrame(MessageType.ping, payload.buffer.asUint8List()),
    );
  }

  void _onPong(Uint8List payload) {
    final id = ByteData.sublistView(payload).getUint32(0, Endian.little);
    if (_awaitingPong && id == _pingId) {
      _awaitingPong = false;
      _latency.add(_pingClock.elapsed);
    }
  }

  void _failHandshake(Object error) {
    if (!_handshake.isCompleted) {
      _handshake.completeError(error);
    }
  }

  void _shutDown(SessionEnd reason) {
    if (_closed.isCompleted) {
      return;
    }
    _closed.complete(reason);
    _pingTimer?.cancel();
    unawaited(_subscription?.cancel());
    // Closing can fail or hang if the socket never opened; nothing to do then.
    unawaited(_channel.sink.close().catchError((Object _) {}));
    unawaited(_latency.close());
  }
}
