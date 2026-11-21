import 'dart:async';
import 'dart:typed_data';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../protocol/codec.dart';
import '../protocol/messages.dart';
import '../protocol_info.dart';
import 'credentials.dart';
import 'host_channel.dart';

/// The host turned the client away: at HelloAck (protocol version) or while
/// pairing (rejected, too many wrong PINs, timed out, pairing locked).
class ConnectionRejectedException implements Exception {
  const ConnectionRejectedException({required this.reason, required this.message, required this.hostProtocolVersion});

  /// One of [RejectReasons] or [PairingRejectReasons].
  final String reason;

  /// English explanation from the host, for reasons the client does not know.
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

  /// The user abandoned the attempt (while pairing).
  cancelled,

  /// The host's TLS certificate is not the one this client pinned for it
  /// (or the one in the pairing link). It may have been reinstalled, or
  /// someone may be intercepting the connection.
  certificateChanged,
}

/// The host could not be reached or did not complete the handshake.
class ConnectionFailedException implements Exception {
  const ConnectionFailedException(this.kind, this.message, {this.hostId});

  final ConnectionFailure kind;

  /// The host's id, when it was learned before the failure ([ConnectionFailure.certificateChanged]).
  final String? hostId;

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

  /// Latest stream description, or null while the host has sent none.
  DisplayConfigMessage? get displayConfig;

  /// Each DisplayConfig as it arrives (the first may already have arrived;
  /// read [displayConfig] for it).
  Stream<DisplayConfigMessage> get displayConfigs;

  /// Encoded pictures. Frames that arrive while nobody listens are dropped;
  /// call [requestKeyFrame] after subscribing.
  Stream<VideoFrameMessage> get videoFrames;

  /// Asks the host to make the next frame a key frame.
  void requestKeyFrame();

  /// Round-trip time of each answered Ping.
  Stream<Duration> get latency;

  /// Whether the host lets this client control it; false until it says so.
  bool get inputAllowed;

  /// Each InputPermission as it arrives.
  Stream<bool> get inputPermission;

  /// Sends one input event; ignored by the host unless [inputAllowed].
  void sendInput(InputEventMessage event);

  /// Asks the host for a full-resolution PNG of its screen; null when it has none or does not answer.
  Future<Uint8List?> requestScreenshot();

  /// Tells the host this device's screen size changed (it was rotated).
  void sendClientDisplay(int width, int height);

  /// Latest image of the host's pointer, or null before the first.
  CursorShapeMessage? get cursorShape;

  Stream<CursorShapeMessage> get cursorShapes;

  /// Latest pointer position, or null before the first.
  CursorPositionMessage? get cursorPosition;

  Stream<CursorPositionMessage> get cursorPositions;

  /// Completes when the session ends.
  Future<SessionEnd> get closed;

  /// Says Goodbye and closes.
  Future<void> close();
}

/// Offered while the host waits for this client to pair. The user enters the
/// PIN shown on the host, or the host user approves; either way the pending
/// connect call completes.
abstract interface class PairingPrompt {
  String get hostName;

  /// SHA-256 of the host's TLS certificate, for comparing with the one shown
  /// in SpaceLink Host; null where the platform cannot tell (browsers).
  String? get certificate;

  /// The device is paired; the host user only has to accept this connection
  /// (SpaceLink Host asks before every connection). No PIN is needed.
  bool get approvalOnly;

  /// Wrong PINs allowed before the host drops the request.
  int get attemptsLeft;

  /// Sends a PIN. Completes with the attempts left when it was wrong, or
  /// with null when the host answered otherwise (the connect call then
  /// reports whether pairing succeeded).
  Future<int?> submitPin(String pin);

  /// Abandons pairing; the connect call fails with [ConnectionFailure.cancelled].
  void cancel();
}

typedef PairingHandler = void Function(PairingPrompt prompt);

