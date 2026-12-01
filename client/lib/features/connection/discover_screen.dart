import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/app_info.dart';
import '../../core/discovery/host_discovery.dart';
import '../../core/protocol_info.dart';
import '../../core/settings/client_settings.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/platform_services.dart';
import '../../platform/system_services.dart';
import '../../ui/sl_theme.dart';
import '../../ui/sl_widgets.dart';
import '../history/history_screen.dart';
import '../../core/protocol/pairing_link.dart';
import '../pairing/pairing_screen.dart';
import '../share/share_controller.dart';
import '../share/share_screen.dart';
import 'connection_controller.dart';

/// Width from which the two-column layout of the web design is used.
const double wideLayoutBreakpoint = 900;

/// Home: hosts found on the network and ways to connect.
/// Designs: mobile-01-discovery-home (narrow), web-01-connect-discovery (wide).
class DiscoverScreen extends StatelessWidget {
  const DiscoverScreen({
    super.key,
    required this.controller,
    required this.settings,
    required this.onOpenUsbGuide,
    required this.onConnectRecent,
    this.share,
    this.onOpenShare,
  });

  final ConnectionController controller;
  final ClientSettings settings;
  final VoidCallback onOpenUsbGuide;
  final void Function(RecentHost host) onConnectRecent;

  /// Sharing this device's screen (Android); null hides the entry.
  final ShareController? share;
  final VoidCallback? onOpenShare;

  @override
  Widget build(BuildContext context) {
    final shareCard = share == null || onOpenShare == null ? null : ShareCard(controller: share!, onTap: onOpenShare!);
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth >= wideLayoutBreakpoint
          ? _WideLayout(
              controller: controller,
              settings: settings,
              onConnectRecent: onConnectRecent,
              shareCard: shareCard,
            )
          : _NarrowLayout(controller: controller, onOpenUsbGuide: onOpenUsbGuide, shareCard: shareCard),
    );
  }
}

/// Starts a connection, announcing this screen's size in physical pixels.
void connectTo(BuildContext context, ConnectionController controller, Uri uri, {String? name}) {
  final size = View.of(context).physicalSize;
  controller.connect(uri, name: name, screenWidth: size.width.round(), screenHeight: size.height.round());
}

/// Connects with a pairing link, announcing this screen's size in physical pixels.
void connectLink(BuildContext context, ConnectionController controller, PairingLink link) {
  final size = View.of(context).physicalSize;
  controller.connectLink(link, screenWidth: size.width.round(), screenHeight: size.height.round());
}

/// Opens the QR scanner / pairing-link screen.
Future<void> openPairing(BuildContext context, ConnectionController controller) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => PairingScreen(
      onLink: (pairingContext, link) {
        Navigator.of(pairingContext).pop();
        connectLink(context, controller, link);
      },
      onManualAddress: (pairingContext) {
        Navigator.of(pairingContext).pop();
        showManualAddressSheet(context, controller);
      },
    ),
  ),
);

/// Opens the manual address sheet (narrow layout).
Future<void> showManualAddressSheet(BuildContext context, ConnectionController controller) {
  final l = AppLocalizations.of(context);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetContext) => Padding(
      padding: EdgeInsets.fromLTRB(
        SlSpace.margin,
        SlSpace.margin,
        SlSpace.margin,
        SlSpace.margin + MediaQuery.viewInsetsOf(sheetContext).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SlSectionHeader(icon: Icons.lan_outlined, title: l.manualTitle),
          const SizedBox(height: SlSpace.sm),
          Text(l.manualHelp, style: SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant)),
          const SizedBox(height: SlSpace.lg),
          ManualAddressForm(
            onConnect: (uri) {
              Navigator.of(sheetContext).pop();
              connectTo(context, controller, uri);
            },
          ),
        ],
      ),
    ),
  );
}

