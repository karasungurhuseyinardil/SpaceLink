/// What the host's QR code holds: where to reach it and the PIN shown next to
/// it, so this client can connect and pair in one step. See docs/PROTOCOL.md
/// "Pairing link". The C# counterpart is host/src/SpaceLink.Protocol/PairingLink.cs.
class PairingLink {
  const PairingLink({
    required this.addresses,
    required this.port,
    required this.hostId,
    required this.hostName,
    required this.pin,
    this.certificate = '',
  });

  static const scheme = 'spacelink';
  static const formatVersion = 1;

  /// IPv4 addresses to try, most likely first.
  final List<String> addresses;
  final int port;
  final String hostId;
  final String hostName;
  final String pin;

  /// SHA-256 of the host's TLS certificate (lowercase hex); empty when unknown.
  final String certificate;

  /// WebSocket address for each of [addresses].
  List<Uri> get uris => [for (final a in addresses) Uri(scheme: 'wss', host: a, port: port, path: '/')];

  /// Reads a link; null when it is not a SpaceLink pairing link this version understands.
  static PairingLink? tryParse(String text) {
    final uri = Uri.tryParse(text.trim());
    if (uri == null || uri.scheme != scheme || uri.host != 'pair') {
      return null;
    }
    final query = <String, String>{};
    for (final part in uri.query.split('&')) {
      final equals = part.indexOf('=');
      if (equals > 0) {
        query[part.substring(0, equals)] = part.substring(equals + 1);
      }
    }
    final port = int.tryParse(query['p'] ?? '');
    final addresses = (query['a'] ?? '').split(',').where((a) => a.isNotEmpty).map(Uri.decodeComponent).toList();
    if (query['v'] != '$formatVersion' || port == null || port < 1 || port > 65535 || addresses.isEmpty) {
      return null;
    }
    String get(String key) => Uri.decodeComponent(query[key] ?? '');
    return PairingLink(
      addresses: addresses,
      port: port,
      hostId: get('id'),
      hostName: get('n'),
      pin: get('pin'),
      certificate: get('f').toLowerCase(),
    );
  }

  /// The link as text, parameters in a fixed order.
  @override
  String toString() =>
      '$scheme://pair?v=$formatVersion&id=${_escape(hostId)}&n=${_escape(hostName)}'
      '&a=${addresses.map(_escape).join(',')}&p=$port&pin=${_escape(pin)}'
      '${certificate.isEmpty ? '' : '&f=${_escape(certificate)}'}';

  /// Percent-encodes all but RFC 3986 unreserved characters, as .NET's
  /// Uri.EscapeDataString does; Dart's encodeComponent leaves !*'() as is.
  static String _escape(String value) => Uri.encodeComponent(value).replaceAllMapped(
    RegExp(r"[!*'()]"),
    (m) => '%${m[0]!.codeUnitAt(0).toRadixString(16).toUpperCase()}',
  );
}