/// Opens a session, pairing first when the host asks for it. Throws
/// [ConnectionRejectedException] or [ConnectionFailedException].
/// Opens a session. [certificate] is the SHA-256 the host's TLS certificate
/// must have (from a pairing link), or null.
typedef HostConnector =
    Future<HostSession> Function(Uri uri, HelloMessage hello, PairingHandler onPairing, String? certificate);

enum _Stage { helloAck, auth, session }

/// WebSocket session with a SpaceLink host: handshake, authentication or
/// pairing, then Ping/Pong. Pure Dart; works on every platform including web.
class HostConnection implements HostSession {
  HostConnection._(this._channel, this._pingInterval) {
    // Completed with an error when the connection dies; nobody awaits it if
    // that happens before Hello was sent.
    _helloAck.future.ignore();
  }

  final WebSocketChannel _channel;
  final Duration _pingInterval;
  final _latency = StreamController<Duration>.broadcast();
  final _displayConfigs = StreamController<DisplayConfigMessage>.broadcast();
  final _videoFrames = StreamController<VideoFrameMessage>.broadcast();
  final _inputPermission = StreamController<bool>.broadcast();
  final _cursorShapes = StreamController<CursorShapeMessage>.broadcast();
  final _cursorPositions = StreamController<CursorPositionMessage>.broadcast();
  final _closed = Completer<SessionEnd>();
  final _helloAck = Completer<HelloAckMessage>();
  final _authResults = StreamController<AuthResultMessage>();
  final _pingClock = Stopwatch();
  _Stage _stage = _Stage.helloAck;
  StreamSubscription<Object?>? _subscription;
  Timer? _pingTimer;
  int _pingId = 0;
  bool _awaitingPong = false;

  @override
  late final String hostName;

  @override
  Stream<Duration> get latency => _latency.stream;

  @override
  DisplayConfigMessage? displayConfig;

  @override
  Stream<DisplayConfigMessage> get displayConfigs => _displayConfigs.stream;

  @override
  Stream<VideoFrameMessage> get videoFrames => _videoFrames.stream;

  @override
  bool inputAllowed = false;

  @override
  Stream<bool> get inputPermission => _inputPermission.stream;

  @override
  void sendInput(InputEventMessage event) {
    if (!_closed.isCompleted && inputAllowed) {
      _send(MessageType.inputEvent, MessageCodec.encodeInputEvent(event));
    }
  }

  Completer<Uint8List?>? _screenshot;

  @override
  void sendClientDisplay(int width, int height) {
    if (!_closed.isCompleted) {
      _send(
        MessageType.clientDisplay,
        MessageCodec.encodeClientDisplay(ClientDisplayMessage(width: width, height: height)),
      );
    }
  }

  @override
  Future<Uint8List?> requestScreenshot() async {
    if (_closed.isCompleted) {
      return null;
    }
    final pending = _screenshot ??= Completer<Uint8List?>();
    _send(MessageType.screenshotRequest, const []);
    try {
      return await pending.future.timeout(const Duration(seconds: 10));
    } on TimeoutException {
      return null;
    } finally {
      if (identical(_screenshot, pending)) {
        _screenshot = null;
      }
    }
  }

  @override
  CursorShapeMessage? cursorShape;

  @override
  Stream<CursorShapeMessage> get cursorShapes => _cursorShapes.stream;

  @override
  CursorPositionMessage? cursorPosition;

  @override
  Stream<CursorPositionMessage> get cursorPositions => _cursorPositions.stream;

  @override
  void requestKeyFrame() {
    if (!_closed.isCompleted) {
      _send(MessageType.keyFrameRequest, const []);
    }
  }

  @override
  Future<SessionEnd> get closed => _closed.future;

