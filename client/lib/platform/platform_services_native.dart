import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:nsd/nsd.dart' as nsd;

import '../core/discovery/host_discovery.dart';
import '../core/protocol_info.dart';
import '../core/video/video_decoder.dart';
import 'channel_video_decoder.dart';
import 'android_share.dart';
import '../features/share/share_controller.dart';

export 'network_diagnosis_native.dart';
export 'secure_channel_native.dart';

HostDiscovery createHostDiscovery() => _NsdHostDiscovery();

/// Native decoders exist for Android and Windows.
VideoDecoder createVideoDecoder() =>
    Platform.isAndroid || Platform.isWindows ? ChannelVideoDecoder() : const UnsupportedVideoDecoder();

/// Name of the platform decoder [createVideoDecoder] uses, or null.
String? videoDecoderName() => Platform.isAndroid
    ? 'Android MediaCodec'
    : Platform.isWindows
    ? 'Windows Media Foundation'
    : null;

/// Saves a screenshot where the user finds pictures: the gallery
/// (Pictures/SpaceLink) on Android, Pictures\\SpaceLink on Windows. Returns
/// where it went, or null where saving is not supported yet.
Future<String?> saveScreenshot(List<int> png, String name) async {
  if (Platform.isAndroid) {
    try {
      return await const MethodChannel(
        'spacelink/system',
      ).invokeMethod<String>('saveImage', {'bytes': Uint8List.fromList(png), 'name': name});
    } on Object {
      return null;
    }
  }
  if (Platform.isWindows) {
    final home = Platform.environment['USERPROFILE'];
    if (home == null) {
      return null;
    }
    final folder = Directory('$home\\Pictures\\SpaceLink');
    await folder.create(recursive: true);
    final file = File('${folder.path}\\$name');
    await file.writeAsBytes(png);
    return file.path;
  }
  return null;
}

/// The decoded picture of texture [id].
Widget videoView(int id) => Texture(textureId: id, filterQuality: FilterQuality.medium);

/// Network name of this device, or null when the OS gives nothing useful
/// (Android reports "localhost").
String? deviceName() {
  final name = Platform.localHostname;
  return name.isEmpty || name == 'localhost' ? null : name;
}

/// mDNS / DNS-SD browsing through the operating system's own service
/// (Android NsdManager, Windows DNS-SD).
class _NsdHostDiscovery implements HostDiscovery {
  final _hosts = StreamController<List<DiscoveredHost>>.broadcast();
  nsd.Discovery? _discovery;

  @override
  bool get isSupported => true;

  @override
  Stream<List<DiscoveredHost>> get hosts => _hosts.stream;

  @override
  Future<void> start() async {
    if (_discovery != null) {
      return;
    }
    final discovery = await nsd.startDiscovery(ProtocolInfo.mdnsServiceType, ipLookupType: nsd.IpLookupType.any);
    _discovery = discovery;
    discovery.addListener(_publish);
    _publish();
  }

  @override
  Future<void> stop() async {
    final discovery = _discovery;
    if (discovery == null) {
      return;
    }
    _discovery = null;
    discovery.removeListener(_publish);
    await nsd.stopDiscovery(discovery);
  }

  void _publish() {
    final services = _discovery?.services ?? const <nsd.Service>[];
    _hosts.add([for (final service in services) ?_toHost(service)]);
  }

  static DiscoveredHost? _toHost(nsd.Service service) {
    final port = service.port;
    final address = _bestAddress(service);
    if (port == null || address == null) {
      return null; // Not resolved yet.
    }
    return DiscoveredHost(name: service.name ?? address, address: address, port: port);
  }

  /// Prefers IPv4: link-local IPv6 needs a scope id that a URI cannot carry,
  /// and ".local" names do not resolve on older Android.
  static String? _bestAddress(nsd.Service service) {
    final addresses = service.addresses ?? const <InternetAddress>[];
    for (final address in addresses) {
      if (address.type == InternetAddressType.IPv4) {
        return address.address;
      }
    }
    for (final address in addresses) {
      if (!address.isLinkLocal) {
        return address.address;
      }
    }
    return service.host;
  }
}

/// This device as a SpaceLink host; Android only.
ShareController? createShareController() => Platform.isAndroid ? AndroidShareController() : null;
