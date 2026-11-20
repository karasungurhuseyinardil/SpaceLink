import '../core/discovery/host_discovery.dart';
import '../core/video/video_decoder.dart';

export 'network_diagnosis_web.dart';
export 'secure_channel_web.dart';

/// Browsers cannot do mDNS; the user enters the host address instead.
HostDiscovery createHostDiscovery() => const _NoDiscovery();

/// Browsers decode with WebCodecs, which arrives in milestone 4.
VideoDecoder createVideoDecoder() => const UnsupportedVideoDecoder();

String? videoDecoderName() => null;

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
