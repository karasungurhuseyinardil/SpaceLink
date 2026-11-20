// Connects to a running SpaceLink host with the client's real connection
// code and prints the handshake result and a few latency samples.
//
//   dart run tool/probe.dart [host:port] [--version N] [--samples N] [--pin PIN] [--certificate SHA256]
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
    screenWidth: 1920,
    screenHeight: 1080,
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
    await for (final latency in connection.latency.take(samples)) {
      print('LATENCY ${(latency.inMicroseconds / 1000).toStringAsFixed(2)} ms');
    }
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
