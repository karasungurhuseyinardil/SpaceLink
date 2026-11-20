import 'dart:async';
import 'dart:io';


import '../core/diagnosis/network_diagnosis.dart';
import 'secure_channel_native.dart';

/// Checks, in order, why a host might be unreachable: same network, name,
/// TCP port, and whether SpaceLink answers there.
Future<List<DiagnosisResult>> diagnoseNetwork(Uri host) async {
  const timeout = Duration(seconds: 3);
  final results = <DiagnosisResult>[];

  // Same network: compare this device's IPv4 /24 ranges with the host address.
  final target = InternetAddress.tryParse(host.host);
  final locals = <String>[];
  try {
    for (final interface in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
      locals.addAll(interface.addresses.map((a) => a.address));
    }
  } on SocketException {
    // No interfaces readable; the check reports nothing found.
  }
  if (target != null && target.type == InternetAddressType.IPv4) {
    final prefix = _prefix(target.address);
    final match = locals.any((local) => _prefix(local) == prefix);
    results.add(
      DiagnosisResult(DiagnosisCheck.sameNetwork, ok: match, detail: locals.isEmpty ? '—' : locals.join(', ')),
    );
  } else {
    results.add(DiagnosisResult(DiagnosisCheck.sameNetwork, ok: locals.isNotEmpty, detail: locals.join(', ')));
  }

  // Name resolution (instant for IP literals).
  InternetAddress? address = target;
  if (address == null) {
    try {
      final found = await InternetAddress.lookup(host.host).timeout(timeout);
      address = found.firstOrNull;
      results.add(DiagnosisResult(DiagnosisCheck.resolve, ok: address != null, detail: address?.address ?? ''));
    } on Object catch (e) {
      results.add(DiagnosisResult(DiagnosisCheck.resolve, ok: false, detail: '$e'));
    }
  } else {
    results.add(DiagnosisResult(DiagnosisCheck.resolve, ok: true, detail: address.address));
  }

  // TCP port.
  if (address != null) {
    final clock = Stopwatch()..start();
    try {
      final socket = await Socket.connect(address, host.port, timeout: timeout);
      socket.destroy();
      results.add(DiagnosisResult(DiagnosisCheck.port, ok: true, detail: '${clock.elapsedMilliseconds} ms'));
    } on Object catch (e) {
      results.add(DiagnosisResult(DiagnosisCheck.port, ok: false, detail: e is SocketException ? e.message : '$e'));
    }
  } else {
    results.add(const DiagnosisResult(DiagnosisCheck.port, ok: false));
  }

  // WebSocket upgrade: something that speaks SpaceLink's transport is listening.
  try {
    // Same TLS connection as the app: the host's self-signed certificate is accepted here.
    final channel = openHostChannel(host).channel;
    await channel.ready.timeout(timeout);
    await channel.sink.close();
    results.add(const DiagnosisResult(DiagnosisCheck.webSocket, ok: true));
  } on Object catch (e) {
    results.add(DiagnosisResult(DiagnosisCheck.webSocket, ok: false, detail: '$e'.split('\n').first));
  }

  return results;
}

String _prefix(String ipv4) => ipv4.substring(0, ipv4.lastIndexOf('.'));
