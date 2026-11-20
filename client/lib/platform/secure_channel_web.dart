import 'package:web/web.dart' as web;

import '../core/session/host_channel.dart';

/// Browsers check the host's certificate themselves and do not show it to
/// the page, so nothing can be pinned here. The user lets the browser trust
/// the host once by opening it over https ([openTrustPage]).
HostChannel openHostChannel(Uri uri, {String? expectedCertificate}) => openPlainChannel(uri);

/// Opens https://host:port/ in a new tab, where the browser asks to trust
/// the host's certificate.
void openTrustPage(Uri host) =>
    web.window.open(Uri(scheme: 'https', host: host.host, port: host.port, path: '/').toString(), '_blank');
