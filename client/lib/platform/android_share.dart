import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:nsd/nsd.dart' as nsd;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/protocol/messages.dart';
import '../core/protocol/pairing_link.dart';
import '../core/protocol_info.dart';
import '../features/share/share_controller.dart';
import '../host/host_trust.dart';
import '../host/phone_host.dart';
import 'system_services.dart';

/// [ShareController] on Android: the Dart [PhoneHost] serving over TLS, with
/// capture, encoding, input and the certificate from the `spacelink/share`
/// channels (android/.../ScreenSharePlugin.kt).
class AndroidShareController extends ShareController implements ScreenSource, InputSink {
  AndroidShareController() {
    _events = _eventChannel.receiveBroadcastStream().listen(_onEvent, onError: (Object _) {});
    unawaited(refreshControl());
  }

  static const _channel = MethodChannel('spacelink/share');
  static const _eventChannel = EventChannel('spacelink/share/events');
  static const _trustKey = 'phoneHost.trust';
  static const _askKey = 'phoneHost.askBeforeConnecting';
  static const _controlKey = 'phoneHost.allowControl';

  late final StreamSubscription<Object?> _events;
  final _prefs = SharedPreferencesAsync();
  final _frames = StreamController<VideoFrameMessage>.broadcast();
  final _formats = StreamController<ScreenFormat>.broadcast();

  ShareState _state = ShareState.idle;
  ShareProblem? _problem;
  String? _problemDetail;
  HostTrustStore? _trust;
  PhoneHost? _host;
  HttpServer? _server;
  nsd.Registration? _registration;
  ScreenFormat? _format;
  String _hostName = 'Android';
  List<String> _addresses = const [];
  String? _certificate;
  bool _controlAvailable = false;
  bool _allowControl = true;
  bool _askBeforeConnecting = true;

  @override
  ShareState get state => _state;

  @override
  ShareProblem? get problem => _problem;

  @override
  String? get problemDetail => _problemDetail;

  @override
  String get hostName => _hostName;

  @override
  List<String> get addresses => _addresses;

  @override
  int get port => ProtocolInfo.defaultPort;

  @override
  String? get certificate => _certificate;

  @override
  String? get pin => _host?.pairing.pin;

  @override
  PairingLink? get pairingLink {
    final host = _host;
    if (host == null || _addresses.isEmpty) {
      return null;
    }
    return PairingLink(
      addresses: _addresses,
      port: port,
      hostId: host.trust.hostId,
      hostName: _hostName,
      pin: host.pairing.pin,
      certificate: _certificate ?? '',
    );
  }

  @override
  List<ViewerInfo> get viewers => _host?.viewers ?? const [];

  @override
  List<PendingRequest> get pending => _host?.pairing.pending ?? const [];

  @override
  List<TrustedDevice> get devices => _trust?.devices ?? const [];

  @override
  bool get controlAvailable => _controlAvailable;

  @override
  bool get allowControl => _allowControl;

  @override
  set allowControl(bool value) {
    _allowControl = value;
    _host?.allowControl = value;
    unawaited(_prefs.setBool(_controlKey, value));
    notifyListeners();
  }

  @override
  bool get askBeforeConnecting => _askBeforeConnecting;

  @override
  set askBeforeConnecting(bool value) {
    _askBeforeConnecting = value;
    _host?.askBeforeConnecting = value;
    unawaited(_prefs.setBool(_askKey, value));
    notifyListeners();
  }

  @override
  Future<void> start() async {
    if (_state != ShareState.idle) {
      return;
    }
    _setState(ShareState.starting, problem: null);
    try {
      _askBeforeConnecting = await _prefs.getBool(_askKey) ?? true;
      _allowControl = await _prefs.getBool(_controlKey) ?? true;
      final trust = _trust ??= HostTrustStore.load(
        await _prefs.getString(_trustKey),
        (json) => _prefs.setString(_trustKey, json),
      );
      trust.addListener(notifyListeners);
      _hostName = await SystemInfo.deviceName() ?? 'Android';

      final pem = await _channel.invokeMapMethod<String, String>('certificate', {'hostId': trust.hostId});
      final cert = pem!['cert']!;
      _certificate = sha256.convert(_derOf(cert)).toString();
      final context = SecurityContext(withTrustedRoots: false)
        ..useCertificateChainBytes(utf8.encode(cert))
        ..usePrivateKeyBytes(utf8.encode(pem['key']!));

      final HttpServer server;
      try {
        server = await HttpServer.bindSecure(InternetAddress.anyIPv4, port, context);
      } on SocketException catch (e) {
        _fail(ShareProblem.portInUse, e.message);
        return;
      }

      final allowed = await _channel.invokeMethod<bool>('start', {'maxSize': 1280, 'fps': 30, 'bitrateKbps': 6000});
      if (allowed != true) {
        await server.close(force: true);
        _fail(ShareProblem.denied, null);
        return;
      }

      final host = PhoneHost(trust: trust, hostName: _hostName, screen: this, input: this)
        ..askBeforeConnecting = _askBeforeConnecting
        ..allowControl = _allowControl
        ..addListener(notifyListeners);
      host.pairing.addListener(notifyListeners);
      host.serve(server);
      _server = server;
      _host = host;
      _addresses = await _localAddresses();
      await _channel.invokeMethod<void>('setSharing', {'on': true});
      _setState(ShareState.sharing);
      unawaited(_advertise());
    } on Object catch (e) {
      await _tearDown();
      _fail(ShareProblem.captureFailed, '$e');
    }
  }

