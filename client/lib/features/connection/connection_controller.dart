import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';

import '../../core/discovery/host_discovery.dart';
import '../../core/protocol/messages.dart';
import '../../core/protocol/pairing_link.dart';
import '../../core/protocol_info.dart';
import '../../core/session/host_connection.dart';
import '../../core/video/video_decoder.dart';

enum ConnectionStatus { idle, connecting, pairing, connected }

/// Why there is no session: the last attempt failed, or the last session
/// ended without the user asking. Presented by the UI in the user's language.
sealed class ConnectionProblem {
  const ConnectionProblem();
}

/// The host could not be reached or did not behave like a SpaceLink host.
class ConnectFailed extends ConnectionProblem {
  const ConnectFailed(this.kind, {this.hostId});

  final ConnectionFailure kind;

  /// Known for [ConnectionFailure.certificateChanged] once the host said who it is.
  final String? hostId;
}

/// The host turned the client away (protocol version, or pairing).
class ConnectRejected extends ConnectionProblem {
  const ConnectRejected({required this.reason, required this.hostMessage, required this.hostProtocolVersion});

  /// One of [RejectReasons] or [PairingRejectReasons].
  final String reason;

  /// The host's own explanation (English); shown for reasons this client
  /// does not know.
  final String hostMessage;
  final int hostProtocolVersion;
}

/// What became of a screenshot request.
class ScreenshotResult {
  const ScreenshotResult({required this.received, this.savedTo});

  /// The host sent a picture.
  final bool received;

  /// Where it was saved; null when it could not be saved on this device.
  final String? savedTo;
}

/// An established session ended.
class SessionEnded extends ConnectionProblem {
  const SessionEnded(this.end);

  final SessionEnd end;
}

/// State behind the connection screens: discovered hosts, the attempt in
/// progress (including pairing), the current session with its latency, and
/// the last problem.
class ConnectionController extends ChangeNotifier {
  ConnectionController({
    required this._discovery,
    required this._connector,
    required this.clientId,
    required this.clientName,
    required this.platform,
    VideoDecoder videoDecoder = const UnsupportedVideoDecoder(),
    this.onConnected,
    this.forgetHost,
    this.shouldReconnect,
    this.saveImage,
  }) : _decoder = videoDecoder;

  /// Saves a screenshot (PNG bytes, file name) on this device and returns
  /// where; null result or callback means it cannot be saved here.
  final Future<String?> Function(Uint8List png, String name)? saveImage;

  /// Whether a dropped session is reconnected; null means always.
  final bool Function()? shouldReconnect;

  /// How long a dropped session is retried before the problem is shown.
  static const reconnectWindow = Duration(minutes: 5);

