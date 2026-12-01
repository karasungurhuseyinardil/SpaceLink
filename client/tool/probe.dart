// Connects to a running SpaceLink host with the client's real connection
// code and prints the handshake result and a few latency samples.
//
//   dart run tool/probe.dart [host:port] [--version N] [--samples N] [--pin PIN] [--certificate SHA256]
//                            [--screen WIDTHxHEIGHT] [--hold SECONDS] [--save FILE] [--tap X,Y]
//
// --screen is the screen size the probe reports (a phone held upright: 1080x2400);
// --hold keeps the session open that long, printing every DisplayConfig (which
// display the host gave it, and when that changes).
// --save FILE writes the received H.264 (Annex B) to FILE; --tap X,Y (0-65535) sends a
// touch tap once the session is open, to try a host's input. Video frames are counted
// and printed at the end (FRAMES total key bytes).
//
// Connects over TLS (wss://) like the app and prints the certificate's SHA-256.
//
// The probe is a new, unpaired client each run. When the host asks to pair it
// sends --pin if given, otherwise it waits for the host user to approve.
//
// Exit code: 0 connected, 2 rejected by host, 1 could not connect.
// ignore_for_file: avoid_print
import 'dart:io';

import 'package:spacelink_client/core/discovery/host_discovery.dart';
import 'package:spacelink_client/core/protocol/messages.dart';
import 'package:spacelink_client/core/protocol_info.dart';
import 'package:spacelink_client/core/session/credentials.dart';
import 'package:spacelink_client/core/session/host_channel.dart';
import 'package:spacelink_client/core/session/host_connection.dart';
import 'package:spacelink_client/platform/secure_channel_native.dart';

Future<void> main(List<String> args) async {
  var address = '127.0.0.1';
  var version = ProtocolInfo.version;
  var samples = 3;
  String? pin;
  String? certificate;
  var screenWidth = 1920;
  var screenHeight = 1080;
  var hold = 0;
  String? save;
  List<int>? tap;
  for (var i = 0; i < args.length; i++) {
    switch (args[i]) {
      case '--version':
        version = int.parse(args[++i]);
      case '--samples':
        samples = int.parse(args[++i]);
      case '--pin':
        pin = args[++i];
      case '--certificate':
        certificate = args[++i];
      case '--screen':
        final size = args[++i].split('x');
        screenWidth = int.parse(size[0]);
        screenHeight = int.parse(size[1]);
      case '--hold':
        hold = int.parse(args[++i]);
      case '--save':
        save = args[++i];
      case '--tap':
        tap = args[++i].split(',').map(int.parse).toList();
      default:
        address = args[i];
    }
  }

  final uri = parseHostAddress(address);
  HostChannel? opened;
  if (uri == null) {
    print('Not a usable address: $address');
    exit(1);
  }

  final credentials = MemoryCredentialStore();
  final hello = HelloMessage(
    protocolVersion: version,
    clientId: credentials.clientId,
    clientName: 'probe (${Platform.localHostname})',
    platform: Platform.operatingSystem,
    screenWidth: screenWidth,
    screenHeight: screenHeight,
    codecs: const ['h264'],
  );

  try {
    final connection = await HostConnection.connect(
      uri,
      hello,
      credentials: credentials,
      onPairing: (prompt) async {
        print('PAIRING_REQUIRED host="${prompt.hostName}" attempts=${prompt.attemptsLeft}');
        if (pin == null) {
          print('WAITING for approval on the host');
          return;
        }
        final left = await prompt.submitPin(pin);
        print(left == null ? 'PIN sent' : 'PIN_WRONG attemptsLeft=$left');
      },
      pingInterval: const Duration(milliseconds: 500),
      expectedCertificate: certificate,
      open: (uri, {expectedCertificate}) => opened = openHostChannel(uri, expectedCertificate: expectedCertificate),
    );
    print('CERTIFICATE ${opened?.certificate}');
    print('CONNECTED host="${connection.hostName}" uri=$uri');
    void printDisplay(DisplayConfigMessage c) => print('DISPLAY "${c.displayName}" ${c.width}x${c.height}');
    if (connection.displayConfig case final config?) {
      printDisplay(config);
    }
    final displays = connection.displayConfigs.listen(printDisplay);
    final sink = save == null ? null : File(save).openWrite();
    var frames = 0;
    var keys = 0;
    var bytes = 0;
    final video = connection.videoFrames.listen((frame) {
      frames++;
      bytes += frame.data.length;
      if (frame.isKeyFrame) {
        keys++;
      }
      sink?.add(frame.data);
    });
    connection.inputPermission.listen((allowed) => print('INPUT ${allowed ? 'allowed' : 'not allowed'}'));
    if (tap != null) {
      for (final action in ['down', 'up']) {
        connection.sendInput(
          InputEventMessage(
            kind: 'pointer',
            device: 'touch',
            action: action,
            pointerId: 0,
            x: tap[0],
            y: tap[1],
            buttons: 0,
            pressure: 512,
            deltaX: 0,
            deltaY: 0,
            code: '',
            text: '',
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 60));
      }
      print('TAPPED ${tap[0]},${tap[1]}');
    }
    await for (final latency in connection.latency.take(samples)) {
      print('LATENCY ${(latency.inMicroseconds / 1000).toStringAsFixed(2)} ms');
    }
    if (hold > 0) {
      print('HOLDING ${hold}s');
      await Future<void>.delayed(Duration(seconds: hold));
    }
    await displays.cancel();
    await video.cancel();
    await sink?.close();
    print('FRAMES $frames key=$keys bytes=$bytes');
    await connection.close();
    print('CLOSED ${(await connection.closed).name}');
    exit(0);
  } on ConnectionRejectedException catch (e) {
    print('REJECTED reason=${e.reason} hostVersion=${e.hostProtocolVersion}');
    print('MESSAGE ${e.message}');
    exit(2);
  } on ConnectionFailedException catch (e) {
    print('FAILED ${e.kind.name}: ${e.message}');
    exit(1);
  }
}
