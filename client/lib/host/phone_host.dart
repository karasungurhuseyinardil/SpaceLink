import 'dart:async';
import 'dart:collection';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../core/protocol/codec.dart';
import '../core/protocol/messages.dart';
import '../core/protocol_info.dart';
import 'host_trust.dart';

/// The picture this phone streams, as announced in DisplayConfig.
@immutable
class ScreenFormat {
  const ScreenFormat({
    required this.width,
    required this.height,
    required this.framesPerSecond,
    required this.bitrateKbps,
    required this.name,
  });

  final int width;
  final int height;
  final int framesPerSecond;
  final int bitrateKbps;
  final String name;
}

/// Where the encoded screen comes from (MediaProjection on Android, a fake in tests).
abstract interface class ScreenSource {
  /// The current format; null until the capture runs.
  ScreenFormat? get format;

  /// A new format (rotation); frames after it belong to it and start with a key frame.
  Stream<ScreenFormat> get formats;

  Stream<VideoFrameMessage> get frames;

  void requestKeyFrame();
}

/// Where allowed input goes (an accessibility service on Android).
abstract interface class InputSink {
  /// Whether input can be applied at all (the service is switched on).
  bool get available;

  void handle(int session, InputEventMessage event);

  /// Drops whatever [session] still held (fingers down).
  void release(int session);
}

/// SpaceLink host running on this phone: the same protocol as SpaceLink Host
/// on Windows (docs/PROTOCOL.md), so every SpaceLink client can view and
/// control it. One screen, shared by all viewers.
class PhoneHost extends ChangeNotifier {
  PhoneHost({
    required this.trust,
    required this.hostName,
    required this.screen,
    this.input,
    this.handshakeTimeout = const Duration(seconds: 5),
    this.pairingTimeout = const Duration(minutes: 2),
    this.pingInterval = const Duration(seconds: 2),
    this.maxPinAttempts = 5,
    PairingCoordinator? pairing,
  }) : pairing = pairing ?? PairingCoordinator() {
    trust.addListener(_onTrustChanged);
  }

  final HostTrustStore trust;
  final String hostName;
  final ScreenSource screen;
  final InputSink? input;
  final PairingCoordinator pairing;
  final Duration handshakeTimeout;
  final Duration pairingTimeout;
  final Duration pingInterval;
  final int maxPinAttempts;

  final Map<int, _Session> _sessions = {};
  final List<HttpServer> _servers = [];
  int _nextSession = 1;
  bool _closed = false;

  /// Paired devices wait for this phone's user every time they connect.
  bool askBeforeConnecting = true;

  bool _allowControl = true;

  /// Viewers may control this phone (when [input] is available).
  bool get allowControl => _allowControl;
  set allowControl(bool value) {
    _allowControl = value;
    updateInputPermission();
  }

  List<ViewerInfo> get viewers => [for (final s in _sessions.values) s.info];

  /// Serves connections arriving at [server] (TLS in the app, plain in tests).
  void serve(HttpServer server) {
    _servers.add(server);
    server.listen(_onRequest, onError: (Object _) {});
  }

  /// Sends the current permission to every viewer (after [allowControl] or
  /// the accessibility service changed).
  void updateInputPermission() {
    for (final s in _sessions.values) {
      s.sendPermission();
    }
  }

  void _viewersChanged() => notifyListeners();

  bool get _inputAllowed => _allowControl && (input?.available ?? false);

  /// Ends one viewer's session.
  void disconnect(int id) => _sessions[id]?.end(goodbye: 'host_disconnect');

