import 'package:flutter/material.dart';

import '../../core/protocol_info.dart';
import '../../core/settings/client_settings.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/system_services.dart';
import '../../ui/sl_theme.dart';
import '../connection/connection_controller.dart';
import '../connection/connection_progress_screen.dart';
import '../connection/discover_screen.dart';
import '../display/connected_screen.dart';
import '../history/history_screen.dart';
import '../pairing/pin_entry_screen.dart';
import '../performance/performance_screen.dart';
import '../settings/settings_screen.dart';
import '../share/share_controller.dart';
import '../share/share_screen.dart';
import '../usb/usb_guide_screen.dart';

/// Root of the client UI. Chooses between the tabbed home, the connection
/// progress screen and the connected screen from the controller's state, and
/// keeps the display awake during a session when the user wants that.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.controller, required this.settings, required this.locale, this.share});

  final ConnectionController controller;
  final ClientSettings settings;
  final ValueNotifier<Locale?> locale;

  /// This device as a host (Android); null where it cannot share its screen.
  final ShareController? share;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tab = 0;
  bool? _awake;

  @override
  void initState() {
    super.initState();
    widget.controller.startDiscovery();
    widget.controller.addListener(_updateAwake);
    widget.settings.addListener(_updateAwake);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_updateAwake);
    widget.settings.removeListener(_updateAwake);
    if (_awake ?? false) {
      ScreenAwake.set(false);
    }
    super.dispose();
  }

  void _updateAwake() {
    final awake = widget.controller.status == ConnectionStatus.connected && widget.settings.keepScreenOn;
    if (awake != _awake) {
      _awake = awake;
      ScreenAwake.set(awake);
    }
  }

  void _openUsbGuide(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (guideContext) => UsbGuideScreen(
        onConnectLoopback: () {
          Navigator.of(guideContext).pop();
          connectTo(
            context,
            widget.controller,
            Uri(scheme: 'wss', host: '127.0.0.1', port: ProtocolInfo.defaultPort, path: '/'),
            name: 'USB (adb)',
          );
        },
      ),
    ),
  );

  void _openShare(BuildContext context, ShareController share) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ShareScreen(controller: share)));

  void _connectRecent(BuildContext context, RecentHost host) =>
      connectTo(context, widget.controller, host.uri, name: host.name);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        if (controller.status == ConnectionStatus.connected) {
          return ConnectedScreen(controller: controller, settings: widget.settings);
        }
        if (controller.status == ConnectionStatus.pairing) {
          return PinEntryScreen(controller: controller);
        }
        if (controller.status == ConnectionStatus.connecting || controller.problem != null || controller.reconnecting) {
          return ConnectionProgressScreen(controller: controller);
        }
        return _tabs(context);
      },
    );
  }

  Widget _tabs(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: _tab,
          children: [
            DiscoverScreen(
              controller: widget.controller,
              settings: widget.settings,
              onOpenUsbGuide: () => _openUsbGuide(context),
              onConnectRecent: (host) => _connectRecent(context, host),
              share: widget.share,
              onOpenShare: widget.share == null ? null : () => _openShare(context, widget.share!),
            ),
            HistoryScreen(settings: widget.settings, onConnect: (host) => _connectRecent(context, host)),
            PerformanceScreen(controller: widget.controller, onFindHost: () => setState(() => _tab = 0)),
            SettingsScreen(
              controller: widget.controller,
              settings: widget.settings,
              locale: widget.locale,
              onOpenUsbGuide: () => _openUsbGuide(context),
            ),
          ],
        ),
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: SlColors.outlineVariant)),
        ),
        child: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: (index) => setState(() => _tab = index),
          destinations: [
            NavigationDestination(icon: const Icon(Icons.explore_outlined), label: l.tabDiscover),
            NavigationDestination(icon: const Icon(Icons.history), label: l.tabHistory),
            NavigationDestination(icon: const Icon(Icons.insights), label: l.tabPerformance),
            NavigationDestination(icon: const Icon(Icons.settings_outlined), label: l.tabSettings),
          ],
        ),
      ),
    );
  }
}