/// Host and port fields with a connect button. Used inline on wide layouts
/// and in the bottom sheet on narrow ones.
class ManualAddressForm extends StatefulWidget {
  const ManualAddressForm({super.key, required this.onConnect, this.wide = false});

  final ValueChanged<Uri> onConnect;
  final bool wide;

  @override
  State<ManualAddressForm> createState() => _ManualAddressFormState();
}

class _ManualAddressFormState extends State<ManualAddressForm> {
  final _host = TextEditingController();
  final _port = TextEditingController(text: '${ProtocolInfo.defaultPort}');
  String? _error;

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    super.dispose();
  }

  void _submit() {
    final l = AppLocalizations.of(context);
    final host = _host.text.trim();
    final port = int.tryParse(_port.text.trim());
    // A full "host:port" or "ws://" address typed into the host field wins
    // over the port field.
    final explicit = host.contains('://') || RegExp(r':\d+$').hasMatch(host);
    final uri = port == null || port < 1 || port > 65535
        ? null
        : parseHostAddress(explicit || host.isEmpty ? host : (host.contains(':') ? '[$host]:$port' : '$host:$port'));
    setState(() => _error = uri == null ? l.manualInvalid : null);
    if (uri != null) {
      widget.onConnect(uri);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mono = SlText.mono(14, weight: FontWeight.w400, color: SlColors.onSurface);
    final hostField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.manualHostLabel, style: SlText.labelMd.copyWith(color: SlColors.onSurfaceVariant)),
        const SizedBox(height: SlSpace.sm),
        TextField(
          key: const Key('manual-host'),
          controller: _host,
          style: mono,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: InputDecoration(
            hintText: '192.168.1.20',
            prefixIcon: const Icon(Icons.dns_outlined, size: 18, color: SlColors.onSurfaceVariant),
            errorText: _error,
          ),
          onSubmitted: (_) => _submit(),
        ),
      ],
    );
    final portField = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.manualPortLabel, style: SlText.labelMd.copyWith(color: SlColors.onSurfaceVariant)),
        const SizedBox(height: SlSpace.sm),
        TextField(
          key: const Key('manual-port'),
          controller: _port,
          style: mono,
          keyboardType: TextInputType.number,
          onSubmitted: (_) => _submit(),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 2, child: hostField),
            const SizedBox(width: SlSpace.md),
            Expanded(child: portField),
          ],
        ),
        if (widget.wide) ...[
          const SizedBox(height: SlSpace.md),
          Text(l.pinAfterConnect, style: SlText.bodySm.copyWith(color: SlColors.onSurfaceVariant)),
        ],
        const SizedBox(height: SlSpace.lg),
        FilledButton.icon(
          key: const Key('manual-connect'),
          onPressed: _submit,
          icon: const Icon(Icons.link, size: 18),
          label: Text(l.connect),
          style: widget.wide ? FilledButton.styleFrom(minimumSize: const Size(0, 52)) : null,
        ),
      ],
    );
  }
}

class _ScanStatus extends StatelessWidget {
  const _ScanStatus({required this.controller});

  final ConnectionController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    if (!controller.discoverySupported) {
      return SlBadge(l.scanUnsupported, color: SlColors.outline);
    }
    if (controller.discoveryError != null) {
      return SlBadge(l.scanFailed, color: SlColors.error, dot: true);
    }
    return SlBadge(l.scanning, color: SlColors.secondary, dot: true);
  }
}

/// List of discovered hosts, or the reason it is empty.
class _HostList extends StatelessWidget {
  const _HostList({required this.controller});

