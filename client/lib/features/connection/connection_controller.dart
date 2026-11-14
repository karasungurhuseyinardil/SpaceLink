import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/discovery/host_discovery.dart';
import '../../core/protocol/messages.dart';
import '../../core/protocol_info.dart';
import '../../core/session/host_connection.dart';

enum ConnectionStatus { idle, connecting, pairing, connected }

/// Why there is no session: the last attempt failed, or the last session
/// ended without the user asking. Presented by the UI in the user's language.
sealed class ConnectionProblem {
  const ConnectionProblem();
}

/// The host could not be reached or did not behave like a SpaceLink host.
class ConnectFailed extends ConnectionProblem {
  const ConnectFailed(this.kind);

  final ConnectionFailure kind;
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
  });

  final HostDiscovery _discovery;
  final HostConnector _connector;

  /// Stable identifier this installation announces to hosts.
  final String clientId;

  /// Name this device announces to hosts.
  final String clientName;

  /// Platform this device announces to hosts.
  final String platform;

  StreamSubscription<List<DiscoveredHost>>? _hostsSubscription;
  StreamSubscription<Duration>? _latencySubscription;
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

  /// [screenWidth] and [screenHeight] are physical pixels.
  Future<void> connect(Uri uri, {String? name, required int screenWidth, required int screenHeight}) async {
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

    void onPairing(PairingPrompt prompt) {
      if (attempt != _attempt || _disposed) {
        prompt.cancel();
        return;
      }
      _prompt = prompt;
      pairingHostName = prompt.hostName;
      pinAttemptsLeft = prompt.attemptsLeft;
      lastPinWrong = false;
      pinPending = false;
      status = ConnectionStatus.pairing;
      _notify();
    }

    final HostSession session;
    try {
      session = await _connector(uri, hello, onPairing);
    } on ConnectionRejectedException catch (e) {
      if (attempt == _attempt) {
        _toIdle(
          ConnectRejected(reason: e.reason, hostMessage: e.message, hostProtocolVersion: e.hostProtocolVersion),
        );
      }
      return;
    } on ConnectionFailedException catch (e) {
      if (attempt == _attempt) {
        _toIdle(e.kind == ConnectionFailure.cancelled ? null : ConnectFailed(e.kind));
      }
      return;
    }

    if (_disposed || attempt != _attempt) {
      // Cancelled while the handshake was in flight.
      unawaited(session.close());
      return;
    }

    _clearPairing();
    _session = session;
    connectedHostName = session.hostName;
    latency = null;
    status = ConnectionStatus.connected;
    _latencySubscription = session.latency.listen((value) {
      latency = value;
      _notify();
    });
    unawaited(
      session.closed.then((end) {
        if (identical(_session, session)) {
          _toIdle(end == SessionEnd.userDisconnected ? null : SessionEnded(end));
        }
      }),
    );
    _notify();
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

  /// Tries [target] again after a problem.
  Future<void> retry() async {
    final uri = target;
    if (uri != null && status == ConnectionStatus.idle) {
      await connect(uri, name: targetName, screenWidth: _screenWidth, screenHeight: _screenHeight);
    }
  }

  /// Abandons the attempt in progress, including pairing.
  void cancel() {
    if (status == ConnectionStatus.connecting || status == ConnectionStatus.pairing) {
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
    pinAttemptsLeft = 0;
    lastPinWrong = false;
    pinPending = false;
  }

  void _toIdle(ConnectionProblem? reason) {
    unawaited(_latencySubscription?.cancel());
    _latencySubscription = null;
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
    unawaited(_hostsSubscription?.cancel());
    unawaited(_latencySubscription?.cancel());
    unawaited(_discovery.stop());
    _prompt?.cancel();
    unawaited(_session?.close());
    super.dispose();
  }
}