  /// Forgets a paired device and ends its sessions.
  void forget(String clientId) => trust.forget(clientId);

  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;
    trust.removeListener(_onTrustChanged);
    for (final s in _sessions.values.toList()) {
      s.end(goodbye: 'host_disconnect');
    }
    for (final server in _servers) {
      await server.close(force: true);
    }
    pairing.dispose();
  }

  @override
  void dispose() {
    unawaited(close());
    super.dispose();
  }

  void _onTrustChanged() {
    final known = {for (final d in trust.devices) d.clientId};
    for (final s in _sessions.values.toList()) {
      if (!known.contains(s.info.clientId)) {
        s.end(goodbye: 'host_disconnect');
      }
    }
  }

  Future<void> _onRequest(HttpRequest request) async {
    if (!WebSocketTransformer.isUpgradeRequest(request)) {
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.html
        ..write(
          '<!doctype html><meta charset="utf-8"><title>SpaceLink</title>'
          '<p>SpaceLink on ${_htmlEscape(hostName)}. Connect with the SpaceLink app.</p>',
        );
      await request.response.close();
      return;
    }
    final address = request.connectionInfo?.remoteAddress.address ?? '';
    final WebSocket socket;
    try {
      socket = await WebSocketTransformer.upgrade(request);
    } on Object {
      return;
    }
    final inbox = _Inbox(socket);
    try {
      await _run(socket, inbox, address);
    } on ProtocolException {
      // Broken client: drop it.
    } on TimeoutException {
      // Handshake too slow.
    } on Object {
      // Connection lost.
    } finally {
      inbox.cancel();
      await socket.close().catchError((Object _) {});
    }
  }

  Future<void> _run(WebSocket socket, _Inbox inbox, String address) async {
    void send(MessageType type, List<int> payload) => socket.add(MessageCodec.encodeFrame(type, payload));

    final first = await inbox.next().timeout(handshakeTimeout);
    if (first == null) {
      return;
    }
    inbox.consume();
    if (first.type != MessageType.hello) {
      throw const ProtocolException('Expected Hello first.');
    }
    final hello = MessageCodec.decodeHello(first.payload);
    if (hello.protocolVersion != ProtocolInfo.version) {
      send(
        MessageType.helloAck,
        MessageCodec.encodeHelloAck(
          HelloAckMessage(
            accepted: false,
            protocolVersion: ProtocolInfo.version,
            hostId: trust.hostId,
            hostName: hostName,
            reason: RejectReasons.versionMismatch,
            message:
                'Host uses protocol v${ProtocolInfo.version}, client uses v${hello.protocolVersion}. '
                'Update SpaceLink on both devices to the same version.',
          ),
        ),
      );
      return;
    }
    if (hello.clientId.isEmpty || hello.clientId.length > 128) {
      throw const ProtocolException('Hello.clientId must be 1 to 128 characters.');
    }
    send(
      MessageType.helloAck,
      MessageCodec.encodeHelloAck(
        HelloAckMessage(
          accepted: true,
          protocolVersion: ProtocolInfo.version,
          hostId: trust.hostId,
          hostName: hostName,
          reason: '',
          message: '',
        ),
      ),
    );

    final second = await inbox.next().timeout(handshakeTimeout);
    if (second == null) {
      return;
    }
    inbox.consume();
    if (second.type != MessageType.auth) {
      throw const ProtocolException('Expected Auth after HelloAck.');
    }
    final auth = MessageCodec.decodeAuth(second.payload);

    void result(String status, {String token = '', int attemptsLeft = 0, String reason = ''}) => send(
      MessageType.authResult,
      MessageCodec.encodeAuthResult(
        AuthResultMessage(status: status, token: token, attemptsLeft: attemptsLeft, reason: reason),
      ),
    );

    if (trust.verify(hello.clientId, auth.token)) {
      if (askBeforeConnecting) {
        result(AuthStatus.approvalRequired);
        if (!await _waitForDecision(inbox, hello, address, knownDevice: true, result: result)) {
          return;
        }
      }
      trust.touch(hello.clientId, hello.clientName, hello.platform);
      result(AuthStatus.ok);
    } else {
      if (pairing.isLockedOut) {
        result(AuthStatus.rejected, reason: PairingRejectReasons.cooldown);
        return;
      }
      result(AuthStatus.pairingRequired, attemptsLeft: maxPinAttempts);
      if (!await _waitForDecision(inbox, hello, address, knownDevice: false, result: result)) {
        return;
      }
    }

    if (_closed) {
      return;
    }
    final session = _Session(this, _nextSession++, socket, inbox, hello, address);
    _sessions[session.info.id] = session;
    notifyListeners();
    try {
      await session.run();
    } finally {
      _sessions.remove(session.info.id);
      input?.release(session.info.id);
      notifyListeners();
    }
  }

  /// Waits for a PIN (new devices), or the user's approval, or the timeout.
  /// True when the session may open; new devices are paired by then.
  Future<bool> _waitForDecision(
    _Inbox inbox,
    HelloMessage hello,
    String address, {
    required bool knownDevice,
    required void Function(String status, {String token, int attemptsLeft, String reason}) result,
  }) async {
    final (id, decision) = pairing.add(hello.clientName, hello.platform, address, knownDevice: knownDevice);
    final expired = Completer<void>();
    final timer = Timer(pairingTimeout, () => expired.complete());

    void completePairing() {
      final token = trust.pair(hello.clientId, hello.clientName, hello.platform);
      result(AuthStatus.ok, token: token);
    }

    try {
      var attemptsLeft = maxPinAttempts;
      while (true) {
        final next = inbox.next();
        final outcome = await Future.any<Object?>([
          next.then((frame) => frame ?? const _Closed()),
          decision.then((approved) => _Decision(approved)),
          expired.future.then((_) => const _Expired()),
        ]);
        switch (outcome) {
          case _Expired():
            result(AuthStatus.rejected, reason: PairingRejectReasons.timeout);
            return false;
          case _Decision(:final approved):
            if (!approved) {
              result(AuthStatus.rejected, reason: PairingRejectReasons.hostRejected);
              return false;
            }
            if (!knownDevice) {
              completePairing();
            }
            return true;
          case _Closed():
            return false;
          case Frame(:final type, :final payload):
            inbox.consume();
            if (type == MessageType.goodbye) {
              return false;
            }
            if (type != MessageType.pairPin || knownDevice) {
              continue;
            }
            final pin = MessageCodec.decodePairPin(payload).pin;
            if (pairing.isLockedOut) {
              result(AuthStatus.rejected, reason: PairingRejectReasons.cooldown);
              return false;
            }
            if (pairing.check(pin)) {
              pairing.consumed();
              completePairing();
              return true;
            }
            if (--attemptsLeft == 0) {
              pairing.lockOut();
              result(AuthStatus.rejected, reason: PairingRejectReasons.tooManyAttempts);
              return false;
            }
            result(AuthStatus.wrongPin, attemptsLeft: attemptsLeft);
        }
      }
    } finally {
      timer.cancel();
      pairing.remove(id);
    }
  }
}