  final ConnectionController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final hint = SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant);

    if (!controller.discoverySupported) {
      return SlCard(
        color: SlColors.lowest,
        child: Text(l.hostsUnsupported, style: hint),
      );
    }
    if (controller.discoveryError case final error?) {
      return SlCard(
        color: SlColors.lowest,
        borderColor: SlColors.error.withValues(alpha: 0.4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l.hostsSearchFailed, style: SlText.bodyMd.copyWith(color: SlColors.error)),
            const SizedBox(height: SlSpace.xs),
            Text(error, style: SlText.labelSm.copyWith(color: SlColors.outline)),
          ],
        ),
      );
    }
    if (controller.hosts.isEmpty) {
      return SlCard(
        color: SlColors.lowest,
        child: Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: SlColors.secondary),
            ),
            const SizedBox(width: SlSpace.md),
            Expanded(child: Text(l.hostsSearching, style: hint)),
          ],
        ),
      );
    }

    return Column(
      children: [
        for (final host in controller.hosts) ...[
          _HostCard(
            host: host,
            onConnect: () => connectTo(context, controller, host.uri, name: host.name),
          ),
          const SizedBox(height: SlSpace.md),
        ],
      ],
    );
  }
}

class _HostCard extends StatelessWidget {
  const _HostCard({required this.host, required this.onConnect});

  final DiscoveredHost host;
  final VoidCallback onConnect;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SlCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SlIconBox(Icons.desktop_windows_outlined),
              const SizedBox(width: SlSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(host.name, style: SlText.headlineMd, overflow: TextOverflow.ellipsis),
                    Text(l.hostSubtitle, style: SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant)),
                  ],
                ),
              ),
              const SizedBox(width: SlSpace.sm),
              SlBadge(l.hostReady, color: SlColors.tertiary, dot: true),
            ],
          ),
          const SizedBox(height: SlSpace.md),
          const Divider(),
          const SizedBox(height: SlSpace.md),
          Row(
            children: [
              const Icon(Icons.router_outlined, size: 16, color: SlColors.onSurfaceVariant),
              const SizedBox(width: SlSpace.sm),
              Expanded(
                child: Text(
                  '${host.address}:${host.port}',
                  style: SlText.mono(13, color: SlColors.onSurfaceVariant),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: SlSpace.sm),
              FilledButton.icon(onPressed: onConnect, icon: const Icon(Icons.link, size: 18), label: Text(l.connect)),
            ],
          ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.controller});

  final ConnectionController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Row(
      children: [
        const SlLogo(size: 44),
        const SizedBox(width: SlSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(AppInfo.name, style: SlText.headlineLg.copyWith(color: SlColors.primary)),
              Text(
                l.clientVersionLine(AppInfo.version),
                style: SlText.labelMd.copyWith(color: SlColors.onSurfaceVariant),
              ),
            ],
          ),
        ),
        const SizedBox(width: SlSpace.sm),
        _ScanStatus(controller: controller),
      ],
    );
  }
}

class _NarrowLayout extends StatelessWidget {
  const _NarrowLayout({required this.controller, required this.onOpenUsbGuide, this.shareCard});