  static Future<HostConnection> connect(
    Uri uri,
    HelloMessage hello, {
    required CredentialStore credentials,
    required PairingHandler onPairing,
    Duration handshakeTimeout = const Duration(seconds: 5),
    Duration pairingTimeout = const Duration(minutes: 3),
    Duration pingInterval = const Duration(seconds: 2),
    HostChannelOpener open = openPlainChannel,
    String? expectedCertificate,
  }) async {
    final opened = open(uri, expectedCertificate: expectedCertificate);
    final channel = opened.channel;
    final connection = HostConnection._(channel, pingInterval);
    final results = StreamIterator(connection._authResults.stream);
    try {
      await channel.ready.timeout(handshakeTimeout);
      connection._listen();
      connection._send(MessageType.hello, MessageCodec.encodeHello(hello));

      final ack = await connection._helloAck.future.timeout(handshakeTimeout);
      if (!ack.accepted) {
        throw ConnectionRejectedException(
          reason: ack.reason,
          message: ack.message.isNotEmpty ? ack.message : 'The host refused the connection (${ack.reason}).',
          hostProtocolVersion: ack.protocolVersion,
        );
      }
      connection.hostName = ack.hostName;

      // The certificate must be the one pinned for this host, if any.
      final presented = opened.certificate;
      final pinned = credentials.certificateFor(ack.hostId);
      if (presented != null && pinned != null && presented != pinned) {
        throw ConnectionFailedException(
          ConnectionFailure.certificateChanged,
          'The certificate of ${ack.hostName} changed since this device paired with it.',
          hostId: ack.hostId,
        );
      }

      final heldToken = credentials.tokenFor(ack.hostId);
      connection._stage = _Stage.auth;
      connection._send(MessageType.auth, MessageCodec.encodeAuth(AuthMessage(token: heldToken ?? '')));

      var result = await _nextResult(results, handshakeTimeout);
      if (result.status == AuthStatus.pairingRequired) {
        if (heldToken != null) {
          // The host no longer knows this client (it was forgotten there).
          await credentials.removeToken(ack.hostId);
        }
        final prompt = _Prompt(connection, ack.hostName, result.attemptsLeft, presented);
        onPairing(prompt);
        result = await prompt._waitForOutcome(results).timeout(pairingTimeout);
      } else if (result.status == AuthStatus.approvalRequired) {
        final prompt = _Prompt(connection, ack.hostName, 0, presented, approvalOnly: true);
        onPairing(prompt);
        result = await prompt._waitForOutcome(results).timeout(pairingTimeout);
      }

      switch (result.status) {
        case AuthStatus.ok:
          if (result.token.isNotEmpty) {
            await credentials.saveToken(ack.hostId, result.token);
          }
          if (presented != null && pinned == null) {
            // First trusted session with this host: pin its certificate.
            await credentials.saveCertificate(ack.hostId, presented);
          }
          connection._stage = _Stage.session;
          connection._startPinging();
          return connection;
        case AuthStatus.rejected:
          throw ConnectionRejectedException(
            reason: result.reason,
            message: 'The host turned the pairing request down (${result.reason}).',
            hostProtocolVersion: ack.protocolVersion,
          );
        default:
          throw ProtocolException('Unexpected authentication status "${result.status}".');
      }
    } on ConnectionRejectedException {
      connection._shutDown(SessionEnd.hostEnded);
      rethrow;
    } on ConnectionFailedException {
      connection._sayGoodbye();
      connection._shutDown(SessionEnd.userDisconnected);
      rethrow;
    } on _Cancelled {
      connection._sayGoodbye();
      connection._shutDown(SessionEnd.userDisconnected);
      throw const ConnectionFailedException(ConnectionFailure.cancelled, 'Pairing was cancelled.');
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
      if (opened.rejectedCertificate) {
        throw ConnectionFailedException(
          ConnectionFailure.certificateChanged,
          '${uri.host}:${uri.port} presented a different certificate than its pairing code.',
        );
      }
      throw ConnectionFailedException(
        ConnectionFailure.unreachable,
        'Cannot connect to ${uri.host}:${uri.port}. Check the address and that SpaceLink Host is running. ($e)',
      );
    } finally {
      unawaited(results.cancel());
    }
  }

