import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import '../core/discovery/host_discovery.dart';
import '../core/video/video_decoder.dart';
import '../features/share/share_controller.dart';
import 'web_video_decoder.dart';

export 'network_diagnosis_web.dart';
export 'secure_channel_web.dart';

/// Browsers cannot do mDNS. When SpaceLink Host itself served this page
/// (https://host:port/), that host is listed; otherwise the user enters an
/// address.
HostDiscovery createHostDiscovery() => _OriginDiscovery();

/// WebCodecs, in secure contexts (https or localhost).
VideoDecoder createVideoDecoder() => WebVideoDecoder();

String? videoDecoderName() => 'WebCodecs';

/// Browsers do not expose a device name.
String? deviceName() => null;

/// Offers the screenshot as a download.
Future<String?> saveScreenshot(List<int> png, String name) async {
  final blob = web.Blob([Uint8List.fromList(png).toJS].toJS, web.BlobPropertyBag(type: 'image/png'));
  final url = web.URL.createObjectURL(blob);
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = name;
  link.click();
  web.URL.revokeObjectURL(url);
  return name;
}

/// The decoded picture of decoder [id]: its canvas.
Widget videoView(int id) => HtmlElementView(viewType: videoViewType(id));

/// Lists the host that served this page, if any.
class _OriginDiscovery implements HostDiscovery {
  final _hosts = StreamController<List<DiscoveredHost>>.broadcast();

  static DiscoveredHost? get _origin {
    final location = web.window.location;
    if (location.protocol != 'https:' || location.hostname.isEmpty) {
      return null;
    }
    final port = int.tryParse(location.port) ?? 443;
    return DiscoveredHost(name: location.hostname, address: location.hostname, port: port);
  }

  @override
  bool get isSupported => _origin != null;

  @override
  Stream<List<DiscoveredHost>> get hosts => _hosts.stream;

  @override
  Future<void> start() async {
    final origin = _origin;
    if (origin != null) {
      // After the listener is attached.
      scheduleMicrotask(() => _hosts.add([origin]));
    }
  }

  @override
  Future<void> stop() async {}
}

/// Browsers cannot share their device's screen as a host.
ShareController? createShareController() => null;