  final ConnectionController controller;
  final VoidCallback onOpenUsbGuide;
  final Widget? shareCard;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final muted = SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant);

    return ListView(
      padding: const EdgeInsets.all(SlSpace.gutter),
      children: [
        _Header(controller: controller),
        const SizedBox(height: SlSpace.gutter),
        const Divider(),
        const SizedBox(height: SlSpace.gutter),

        if (shareCard != null) ...[shareCard!, const SizedBox(height: SlSpace.md)],

        // Direct cable link: a guide to USB tethering and adb port forwarding.
        SlCard(
          key: const Key('usb-card'),
          onTap: onOpenUsbGuide,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SlIconBox(Icons.usb, color: SlColors.secondary),
              const SizedBox(width: SlSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l.usbTitle.toUpperCase(),
                            style: SlText.labelMd.copyWith(color: SlColors.secondary),
                          ),
                        ),
                        const Icon(Icons.chevron_right, size: 18, color: SlColors.secondary),
                      ],
                    ),
                    const SizedBox(height: SlSpace.xs),
                    Text(l.usbBody, style: muted),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: SlSpace.md),

        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _ActionCard(
                  key: const Key('qr-card'),
                  icon: Icons.qr_code_scanner,
                  filledIcon: true,
                  title: l.qrTitle,
                  subtitle: l.qrSubtitle,
                  action: l.qrAction,
                  onTap: () => openPairing(context, controller),
                ),
              ),
              const SizedBox(width: SlSpace.md),
              Expanded(
                child: _ActionCard(
                  key: const Key('manual-card'),
                  icon: Icons.lan_outlined,
                  iconColor: SlColors.secondary,
                  title: l.manualCardTitle,
                  subtitle: l.manualCardSubtitle,
                  action: l.manualCardAction,
                  actionColor: SlColors.secondary,
                  onTap: () => showManualAddressSheet(context, controller),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: SlSpace.margin),

        SlSectionHeader(
          icon: Icons.track_changes,
          title: l.hostsTitle,
          style: SlText.headlineLg,
          trailing: controller.hosts.isEmpty ? null : SlBadge(l.hostsReadyCount(controller.hosts.length)),
        ),
        const SizedBox(height: SlSpace.md),
        _HostList(controller: controller),
        const SizedBox(height: SlSpace.md),

        SlCard(
          color: SlColors.lowest,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SlSectionHeader(
                icon: Icons.info_outline,
                title: l.tipsTitle,
                style: SlText.bodyLg.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: SlSpace.sm),
              Text(l.tipsBody, style: muted),
            ],
          ),
        ),
      ],
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.action,
    required this.onTap,
    this.iconColor = SlColors.primary,
    this.actionColor = SlColors.primary,
    this.filledIcon = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String action;
  final VoidCallback onTap;
  final Color iconColor;
  final Color actionColor;
  final bool filledIcon;

  @override
  Widget build(BuildContext context) => SlCard(
    onTap: onTap,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SlIconBox(icon, color: iconColor, filled: filledIcon),
        const SizedBox(height: SlSpace.md),
        Text(title, style: SlText.headlineMd),
        Text(subtitle, style: SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant)),
        const SizedBox(height: SlSpace.md),
        Row(
          children: [
            Flexible(
              child: Text(action, style: SlText.labelMd.copyWith(color: actionColor)),
            ),
            const SizedBox(width: SlSpace.xs),
            Icon(Icons.arrow_forward, size: 14, color: actionColor),
          ],
        ),
      ],
    ),
  );
}

class _WideLayout extends StatelessWidget {
  const _WideLayout({required this.controller, required this.settings, required this.onConnectRecent, this.shareCard});

