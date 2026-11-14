import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../ui/sl_theme.dart';
import '../../ui/sl_widgets.dart';
import '../connection/connection_controller.dart';
import '../connection/connection_progress_screen.dart';
import '../connection/discover_screen.dart';
import '../display/connected_screen.dart';
import '../pairing/pin_entry_screen.dart';
import '../settings/settings_screen.dart';

/// Root of the client UI. Chooses between the tabbed home, the connection
/// progress screen and the connected screen from the controller's state.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.controller, required this.locale});

  final ConnectionController controller;
  final ValueNotifier<Locale?> locale;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.startDiscovery();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        if (controller.status == ConnectionStatus.connected) {
          return ConnectedScreen(controller: controller);
        }
        if (controller.status == ConnectionStatus.pairing) {
          return PinEntryScreen(controller: controller);
        }
        if (controller.status == ConnectionStatus.connecting || controller.problem != null) {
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
            DiscoverScreen(controller: widget.controller),
            _SoonPage(icon: Icons.history, title: l.tabHistory, body: l.historyBody),
            _SoonPage(icon: Icons.insights, title: l.tabPerformance, body: l.performanceBody),
            SettingsScreen(controller: widget.controller, locale: widget.locale),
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

/// A tab whose feature is not built: title, what it will hold, and a badge.
class _SoonPage extends StatelessWidget {
  const _SoonPage({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 720),
      child: ListView(
        padding: const EdgeInsets.all(SlSpace.gutter),
        children: [
          Text(title, style: SlText.headlineLg),
          const SizedBox(height: SlSpace.gutter),
          SlCard(
            padding: const EdgeInsets.all(SlSpace.margin),
            child: Column(
              children: [
                Unavailable(child: SlIconBox(icon, size: 56)),
                const SizedBox(height: SlSpace.lg),
                const SoonBadge(),
                const SizedBox(height: SlSpace.md),
                Text(
                  body,
                  style: SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
