import 'package:web_socket_channel/web_socket_channel.dart';

/// An opening WebSocket to a host and what the TLS handshake showed of the
/// host's certificate. The secure implementation is in lib/platform/.
class HostChannel {
  HostChannel(this.channel);

  final WebSocketChannel channel;

  /// SHA-256 of the certificate the host presented (lowercase hex), once the
  /// handshake ran; null where the platform cannot tell (browsers) or the
  /// connection is not encrypted (tests).
  String? certificate;

  /// The host presented a certificate other than the expected one, and the
  /// connection was refused for it.
  bool rejectedCertificate = false;
}

/// Opens a channel to [uri]. When [expectedCertificate] is given, a host
/// presenting any other certificate is refused during the TLS handshake.
typedef HostChannelOpener = HostChannel Function(Uri uri, {String? expectedCertificate});

/// Plain [WebSocketChannel.connect]: no certificate information. Used by
/// tests against a local unencrypted server, and by browsers, which check
/// certificates themselves.
HostChannel openPlainChannel(Uri uri, {String? expectedCertificate}) => HostChannel(WebSocketChannel.connect(uri));