final class _Closed {
  const _Closed();
}

final class _Expired {
  const _Expired();
}

final class _Decision {
  const _Decision(this.approved);
  final bool approved;
}

/// One open session: forwards the screen, answers pings, routes input.
class _Session {
  _Session(this.host, int id, this.socket, this.inbox, HelloMessage hello, String address)
    : info = ViewerInfo(
        id: id,
        clientId: hello.clientId,
        name: hello.clientName,
        platform: hello.platform,
        address: address,
        connectedAt: DateTime.now(),
      );

  final PhoneHost host;
  final WebSocket socket;
  final _Inbox inbox;
  ViewerInfo info;

  final _pings = <int, Stopwatch>{};
  final _ended = Completer<void>();
  bool _needKeyFrame = true;
  bool? _sentPermission;
  int _lastScreenshot = -1000000;
  int _lastKeyRequest = -1000000;
  int _pingCounter = Random().nextInt(1 << 30);
  final _clock = Stopwatch()..start();

  void _send(MessageType type, List<int> payload) {
    if (_ended.isCompleted) {
      return;
    }
    try {
      socket.add(MessageCodec.encodeFrame(type, payload));
    } on StateError {
      end(); // The socket closed under us.
    }
  }

  void sendPermission() {
    final allowed = host._inputAllowed;
    if (allowed != _sentPermission) {
      _sentPermission = allowed;
      _send(MessageType.inputPermission, MessageCodec.encodeInputPermission(InputPermissionMessage(allowed: allowed)));
      if (!allowed) {
        host.input?.release(info.id);
      }
    }
  }

  void _sendFormat(ScreenFormat format) {
    _needKeyFrame = true;
    _send(
      MessageType.displayConfig,
      MessageCodec.encodeDisplayConfig(
        DisplayConfigMessage(
          codec: 'h264',
          width: format.width,
          height: format.height,
          framesPerSecond: format.framesPerSecond,
          bitrateKbps: format.bitrateKbps,
          displayName: format.name,
        ),
      ),
    );
    host.screen.requestKeyFrame();
  }

  void end({String? goodbye}) {
    if (_ended.isCompleted) {
      return;
    }
    if (goodbye != null) {
      try {
        socket.add(
          MessageCodec.encodeFrame(MessageType.goodbye, MessageCodec.encodeGoodbye(GoodbyeMessage(reason: goodbye))),
        );
      } on Object {
        // Already gone.
      }
    }
    _ended.complete();
    inbox.cancel();
  }

  Future<void> run() async {
    final subscriptions = <StreamSubscription<Object?>>[
      host.screen.formats.listen(_sendFormat),
      host.screen.frames.listen(_onFrame),
    ];
    final ping = Timer.periodic(host.pingInterval, (_) => _ping());
    try {
      final format = host.screen.format;
      if (format != null) {
        _sendFormat(format);
      }
      sendPermission();
      _ping();
      while (!_ended.isCompleted) {
        final frame = await Future.any([inbox.next(), _ended.future.then((_) => null)]);
        if (frame == null) {
          break;
        }
        inbox.consume();
        _handle(frame);
      }
    } finally {
      ping.cancel();
      for (final s in subscriptions) {
        await s.cancel();
      }
      end();
    }
  }