  /// Waits between reconnect attempts; the last one repeats.
  static const reconnectDelays = [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 4),
    Duration(seconds: 8),
    Duration(seconds: 15),
  ];

  /// True from a dropped session until it is back, given up, or cancelled.
  bool reconnecting = false;

  /// Reconnect attempts made since the session dropped.
  int reconnectAttempt = 0;

  Timer? _reconnectTimer;

  /// Time spent waiting between attempts so far; counts towards [reconnectWindow].
  Duration _reconnectWaited = Duration.zero;
  SessionEnd? _droppedBecause;

  /// Deletes this client's token and pinned certificate for a host, so the
  /// next connection pairs from scratch.
  final Future<void> Function(String hostId)? forgetHost;

  /// Samples kept for the performance graphs: one per second.
  static const historyLength = 60;

  /// Called once a session is established, with the host's name and address.
  final void Function(String hostName, Uri uri)? onConnected;

  final HostDiscovery _discovery;
  final HostConnector _connector;
  final VideoDecoder _decoder;

  /// Stable identifier this installation announces to hosts.
  final String clientId;

  /// Name this device announces to hosts.
  final String clientName;

  /// Platform this device announces to hosts.
  final String platform;

  StreamSubscription<List<DiscoveredHost>>? _hostsSubscription;
  StreamSubscription<Duration>? _latencySubscription;
  StreamSubscription<DisplayConfigMessage>? _configSubscription;
  StreamSubscription<VideoFrameMessage>? _frameSubscription;
  StreamSubscription<bool>? _permissionSubscription;
  StreamSubscription<CursorShapeMessage>? _shapeSubscription;
  StreamSubscription<CursorPositionMessage>? _positionSubscription;
  Timer? _fpsTimer;
  Timer? _statsTimer;
  int _framesThisSecond = 0;
  int _bytesThisSecond = 0;
  DateTime _lastKeyFrameRequest = DateTime.fromMillisecondsSinceEpoch(0);
  int _decoderGeneration = 0;
  HostSession? _session;
  PairingPrompt? _prompt;
  int _attempt = 0;
  int _screenWidth = 0;
  int _screenHeight = 0;
  bool _disposed = false;

  ConnectionStatus status = ConnectionStatus.idle;
  List<DiscoveredHost> hosts = const [];

  /// Platform error text when browsing the network could not start.
  String? discoveryError;

  /// Host being connected to, connected to, or last tried. Null before the
  /// first attempt and after [dismissProblem].
  Uri? target;

  /// Display name of [target] when it came from discovery.
  String? targetName;

  /// Name the host reported in HelloAck.
  String? connectedHostName;
  Duration? latency;

  /// While pairing: the host's name, and how many wrong PINs remain.
  String? pairingHostName;
  int pinAttemptsLeft = 0;

  /// While pairing: the last PIN entered was wrong.
  bool lastPinWrong = false;

  /// While pairing: a PIN is on its way to the host.
  bool pinPending = false;

  /// Texture showing the host's screen, once the decoder runs.
  int? textureId;

  /// Picture size of the stream, from DisplayConfig.
  DisplayConfigMessage? video;

  /// Pictures shown in the last second.
  int? videoFps;

  /// Video bitrate received in the last second, megabits per second.
  double? videoMbps;

  /// When the current session started.
  DateTime? connectedSince;

  /// Pictures shown and video bytes received during the current session.
  int framesShown = 0;
  int videoBytes = 0;

  /// Last [historyLength] seconds: round-trip latency (ms, null before the
  /// first measurement), pictures per second, megabits per second.
  final List<double?> latencyHistory = [];
  final List<double> fpsHistory = [];
  final List<double> mbpsHistory = [];

  /// The host lets this client control it.
  bool inputAllowed = false;

  /// Image of the host's mouse pointer; null before the host sent one.
  CursorShapeMessage? cursorShape;

  /// Position of the host's pointer. Separate from [notifyListeners] because
  /// it changes up to 120 times a second.
  final cursorPosition = ValueNotifier<CursorPositionMessage?>(null);

  /// Input events sent during the current session.
  int inputSent = 0;

  /// The host streams but this platform cannot decode yet (web).
  bool get videoUnsupported => !_decoder.isSupported;

  /// Why the last attempt failed or the last session ended; null when fine.
  ConnectionProblem? problem;

  bool get discoverySupported => _discovery.isSupported;

  Future<void> startDiscovery() async {
    if (!_discovery.isSupported || _hostsSubscription != null) {
      return;
    }
    _hostsSubscription = _discovery.hosts.listen((found) {
      hosts = found;
      _notify();
    });
    try {
      await _discovery.start();
    } on Object catch (e) {
      discoveryError = '$e';
      _notify();
    }
  }

  /// Connects with a pairing link from the host's QR code: tries its
  /// addresses in order until one answers, and enters its PIN if the host
  /// asks to pair. [screenWidth] and [screenHeight] are physical pixels.
  Future<void> connectLink(PairingLink link, {required int screenWidth, required int screenHeight}) async {
    final uris = link.uris;
    for (final (index, uri) in uris.indexed) {
      await connect(
        uri,
        name: link.hostName.isEmpty ? null : link.hostName,
        screenWidth: screenWidth,
        screenHeight: screenHeight,
        pin: link.pin.isEmpty ? null : link.pin,
        certificate: link.certificate.isEmpty ? null : link.certificate,
      );
      final failed = problem;
      final unreachable =
          failed is ConnectFailed &&
          (failed.kind == ConnectionFailure.unreachable || failed.kind == ConnectionFailure.timeout);
      if (status != ConnectionStatus.idle || !unreachable || index == uris.length - 1) {
        return;
      }
    }
  }

  /// [screenWidth] and [screenHeight] are physical pixels. When [pin] is
  /// given it is sent as soon as the host asks to pair.
  Future<void> connect(
    Uri uri, {
    String? name,
    required int screenWidth,
    required int screenHeight,
    String? pin,
    String? certificate,
  }) async {
    if (status != ConnectionStatus.idle) {
      return;
    }
    final attempt = ++_attempt;
    _screenWidth = screenWidth;
    _screenHeight = screenHeight;
    target = uri;
    targetName = name;
    problem = null;
    status = ConnectionStatus.connecting;
    _notify();

    final hello = HelloMessage(
      protocolVersion: ProtocolInfo.version,
      clientId: clientId,
      clientName: clientName,
      platform: platform,
      screenWidth: screenWidth,
      screenHeight: screenHeight,
      codecs: const ['h264'],
    );

    var autoPinSent = false;
    void onPairing(PairingPrompt prompt) {
      if (attempt != _attempt || _disposed) {
        prompt.cancel();
        return;
      }
      _prompt = prompt;
      pairingHostName = prompt.hostName;
      pairingApprovalOnly = prompt.approvalOnly;
      pairingCertificate = prompt.certificate;
      pinAttemptsLeft = prompt.attemptsLeft;
      lastPinWrong = false;
      pinPending = false;
      status = ConnectionStatus.pairing;
      _notify();
      if (pin != null && !autoPinSent && !prompt.approvalOnly) {
        autoPinSent = true;
        unawaited(submitPin(pin));
      }
    }

    final HostSession session;
    try {
      session = await _connector(uri, hello, onPairing, certificate);
    } on ConnectionRejectedException catch (e) {
      if (attempt == _attempt) {
        _toIdle(ConnectRejected(reason: e.reason, hostMessage: e.message, hostProtocolVersion: e.hostProtocolVersion));
      }
      return;
    } on ConnectionFailedException catch (e) {
      if (attempt == _attempt) {
        _toIdle(e.kind == ConnectionFailure.cancelled ? null : ConnectFailed(e.kind, hostId: e.hostId));
      }
      return;
    }

    if (_disposed || attempt != _attempt) {
      // Cancelled while the handshake was in flight.
      unawaited(session.close());
      return;
    }

    _clearPairing();
    _endReconnect();
    _session = session;
    connectedHostName = session.hostName;
    latency = null;
    connectedSince = DateTime.now();
    framesShown = 0;
    videoBytes = 0;
    latencyHistory.clear();
    fpsHistory.clear();
    mbpsHistory.clear();
    status = ConnectionStatus.connected;
    onConnected?.call(session.hostName, uri);
    _statsTimer = Timer.periodic(const Duration(seconds: 1), (_) => _sample());
    _latencySubscription = session.latency.listen((value) {
      latency = value;
      _notify();
    });
    _startVideo(session);
    inputAllowed = session.inputAllowed;
    cursorShape = session.cursorShape;
    cursorPosition.value = session.cursorPosition;
    inputSent = 0;
    _permissionSubscription = session.inputPermission.listen((allowed) {
      inputAllowed = allowed;
      _notify();
    });
    _shapeSubscription = session.cursorShapes.listen((shape) {
      cursorShape = shape;
      _notify();
    });
    _positionSubscription = session.cursorPositions.listen((position) => cursorPosition.value = position);
    unawaited(
      session.closed.then((end) {
        if (!identical(_session, session)) {
          return;
        }
        // The host went away or the network dropped: try to get the session back.
        // Not when the host sent this device away, or the data was not understood.
        final transient = end == SessionEnd.hostClosed || end == SessionEnd.connectionLost;
        if (transient && (shouldReconnect?.call() ?? true)) {
          _toIdle(null);
          _beginReconnect(end);
        } else {
          _toIdle(end == SessionEnd.userDisconnected ? null : SessionEnded(end));
        }
      }),
    );
    _notify();
  }

  /// This device's screen in physical pixels, from the connected screen as
  /// it is laid out; a change (rotation) is sent to the host, which turns a
  /// virtual monitor made for this device with it. Also used by the next
  /// connection's Hello.
  void reportScreenSize(int width, int height) {
    if (width <= 0 || height <= 0 || (width == _screenWidth && height == _screenHeight)) {
      return;
    }
    _screenWidth = width;
    _screenHeight = height;
    _session?.sendClientDisplay(width, height);
  }

  /// Sends one input event to the host when it allows input.
  void sendInput(InputEventMessage event) {
    final session = _session;
    if (session != null && inputAllowed) {
      session.sendInput(event);
      inputSent++;
    }
  }

  /// Sends the PIN shown on the host. A wrong PIN updates [pinAttemptsLeft];
  /// a right one completes the connection.
  Future<void> submitPin(String pin) async {
    final prompt = _prompt;
    if (prompt == null || pinPending) {
      return;
    }
    pinPending = true;
    lastPinWrong = false;
    _notify();

    final attemptsLeft = await prompt.submitPin(pin);
    if (!identical(_prompt, prompt)) {
      return; // Paired, rejected or cancelled meanwhile.
    }
    pinPending = false;
    if (attemptsLeft != null) {
      pinAttemptsLeft = attemptsLeft;
      lastPinWrong = true;
    }
    _notify();
  }

  /// After [ConnectionFailure.certificateChanged]: forgets what this client
  /// knew about the host and connects again, which pairs anew.
  Future<void> forgetHostAndRetry() async {
    final failed = problem;
    if (failed is ConnectFailed && failed.hostId != null) {
      await forgetHost?.call(failed.hostId!);
      await retry();
    }
  }

  /// While pairing: the device is known and only waits for the host user to accept.
  bool pairingApprovalOnly = false;

  /// Gets a full-resolution PNG of the host's screen and saves it as [name].
  Future<ScreenshotResult> takeScreenshot(String name) async {
    final png = await _session?.requestScreenshot();
    if (png == null) {
      return const ScreenshotResult(received: false);
    }
    final where = await saveImage?.call(png, name);
    return ScreenshotResult(received: true, savedTo: where);
  }

  /// Certificate fingerprint of the host asking to pair, for comparison with SpaceLink Host.
  String? pairingCertificate;

  /// Tries [target] again after a problem.
  Future<void> retry() async {
    final uri = target;
    if (uri != null && status == ConnectionStatus.idle) {
      await connect(uri, name: targetName, screenWidth: _screenWidth, screenHeight: _screenHeight);
    }
  }

  void _beginReconnect(SessionEnd end) {
    reconnecting = true;
    reconnectAttempt = 0;
    _droppedBecause = end;
    _reconnectWaited = Duration.zero;
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    final delay = reconnectDelays[reconnectAttempt.clamp(0, reconnectDelays.length - 1)];
    _reconnectWaited += delay;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, _tryReconnect);
    _notify();
  }

  Future<void> _tryReconnect() async {
    final uri = target;
    if (!reconnecting || uri == null || status != ConnectionStatus.idle || _disposed) {
      return;
    }
    reconnectAttempt++;
    await connect(uri, name: targetName, screenWidth: _screenWidth, screenHeight: _screenHeight);
    if (!reconnecting) {
      return; // Connected (which ends reconnecting), or cancelled meanwhile.
    }
    final failed = problem;
    final transient =
        failed is ConnectFailed &&
        (failed.kind == ConnectionFailure.unreachable || failed.kind == ConnectionFailure.timeout);
    if (status == ConnectionStatus.pairing) {
      // The host no longer knows this device: pairing takes over.
      _endReconnect();
    } else if (transient && _reconnectWaited < reconnectWindow) {
      problem = null;
      _scheduleReconnect();
    } else {
      // Given up, or a problem retrying cannot fix (refused, certificate changed).
      final end = _droppedBecause!;
      _endReconnect();
      if (transient) {
        problem = SessionEnded(end);
      }
      _notify();
    }
  }

  void _endReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    reconnecting = false;
    _droppedBecause = null;
  }

  /// Abandons the attempt in progress, including pairing and reconnecting.
  void cancel() {
    if (reconnecting && status == ConnectionStatus.idle) {
      _attempt++;
      _endReconnect();
      problem = null;
      target = null;
      targetName = null;
      _notify();
      return;
    }
    if (status == ConnectionStatus.connecting || status == ConnectionStatus.pairing) {
      _endReconnect();
      _attempt++;
      _prompt?.cancel();
      _toIdle(null);
      target = null;
      targetName = null;
      _notify();
    }
  }

  /// Clears [problem] and returns to host selection.
  void dismissProblem() {
    problem = null;
    target = null;
    targetName = null;
    _notify();
  }

  Future<void> disconnect() async {
    final session = _session;
    if (session == null) {
      return;
    }
    _toIdle(null);
    target = null;
    targetName = null;
    await session.close();
  }

  void _clearPairing() {
    _prompt = null;
    pairingHostName = null;
    pairingCertificate = null;
    pairingApprovalOnly = false;
    pinAttemptsLeft = 0;
    lastPinWrong = false;
    pinPending = false;
  }

  /// Runs the decoder for this session: (re)start on each DisplayConfig, feed frames, count pictures.
  void _startVideo(HostSession session) {
    if (!_decoder.isSupported) {
      return;
    }

    _configSubscription = session.displayConfigs.listen((config) => _restartDecoder(session, config));
    if (session.displayConfig case final config?) {
      unawaited(_restartDecoder(session, config));
    }

    _pictureLostSubscription = _decoder.pictureLost.listen((_) => _requestKeyFrame(session));
    _bufferSubscription = _decoder.bufferSizes.listen((buffer) {
      videoBuffer = buffer;
      _notify();
    });

    _frameSubscription = session.videoFrames.listen((frame) async {
      _bytesThisSecond += frame.data.length;
      videoBytes += frame.data.length;
      if (textureId == null) {
        return; // Decoder not ready; it asks for a key frame once it is.
      }
      final accepted = await _decoder.decode(frame);
      if (accepted) {
        _framesThisSecond++;
        framesShown++;
      } else {
        _requestKeyFrame(session);
      }
    });

    _fpsTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      videoFps = _framesThisSecond;
      _framesThisSecond = 0;
      _notify();
    });
  }

  /// Once a second while connected: appends to the performance history.
  void _sample() {
    videoMbps = _bytesThisSecond * 8 / 1e6;
    _bytesThisSecond = 0;
    void push<T>(List<T> list, T value) {
      list.add(value);
      if (list.length > historyLength) {
        list.removeAt(0);
      }
    }

    push(latencyHistory, latency == null ? null : latency!.inMicroseconds / 1000);
    push(fpsHistory, (videoFps ?? 0).toDouble());
    push(mbpsHistory, videoMbps!);
    _notify();
  }

  Future<void> _restartDecoder(HostSession session, DisplayConfigMessage config) async {
    final generation = ++_decoderGeneration;
    textureId = null;
    videoBuffer = null;
    video = config;
    _notify();
    try {
      final id = await _decoder.start(config);
      if (generation != _decoderGeneration || !identical(_session, session)) {
        return;
      }
      textureId = id;
      _notify();
      // Frames sent before the decoder was ready were dropped: start clean.
      _requestKeyFrame(session);
    } on Object {
      textureId = null;
      _notify();
    }
  }

  /// At most once a second, as the protocol asks. A request inside that
  /// second is sent when it ends instead of being dropped: after a lost
  /// picture on a still screen nothing else would bring one.
  void _requestKeyFrame(HostSession session) {
    final since = clock.now().difference(_lastKeyFrameRequest);
    const gap = Duration(seconds: 1);
    if (since >= gap) {
      _keyFrameRetry?.cancel();
      _keyFrameRetry = null;
      _lastKeyFrameRequest = clock.now();
      session.requestKeyFrame();
    } else {
      _keyFrameRetry ??= Timer(gap - since, () {
        _keyFrameRetry = null;
        if (identical(_session, session)) {
          _requestKeyFrame(session);
        }
      });
    }
  }

  Timer? _keyFrameRetry;
  StreamSubscription<void>? _pictureLostSubscription;
  StreamSubscription<DecodedBuffer>? _bufferSubscription;

  /// The decoder's buffer when it is padded beyond the picture; null otherwise.
  DecodedBuffer? videoBuffer;

  void _stopVideo() {
    _decoderGeneration++;
    unawaited(_configSubscription?.cancel());
    unawaited(_frameSubscription?.cancel());
    unawaited(_pictureLostSubscription?.cancel());
    unawaited(_bufferSubscription?.cancel());
    _bufferSubscription = null;
    videoBuffer = null;
    _keyFrameRetry?.cancel();
    _keyFrameRetry = null;
    _configSubscription = null;
    _frameSubscription = null;
    _pictureLostSubscription = null;
    _fpsTimer?.cancel();
    _fpsTimer = null;
    if (textureId != null) {
      unawaited(_decoder.stop());
    }
    textureId = null;
    video = null;
    videoFps = null;
    _framesThisSecond = 0;
  }

  void _stopStats() {
    _statsTimer?.cancel();
    _statsTimer = null;
    _bytesThisSecond = 0;
    videoMbps = null;
    connectedSince = null;
  }

  void _toIdle(ConnectionProblem? reason) {
    unawaited(_latencySubscription?.cancel());
    _latencySubscription = null;
    unawaited(_permissionSubscription?.cancel());
    unawaited(_shapeSubscription?.cancel());
    unawaited(_positionSubscription?.cancel());
    _permissionSubscription = null;
    _shapeSubscription = null;
    _positionSubscription = null;
    inputAllowed = false;
    cursorShape = null;
    if (!_disposed) {
      cursorPosition.value = null;
    }
    _stopVideo();
    _stopStats();
    _session = null;
    _clearPairing();
    connectedHostName = null;
    latency = null;
    status = ConnectionStatus.idle;
    problem = reason;
    _notify();
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    unawaited(_hostsSubscription?.cancel());
    unawaited(_latencySubscription?.cancel());
    _stopVideo();
    _stopStats();
    unawaited(_discovery.stop());
    _prompt?.cancel();
    unawaited(_session?.close());
    unawaited(_permissionSubscription?.cancel());
    unawaited(_shapeSubscription?.cancel());
    unawaited(_positionSubscription?.cancel());
    cursorPosition.dispose();
    super.dispose();
  }
}