  /// Next AuthResult, or an error when the connection ended first.
  static Future<AuthResultMessage> _nextResult(StreamIterator<AuthResultMessage> results, Duration? timeout) async {
    final next = timeout == null ? results.moveNext() : results.moveNext().timeout(timeout);
    if (!await next) {
      throw const ProtocolException('connection closed during authentication');
    }
    return results.current;
  }

  @override
  Future<void> close() async {
    if (_closed.isCompleted) {
      return;
    }
    _sayGoodbye();
    _shutDown(SessionEnd.userDisconnected);
  }

  void _send(MessageType type, List<int> payload) => _channel.sink.add(MessageCodec.encodeFrame(type, payload));

  void _sayGoodbye() =>
      _send(MessageType.goodbye, MessageCodec.encodeGoodbye(const GoodbyeMessage(reason: 'user_disconnect')));

  void _listen() {
    _subscription = _channel.stream.listen(
      _onMessage,
      onError: (Object error) {
        _fail(error);
        _shutDown(SessionEnd.connectionLost);
      },
      onDone: () {
        _fail(const ProtocolException('connection closed during the handshake'));
        _shutDown(SessionEnd.hostClosed);
      },
    );
  }

  void _onMessage(Object? message) {
    try {
      if (message is! List<int>) {
        throw const ProtocolException('Text WebSocket frames are not part of the protocol.');
      }
      final frame = MessageCodec.decodeFrame(message is Uint8List ? message : Uint8List.fromList(message));

      switch (_stage) {
        case _Stage.helloAck:
          if (frame.type != MessageType.helloAck) {
            throw const ProtocolException('Expected HelloAck as first message.');
          }
          _helloAck.complete(MessageCodec.decodeHelloAck(frame.payload));
        case _Stage.auth:
          if (frame.type == MessageType.authResult) {
            _authResults.add(MessageCodec.decodeAuthResult(frame.payload));
          } else {
            // Session messages sent right after AuthResult ok, possibly
            // before this side switched to the session stage.
            _onSessionState(frame);
          }
        // Anything else before the session opens is ignored.
        case _Stage.session:
          switch (frame.type) {
            case MessageType.ping:
              MessageCodec.validatePingPayload(frame.payload);
              _send(MessageType.pong, frame.payload);
            case MessageType.pong:
              MessageCodec.validatePingPayload(frame.payload);
              _onPong(frame.payload);
            case MessageType.goodbye:
              _shutDown(SessionEnd.hostEnded);
            case MessageType.displayConfig ||
                MessageType.inputPermission ||
                MessageType.cursorShape ||
                MessageType.cursorPosition:
              _onSessionState(frame);
            case MessageType.screenshot:
              final pending = _screenshot;
              _screenshot = null;
              pending?.complete(frame.payload.isEmpty ? null : Uint8List.fromList(frame.payload));
            case MessageType.videoFrame:
              _videoFrames.add(MessageCodec.decodeVideoFrame(frame.payload));
            default:
              // Unknown or not-yet-handled types are ignored (forward compatibility).
              break;
          }
      }
    } on ProtocolException catch (e) {
      _fail(e);
      _shutDown(SessionEnd.protocolError);
    }
  }

  /// Messages that describe the session's state; they may arrive before the session stage.
  void _onSessionState(Frame frame) {
    switch (frame.type) {
      case MessageType.displayConfig:
        _onDisplayConfig(frame.payload);
      case MessageType.inputPermission:
        inputAllowed = MessageCodec.decodeInputPermission(frame.payload).allowed;
        _inputPermission.add(inputAllowed);
      case MessageType.cursorShape:
        final shape = MessageCodec.decodeCursorShape(frame.payload);
        cursorShape = shape;
        _cursorShapes.add(shape);
      case MessageType.cursorPosition:
        final position = MessageCodec.decodeCursorPosition(frame.payload);
        cursorPosition = position;
        _cursorPositions.add(position);
      default:
        break;
    }
  }