  void _onFrame(VideoFrameMessage frame) {
    if (_needKeyFrame && !frame.isKeyFrame) {
      return;
    }
    _needKeyFrame = false;
    _send(MessageType.videoFrame, MessageCodec.encodeVideoFrame(frame));
  }

  void _ping() {
    final value = _pingCounter++;
    _pings[value] = Stopwatch()..start();
    if (_pings.length > 16) {
      _pings.remove(_pings.keys.first);
    }
    _send(MessageType.ping, (ByteData(8)..setUint64(0, value, Endian.little)).buffer.asUint8List());
  }

  void _handle(Frame frame) {
    switch (frame.type) {
      case MessageType.ping:
        MessageCodec.validatePingPayload(frame.payload);
        _send(MessageType.pong, frame.payload);
      case MessageType.pong:
        MessageCodec.validatePingPayload(frame.payload);
        final value = ByteData.sublistView(frame.payload).getUint64(0, Endian.little);
        final watch = _pings.remove(value);
        if (watch != null) {
          info = info.withLatency(watch.elapsed);
          host._viewersChanged();
        }
      case MessageType.keyFrameRequest:
        _needKeyFrame = true;
        if (_clock.elapsedMilliseconds - _lastKeyRequest >= 500) {
          _lastKeyRequest = _clock.elapsedMilliseconds;
          host.screen.requestKeyFrame();
        }
      case MessageType.screenshotRequest:
        // No still pictures from MediaProjection yet: answer "no picture" (allowed by the protocol).
        if (_clock.elapsedMilliseconds - _lastScreenshot >= 1000) {
          _lastScreenshot = _clock.elapsedMilliseconds;
          _send(MessageType.screenshot, const []);
        }
      case MessageType.clientDisplay:
        final display = MessageCodec.decodeClientDisplay(frame.payload);
        if (display.width < 1 || display.width > 16384 || display.height < 1 || display.height > 16384) {
          throw const ProtocolException('ClientDisplay out of range.');
        }
      case MessageType.inputEvent:
        final event = MessageCodec.decodeInputEvent(frame.payload);
        if (host._inputAllowed) {
          host.input?.handle(info.id, event);
        }
      case MessageType.goodbye:
        end();
      default:
        // Unknown or unhandled: ignored (forward compatibility).
        break;
    }
  }
}

/// Binary WebSocket messages of one connection, read one at a time. [next]
/// may be called again while a message is pending (it returns the same one
/// until [consume]); null means the connection closed.
class _Inbox {
  _Inbox(WebSocket socket) {
    _subscription = socket.listen(
      (data) {
        if (data is! List<int>) {
          _fail(const ProtocolException('Text WebSocket frames are not part of the protocol.'));
          return;
        }
        try {
          _queue.add(MessageCodec.decodeFrame(data is Uint8List ? data : Uint8List.fromList(data)));
        } on ProtocolException catch (e) {
          _fail(e);
          return;
        }
        _wake();
      },
      onError: (Object e) => _fail(e),
      onDone: () {
        _done = true;
        _wake();
      },
      cancelOnError: true,
    );
  }

  late final StreamSubscription<dynamic> _subscription;
  final _queue = Queue<Frame>();
  Completer<Frame?>? _waiter;
  Object? _error;
  bool _done = false;

  Future<Frame?> next() {
    if (_queue.isNotEmpty) {
      return Future.value(_queue.first);
    }
    if (_error != null) {
      return Future.error(_error!);
    }
    if (_done) {
      return Future.value();
    }
    return (_waiter ??= Completer<Frame?>()).future;
  }

  /// Takes the message [next] returned off the queue.
  void consume() {
    if (_queue.isNotEmpty) {
      _queue.removeFirst();
    }
  }

  void cancel() {
    _done = true;
    unawaited(_subscription.cancel());
    _wake();
  }

  void _fail(Object error) {
    _error = error;
    _done = true;
    final waiter = _waiter;
    _waiter = null;
    waiter?.completeError(error);
  }

  void _wake() {
    final waiter = _waiter;
    if (waiter == null) {
      return;
    }
    _waiter = null;
    waiter.complete(_queue.isNotEmpty ? _queue.first : null);
  }
}

String _htmlEscape(String text) =>
    text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
