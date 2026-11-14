import 'package:flutter/material.dart';

import '../../core/settings/client_settings.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/sl_theme.dart';
import '../../ui/sl_widgets.dart';

/// Computers this device connected to, newest first, for one-tap reconnect.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key, required this.settings, required this.onConnect});

  final ClientSettings settings;
  final void Function(RecentHost host) onConnect;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(SlSpace.gutter),
            children: [
              Text(l.tabHistory, style: SlText.headlineLg),
              const SizedBox(height: SlSpace.xs),
              Text(l.historyBody, style: SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant)),
              const SizedBox(height: SlSpace.gutter),
              RecentHostList(settings: settings, onConnect: onConnect),
            ],
          ),
        ),
      ),
    );
  }
}

/// The recent hosts as cards, or a note when there are none. Also used on
/// the wide home layout.
class RecentHostList extends StatelessWidget {
  const RecentHostList({super.key, required this.settings, required this.onConnect, this.limit});

  final ClientSettings settings;
  final void Function(RecentHost host) onConnect;

  /// Show at most this many.
  final int? limit;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final hosts = settings.recentHosts.take(limit ?? settings.recentHosts.length).toList();
    if (hosts.isEmpty) {
      return SlCard(
        color: SlColors.lowest,
        child: Text(
          l.historyEmpty,
          key: const Key('history-empty'),
          style: SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant),
        ),
      );
    }
    final locale = Localizations.localeOf(context).toLanguageTag();
    return Column(
      children: [
        for (final host in hosts) ...[
          SlCard(
            key: Key('recent-${host.address}:${host.port}'),
            padding: const EdgeInsets.symmetric(horizontal: SlSpace.gutter, vertical: SlSpace.md),
            child: Row(
              children: [
                const SlIconBox(Icons.desktop_windows_outlined),
                const SizedBox(width: SlSpace.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        host.name,
                        style: SlText.bodyLg.copyWith(fontWeight: FontWeight.w600),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${host.address}:${host.port} · ${_when(l, host.lastConnected, locale)}',
                        style: SlText.mono(12, color: SlColors.onSurfaceVariant),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: l.historyRemove,
                  onPressed: () => settings.forgetHost(host),
                  icon: const Icon(Icons.delete_outline, size: 20, color: SlColors.outline),
                ),
                const SizedBox(width: SlSpace.xs),
                FilledButton(onPressed: () => onConnect(host), child: Text(l.connect)),
              ],
            ),
          ),
          const SizedBox(height: SlSpace.sm),
        ],
      ],
    );
  }

  static String _when(AppLocalizations l, DateTime time, String locale) {
    final age = DateTime.now().difference(time);
    if (age.inMinutes < 1) {
      return l.agoNow;
    }
    if (age.inHours < 1) {
      return l.agoMinutes(age.inMinutes);
    }
    if (age.inDays < 1) {
      return l.agoHours(age.inHours);
    }
    return l.agoDays(age.inDays);
  }
}
