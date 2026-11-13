import '../core/discovery/host_discovery.dart';

/// Browsers cannot do mDNS; the user enters the host address instead.
HostDiscovery createHostDiscovery() => const _NoDiscovery();

/// Browsers do not expose a device name.
String? deviceName() => null;

class _NoDiscovery implements HostDiscovery {
  const _NoDiscovery();

  @override
  bool get isSupported => false;

  @override
  Stream<List<DiscoveredHost>> get hosts => const Stream.empty();

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}
}