  final ConnectionController controller;
  final ClientSettings settings;
  final void Function(RecentHost host) onConnectRecent;
  final Widget? shareCard;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final muted = SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant);

    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (shareCard != null) ...[shareCard!, const SizedBox(height: SlSpace.margin)],
        SlCard(
          padding: const EdgeInsets.all(SlSpace.margin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SlSectionHeader(icon: Icons.lan_outlined, title: l.manualTitle, trailing: const SlBadge('TLS / WSS')),
              const SizedBox(height: SlSpace.lg),
              ManualAddressForm(wide: true, onConnect: (uri) => connectTo(context, controller, uri)),
              const SizedBox(height: SlSpace.sm),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: const Key('wide-pairing-link'),
                  onPressed: () => openPairing(context, controller),
                  icon: const Icon(Icons.qr_code_scanner, size: 18),
                  label: Text(l.pairingWithLink),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: SlSpace.margin),
        SlCard(
          padding: const EdgeInsets.all(SlSpace.margin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SlSectionHeader(
                icon: Icons.track_changes,
                title: l.hostsTitle,
                trailing: _ScanStatus(controller: controller),
              ),
              const SizedBox(height: SlSpace.lg),
              _HostList(controller: controller),
            ],
          ),
        ),
      ],
    );

    final right = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // What this client can do on this platform.
        SlCard(
          padding: const EdgeInsets.all(SlSpace.margin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SlSectionHeader(icon: Icons.verified_user_outlined, title: l.capabilitiesTitle),
              const SizedBox(height: SlSpace.md),
              _CapabilityRow(
                key: const Key('capability-decoder'),
                icon: Icons.memory,
                title: l.capabilityDecoder,
                ok: !controller.videoUnsupported,
                detail: controller.videoUnsupported ? l.capabilityDecoderMissing : (videoDecoderName() ?? ''),
              ),
              const SizedBox(height: SlSpace.sm),
              _CapabilityRow(
                icon: Icons.track_changes,
                title: l.capabilityDiscovery,
                ok: controller.discoverySupported,
                detail: !controller.discoverySupported
                    ? l.capabilityDiscoveryMissing
                    : kIsWeb
                    ? l.capabilityDiscoveryOrigin
                    : 'mDNS / DNS-SD',
              ),
              const SizedBox(height: SlSpace.sm),
              _CapabilityRow(
                icon: Icons.light_mode_outlined,
                title: l.settingsWakelock,
                ok: ScreenAwake.isSupported,
                detail: ScreenAwake.isSupported ? l.capabilityAvailable : l.capabilityWakelockMissing,
              ),
            ],
          ),
        ),
        const SizedBox(height: SlSpace.margin),
        SlCard(
          padding: const EdgeInsets.all(SlSpace.margin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SlSectionHeader(icon: Icons.history, title: l.recentTitle),
              const SizedBox(height: SlSpace.md),
              ListenableBuilder(
                listenable: settings,
                builder: (context, _) => RecentHostList(settings: settings, onConnect: onConnectRecent, limit: 3),
              ),
            ],
          ),
        ),
        const SizedBox(height: SlSpace.margin),
        SlCard(
          color: SlColors.lowest,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SlIconBox(Icons.info_outline, color: SlColors.error),
              const SizedBox(width: SlSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l.notVisibleTitle, style: SlText.bodyLg.copyWith(fontWeight: FontWeight.w500)),
                    const SizedBox(height: SlSpace.xs),
                    Text(l.notVisibleBody(ProtocolInfo.defaultPort), style: muted),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(SlSpace.xl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(controller: controller),
              const SizedBox(height: SlSpace.xl),
              Text(l.wideEyebrow.toUpperCase(), style: SlText.labelMd.copyWith(color: SlColors.secondary)),
              const SizedBox(height: SlSpace.sm),
              Text(l.wideHeadline, style: SlText.headlineXl),
              const SizedBox(height: SlSpace.sm),
              Text(l.tipsBody, style: muted),
              const SizedBox(height: SlSpace.lg),
              const Divider(),
              const SizedBox(height: SlSpace.margin),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 7, child: left),
                  const SizedBox(width: SlSpace.margin),
                  Expanded(flex: 5, child: right),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CapabilityRow extends StatelessWidget {
  const _CapabilityRow({super.key, required this.icon, required this.title, required this.ok, required this.detail});

  final IconData icon;
  final String title;
  final bool ok;
  final String detail;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(SlSpace.md),
    decoration: BoxDecoration(
      color: SlColors.container,
      borderRadius: SlRadius.control,
      border: Border.all(color: SlColors.outlineVariant),
    ),
    child: Row(
      children: [
        Icon(icon, size: 20, color: ok ? SlColors.tertiary : SlColors.outline),
        const SizedBox(width: SlSpace.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: SlText.bodyLg),
              if (detail.isNotEmpty) Text(detail, style: SlText.labelSm.copyWith(color: SlColors.onSurfaceVariant)),
            ],
          ),
        ),
        Icon(
          ok ? Icons.check_circle_outline : Icons.remove_circle_outline,
          size: 18,
          color: ok ? SlColors.tertiary : SlColors.outline,
        ),
      ],
    ),
  );
}