  @override
  Future<void> stop() async {
    if (_state == ShareState.idle) {
      return;
    }
    await _tearDown();
    _setState(ShareState.idle);
  }

  Future<void> _tearDown() async {
    final host = _host;
    _host = null;
    _format = null;
    if (host != null) {
      host.pairing.removeListener(notifyListeners);
      host.removeListener(notifyListeners);
      await host.close();
    }
    await _server?.close(force: true);
    _server = null;
    final registration = _registration;
    _registration = null;
    if (registration != null) {
      await nsd.unregister(registration).catchError((Object _) {});
    }
    try {
      await _channel.invokeMethod<void>('stop');
    } on Object {
      // Nothing was capturing.
    }
  }

  @override
  void approve(int requestId) => _host?.pairing.approve(requestId);

  @override
  void reject(int requestId) => _host?.pairing.reject(requestId);

  @override
  void disconnect(int viewerId) => _host?.disconnect(viewerId);

  @override
  void forget(String clientId) => _trust?.forget(clientId);

  @override
  Future<void> openControlSettings() => _channel.invokeMethod<void>('openControlSettings');

  @override
  Future<void> refreshControl() async {
    try {
      _controlAvailable = await _channel.invokeMethod<bool>('controlAvailable') ?? false;
    } on MissingPluginException {
      _controlAvailable = false;
    }
    _host?.updateInputPermission();
    notifyListeners();
  }

  // ScreenSource

  @override
  ScreenFormat? get format => _format;

  @override
  Stream<ScreenFormat> get formats => _formats.stream;

  @override
  Stream<VideoFrameMessage> get frames => _frames.stream;

  @override
  void requestKeyFrame() => unawaited(_channel.invokeMethod<void>('keyFrame').catchError((Object _) {}));

  // InputSink

  @override
  bool get available => _controlAvailable;

  @override
  void handle(int session, InputEventMessage event) => unawaited(
    _channel.invokeMethod<void>('input', {'session': session, 'event': event.toJson()}).catchError((Object _) {}),
  );

  @override
  void release(int session) =>
      unawaited(_channel.invokeMethod<void>('release', {'session': session}).catchError((Object _) {}));

  void _onEvent(Object? event) {
    if (event is! Map) {
      return;
    }
    switch (event['type']) {
      case 'frame':
        _frames.add(
          VideoFrameMessage(
            isKeyFrame: event['key'] as bool,
            timestampMicroseconds: (event['timeUs'] as num).toInt(),
            data: event['data'] as Uint8List,
          ),
        );
      case 'format':
        final format = ScreenFormat(
          width: event['width'] as int,
          height: event['height'] as int,
          framesPerSecond: event['fps'] as int,
          bitrateKbps: event['bitrateKbps'] as int,
          name: _hostName,
        );
        _format = format;
        _formats.add(format);
      case 'stopped':
        if (_state != ShareState.idle) {
          final reason = event['reason'] as String? ?? '';
          unawaited(
            _tearDown().then(
              (_) => _fail(
                reason == 'projection_stopped' ? ShareProblem.stoppedBySystem : ShareProblem.captureFailed,
                reason,
              ),
            ),
          );
        }
      case 'control':
        _controlAvailable = event['available'] as bool? ?? false;
        _host?.updateInputPermission();
        notifyListeners();
    }
  }

  Future<void> _advertise() async {
    try {
      var name = _hostName.replaceAll('.', '-');
      while (utf8.encode(name).length > 63) {
        name = name.substring(0, name.length - 1);
      }
      _registration = await nsd.register(
        nsd.Service(
          name: name,
          type: ProtocolInfo.mdnsServiceType,
          port: port,
          txt: {'v': utf8.encode('${ProtocolInfo.version}')},
        ),
      );
    } on Object {
      // Discovery is a convenience; devices can still connect by address or QR code.
    }
  }

  void _setState(ShareState state, {ShareProblem? problem}) {
    _state = state;
    _problem = problem;
    if (problem == null) {
      _problemDetail = null;
    }
    unawaited(_channel.invokeMethod<void>('setSharing', {'on': state == ShareState.sharing}).catchError((Object _) {}));
    notifyListeners();
  }

  void _fail(ShareProblem problem, String? detail) {
    _problemDetail = detail;
    _setState(ShareState.idle, problem: problem);
  }

  @override
  void dispose() {
    unawaited(_events.cancel());
    unawaited(_tearDown());
    unawaited(_frames.close());
    unawaited(_formats.close());
    super.dispose();
  }

  static List<int> _derOf(String pem) =>
      base64.decode(pem.split('\n').where((line) => line.isNotEmpty && !line.startsWith('-----')).join());

  /// IPv4 addresses of this phone, Wi-Fi first.
  static Future<List<String>> _localAddresses() async {
    final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
    int rank(NetworkInterface i) =>
        i.name.startsWith('wlan') ? 0 : (i.name.startsWith('rndis') || i.name.startsWith('usb') ? 1 : 2);
    interfaces.sort((a, b) => rank(a).compareTo(rank(b)));
    return [
      for (final i in interfaces)
        for (final a in i.addresses)
          if (!a.isLoopback && !a.isLinkLocal) a.address,
    ];
  }
}
