import 'dart:async';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../core/diagnosis/network_diagnosis.dart';

/// Browsers cannot list interfaces or open raw sockets; only the WebSocket
/// check is possible.
Future<List<DiagnosisResult>> diagnoseNetwork(Uri host) async {
  try {
    final channel = WebSocketChannel.connect(host);
    await channel.ready.timeout(const Duration(seconds: 3));
    await channel.sink.close();
    return const [DiagnosisResult(DiagnosisCheck.webSocket, ok: true)];
  } on Object catch (e) {
    return [DiagnosisResult(DiagnosisCheck.webSocket, ok: false, detail: '$e'.split('\n').first)];
  }
}
