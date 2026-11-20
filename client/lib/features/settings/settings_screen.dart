import 'package:flutter/material.dart';

import '../../core/app_info.dart';
import '../../core/protocol_info.dart';
import '../../core/settings/client_settings.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/sl_theme.dart';
import '../../ui/sl_widgets.dart';
import '../connection/connection_controller.dart';
import '../display/connected_screen.dart';

/// Settings. Design: mobile-05-settings-usb.
///
/// Stream quality (resolution, frame rate, bitrate) is chosen on the host,
/// which encodes one stream for every client; this screen says so instead
/// of offering controls the client cannot honour.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.controller,
    required this.settings,
    required this.locale,
    required this.onOpenUsbGuide,
  });

  final ConnectionController controller;
  final ClientSettings settings;

  /// Null follows the system language.
  final ValueNotifier<Locale?> locale;
  final VoidCallback onOpenUsbGuide;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final mono = SlText.mono(13, color: SlColors.onSurfaceVariant);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.all(SlSpace.gutter),
          children: [
            Text(l.settingsTitle, style: SlText.headlineLg),
            const SizedBox(height: SlSpace.gutter),

            SlCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SlSectionHeader(icon: Icons.tune, title: l.settingsApp),
                  const SizedBox(height: SlSpace.sm),
                  SlSettingRow(title: l.settingsLanguage, description: l.settingsLanguageHelp),
                  ValueListenableBuilder<Locale?>(
                    valueListenable: locale,
                    builder: (context, value, _) => SegmentedButton<String>(
                      key: const Key('language'),
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(value: '', label: Text(l.languageSystem)),
                        const ButtonSegment(value: 'tr', label: Text('Türkçe')),
                        const ButtonSegment(value: 'en', label: Text('English')),
                      ],
                      selected: {value?.languageCode ?? ''},
                      onSelectionChanged: (selection) =>
                          locale.value = selection.first.isEmpty ? null : Locale(selection.first),
                    ),
                  ),
                  const SizedBox(height: SlSpace.sm),
                  const Divider(),
                  SlSettingRow(
                    title: l.settingsDeviceName,
                    description: l.settingsDeviceNameHelp,
                    trailing: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 180),
                      child: Text(
                        controller.clientName,
                        style: mono,
                        textAlign: TextAlign.end,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const Divider(),
                  SlSettingRow(
                    title: l.settingsVersion,
                    trailing: Text(AppInfo.version, style: mono),
                  ),
                  const Divider(),
                  SlSettingRow(
                    title: l.settingsProtocol,
                    trailing: Text('v${ProtocolInfo.version}', style: mono),
                  ),
                ],
              ),
            ),
            const SizedBox(height: SlSpace.gutter),

            SlCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SlSectionHeader(icon: Icons.high_quality_outlined, title: l.settingsQuality),
                  const SizedBox(height: SlSpace.sm),
                  PictureOptions(settings: settings),
                  const Divider(),
                  SlSettingRow(
                    icon: Icons.desktop_windows_outlined,
                    title: l.settingsStreamOnHost,
                    description: l.settingsStreamOnHostHelp,
                  ),
                ],
              ),
            ),
            const SizedBox(height: SlSpace.gutter),

            SlCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SlSectionHeader(icon: Icons.cable, title: l.settingsConnection),
                  const SizedBox(height: SlSpace.sm),
                  InkWell(
                    key: const Key('settings-usb'),
                    onTap: onOpenUsbGuide,
                    child: SlSettingRow(
                      icon: Icons.usb,
                      title: l.settingsUsb,
                      description: l.usbBody,
                      trailing: const Icon(Icons.chevron_right, color: SlColors.outline),
                    ),
                  ),
                  const Divider(),
                  ListenableBuilder(
                    listenable: settings,
                    builder: (context, _) => SlSettingRow(
                      icon: Icons.autorenew,
                      title: l.settingsAutoReconnect,
                      description: l.settingsAutoReconnectHelp,
                      trailing: Switch(
                        key: const Key('auto-reconnect'),
                        value: settings.autoReconnect,
                        onChanged: settings.setAutoReconnect,
                      ),
                    ),
                  ),
                  const Divider(),
                  ListenableBuilder(
                    listenable: settings,
                    builder: (context, _) => SlSettingRow(
                      icon: Icons.history,
                      title: l.settingsClearHistory,
                      description: l.settingsClearHistoryHelp(settings.recentHosts.length),
                      trailing: TextButton(
                        key: const Key('clear-history'),
                        onPressed: settings.recentHosts.isEmpty ? null : settings.clearHistory,
                        child: Text(l.settingsClear),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
