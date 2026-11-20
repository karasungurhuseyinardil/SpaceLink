import '../protocol_info.dart';

/// A SpaceLink host found on the local network.
class DiscoveredHost {
  const DiscoveredHost({
    required this.name,
    required this.address,
    required this.port,
  });

  final String name;

  /// IP address or host name.
  final String address;
  final int port;

  Uri get uri => hostUri(address, port);
}

/// Finds hosts on the local network. Implementations live in lib/platform/.
abstract interface class HostDiscovery {
  /// False where the platform cannot browse the network (web browsers).
  bool get isSupported;

  /// Current set of hosts, re-emitted whenever it changes.
  Stream<List<DiscoveredHost>> get hosts;

  /// Starts browsing. Throws if the platform refuses.
  Future<void> start();

  Future<void> stop();
}

/// Secure WebSocket URI of a host (protocol v3 is TLS only). [address] may
/// be an IPv4/IPv6 literal or a name.
Uri hostUri(String address, int port) =>
    Uri(scheme: 'wss', host: address, port: port, path: '/');

/// Parses what a user types: `host`, `host:port`, `[v6]:port`, or a `ws://`
/// or `wss://` URI (both mean the secure connection). Returns null when it
/// is not a usable address.
Uri? parseHostAddress(String input) {
  final text = input.trim();
  if (text.isEmpty || text.contains(' ')) {
    return null;
  }
  final uri = Uri.tryParse(text.contains('://') ? text : 'ws://$text');
  if (uri == null || (uri.scheme != 'ws' && uri.scheme != 'wss') || uri.host.isEmpty) {
    return null;
  }
  return hostUri(uri.host, uri.hasPort ? uri.port : ProtocolInfo.defaultPort);
}
