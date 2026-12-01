import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:spacelink_client/core/protocol/messages.dart';
import 'package:spacelink_client/core/protocol_info.dart';
import 'package:spacelink_client/core/session/credentials.dart';
import 'package:spacelink_client/core/session/host_channel.dart';
import 'package:spacelink_client/core/session/host_connection.dart';
import 'package:spacelink_client/host/host_trust.dart';
import 'package:spacelink_client/host/phone_host.dart';

/// The phone host (lib/host/) against the real client connection code over
/// loopback, without TLS (the app serves the same handler over TLS).
void main() {
  late HttpServer server;
  late PhoneHost host;
  late _FakeScreen screen;
  late _FakeInput input;
  late MemoryCredentialStore credentials;
  late String? savedTrust;

  HelloMessage hello({int version = ProtocolInfo.version}) => HelloMessage(
    protocolVersion: version,
    clientId: credentials.clientId,
    clientName: 'Viewer',
    platform: 'android',
    screenWidth: 1080,
    screenHeight: 2400,
    codecs: const ['h264'],
  );

  Uri uri() => Uri(scheme: 'ws', host: '127.0.0.1', port: server.port, path: '/');

  Future<HostConnection> connect({PairingHandler? onPairing, int version = ProtocolInfo.version}) =>
      HostConnection.connect(
        uri(),
        hello(version: version),
        credentials: credentials,
        onPairing: onPairing ?? (_) => fail('unexpected pairing'),
        open: openPlainChannel,
      );

  setUp(() async {
    savedTrust = null;
    screen = _FakeScreen();
    input = _FakeInput();
    credentials = MemoryCredentialStore(clientId: 'viewer-1');
    host = PhoneHost(
      trust: HostTrustStore.load(null, (json) async => savedTrust = json),
      hostName: 'Test Phone',
      screen: screen,
      input: input,
      pairingTimeout: const Duration(seconds: 2),
    )..askBeforeConnecting = false;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    host.serve(server);
  });

  tearDown(() async {
    await host.close();
    await screen.close();
  });

  test('a new device pairs with the PIN, gets the picture and its input arrives', () async {
    final connection = await connect(onPairing: (prompt) => prompt.submitPin(host.pairing.pin));
    expect(credentials.tokenFor(host.trust.hostId), isNotNull);
    expect(host.trust.devices.single.name, 'Viewer');
    expect(savedTrust, contains('viewer-1'));

    final config = await connection.displayConfigs.first;
    expect(config.width, 720);
    expect(await connection.inputPermission.first, isTrue);

    // A delta frame before the first key frame is not sent.
    final frames = connection.videoFrames.take(2).toList();
    await _until(() => host.viewers.length == 1);
    screen.emit(key: false);
    screen.emit(key: true);
    screen.emit(key: false);
    final received = await frames;
    expect(received.first.isKeyFrame, isTrue);
    expect(received.last.isKeyFrame, isFalse);

    connection.sendInput(
      const InputEventMessage(
        kind: 'pointer',
        device: 'touch',
        action: 'down',
        pointerId: 1,
        x: 100,
        y: 200,
        buttons: 0,
        pressure: 512,
        deltaX: 0,
        deltaY: 0,
        code: '',
        text: '',
      ),
    );
    await _until(() => input.events.isNotEmpty);
    expect(input.events.single.x, 100);

    await connection.close();
    await _until(() => host.viewers.isEmpty);
    expect(input.released, isNotEmpty);
  });

  test('a wrong PIN counts down and the right one still pairs', () async {
    final connection = await connect(
      onPairing: (prompt) async {
        final left = await prompt.submitPin('000000' == host.pairing.pin ? '111111' : '000000');
        expect(left, 4);
        await prompt.submitPin(host.pairing.pin);
      },
    );
    await connection.close();
  });

  test('the user can approve a new device instead of a PIN', () async {
    host.pairing.addListener(() {
      for (final request in host.pairing.pending) {
        host.pairing.approve(request.id);
      }
    });
    final connection = await connect(onPairing: (_) {});
    expect(host.trust.devices, hasLength(1));
    await connection.close();
  });

  test('a paired device waits for approval when asked, and a rejection ends it', () async {
    final first = await connect(onPairing: (prompt) => prompt.submitPin(host.pairing.pin));
    await first.close();
    await _until(() => host.viewers.isEmpty);

    host.askBeforeConnecting = true;
    host.pairing.addListener(() {
      for (final request in host.pairing.pending) {
        expect(request.knownDevice, isTrue);
        host.pairing.reject(request.id);
      }
    });
    await expectLater(connect(onPairing: (prompt) => expect(prompt.approvalOnly, isTrue)), throwsA(anything));
  });

  test('forgetting a device ends its session', () async {
    final connection = await connect(onPairing: (prompt) => prompt.submitPin(host.pairing.pin));
    await _until(() => host.viewers.length == 1);
    host.forget(credentials.clientId);
    expect(await connection.closed.timeout(const Duration(seconds: 5)), isNotNull);
    await _until(() => host.viewers.isEmpty);
  });

  test('without control the viewer is told input is not allowed', () async {
    host.allowControl = false;
    final connection = await connect(onPairing: (prompt) => prompt.submitPin(host.pairing.pin));
    expect(await connection.inputPermission.first, isFalse);
    await connection.close();
  });

  test('another protocol version is turned away', () async {
    await expectLater(connect(version: ProtocolInfo.version + 1), throwsA(isA<ConnectionRejectedException>()));
  });
}

Future<void> _until(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      fail('condition not met in time');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

class _FakeScreen implements ScreenSource {
  final _frames = StreamController<VideoFrameMessage>.broadcast();
  final _formats = StreamController<ScreenFormat>.broadcast();
  int keyFrameRequests = 0;
  int _time = 0;

  @override
  ScreenFormat? get format =>
      const ScreenFormat(width: 720, height: 1600, framesPerSecond: 30, bitrateKbps: 4000, name: 'Phone');

  @override
  Stream<ScreenFormat> get formats => _formats.stream;

  @override
  Stream<VideoFrameMessage> get frames => _frames.stream;

  @override
  void requestKeyFrame() => keyFrameRequests++;

  void emit({required bool key}) => _frames.add(
    VideoFrameMessage(
      isKeyFrame: key,
      timestampMicroseconds: _time += 33000,
      data: Uint8List.fromList([0, 0, 0, 1, 0x65]),
    ),
  );

  Future<void> close() async {
    await _frames.close();
    await _formats.close();
  }
}

class _FakeInput implements InputSink {
  final events = <InputEventMessage>[];
  final released = <int>[];

  @override
  bool get available => true;

  @override
  void handle(int session, InputEventMessage event) => events.add(event);

  @override
  void release(int session) => released.add(session);
}