  void _onDisplayConfig(Uint8List payload) {
    final config = MessageCodec.decodeDisplayConfig(payload);
    displayConfig = config;
    _displayConfigs.add(config);
  }

  void _startPinging() {
    _sendPing();
    _pingTimer = Timer.periodic(_pingInterval, (_) => _sendPing());
  }

  void _sendPing() {
    // Payload is opaque to the host. A 32-bit counter keeps this web-safe
    // (JavaScript has no 64-bit integers).
    _pingId = (_pingId + 1) & 0xFFFFFFFF;
    final payload = ByteData(MessageCodec.pingPayloadSize)..setUint32(0, _pingId, Endian.little);
    _awaitingPong = true;
    _pingClock
      ..reset()
      ..start();
    _send(MessageType.ping, payload.buffer.asUint8List());
  }

  void _onPong(Uint8List payload) {
    final id = ByteData.sublistView(payload).getUint32(0, Endian.little);
    if (_awaitingPong && id == _pingId) {
      _awaitingPong = false;
      _latency.add(_pingClock.elapsed);
    }
  }

  /// Ends whatever handshake step is waiting.
  void _fail(Object error) {
    if (!_helloAck.isCompleted) {
      _helloAck.completeError(error);
    }
    if (!_authResults.isClosed) {
      _authResults.addError(error);
      unawaited(_authResults.close());
    }
  }

  void _shutDown(SessionEnd reason) {
    if (_closed.isCompleted) {
      return;
    }
    _closed.complete(reason);
    _pingTimer?.cancel();
    _fail(const ProtocolException('connection closed'));
    unawaited(_subscription?.cancel());
    // Closing can fail or hang if the socket never opened; nothing to do then.
    unawaited(_channel.sink.close().catchError((Object _) {}));
    unawaited(_latency.close());
    unawaited(_displayConfigs.close());
    unawaited(_videoFrames.close());
    unawaited(_inputPermission.close());
    unawaited(_cursorShapes.close());
    unawaited(_cursorPositions.close());
  }
}

class _Cancelled implements Exception {
  const _Cancelled();
}

class _Prompt implements PairingPrompt {
  _Prompt(this._connection, this.hostName, this.attemptsLeft, this.certificate, {this.approvalOnly = false});

  @override
  final bool approvalOnly;

  final HostConnection _connection;
  final _cancelled = Completer<void>();
  Completer<int?>? _pinAnswer;

  @override
  final String hostName;

  @override
  final String? certificate;

  @override
  int attemptsLeft;

  @override
  Future<int?> submitPin(String pin) {
    final answer = _pinAnswer ??= Completer<int?>();
    _connection._send(MessageType.pairPin, MessageCodec.encodePairPin(PairPinMessage(pin: pin)));
    return answer.future;
  }

  @override
  void cancel() {
    if (!_cancelled.isCompleted) {
      _cancelled.complete();
    }
  }

  /// Reads AuthResults until pairing succeeds or fails, answering each PIN.
  Future<AuthResultMessage> _waitForOutcome(StreamIterator<AuthResultMessage> results) async {
    try {
      while (true) {
        final next = HostConnection._nextResult(results, null);
        final result = await Future.any([
          next,
          _cancelled.future.then<AuthResultMessage>((_) => throw const _Cancelled()),
        ]);
        if (result.status == AuthStatus.wrongPin) {
          attemptsLeft = result.attemptsLeft;
          _answer(result.attemptsLeft);
          continue;
        }
        return result;
      }
    } finally {
      _answer(null);
    }
  }

  void _answer(int? value) {
    final answer = _pinAnswer;
    _pinAnswer = null;
    if (answer != null && !answer.isCompleted) {
      answer.complete(value);
    }
  }
}
