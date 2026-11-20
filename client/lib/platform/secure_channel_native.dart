import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:web_socket_channel/io.dart';

import '../core/session/host_channel.dart';

/// wss:// with the host's self-signed certificate: no certificate authority
/// is consulted. The certificate's SHA-256 is recorded so the session can
/// compare it with the one pinned for that host, and checked right away
/// against [expectedCertificate] when a pairing link supplied one.
HostChannel openHostChannel(Uri uri, {String? expectedCertificate}) {
  late final HostChannel opened;
  final client = HttpClient(context: SecurityContext(withTrustedRoots: false))
    ..connectionTimeout = const Duration(seconds: 5)
    ..badCertificateCallback = (certificate, host, port) {
      final fingerprint = sha256.convert(certificate.der).toString();
      opened.certificate = fingerprint;
      if (expectedCertificate != null && expectedCertificate.isNotEmpty && fingerprint != expectedCertificate) {
        opened.rejectedCertificate = true;
        return false;
      }
      return true;
    };
  opened = HostChannel(IOWebSocketChannel.connect(uri, customClient: client));
  return opened;
}

/// Native clients pin the certificate themselves; there is no page to open.
void openTrustPage(Uri host) {}
