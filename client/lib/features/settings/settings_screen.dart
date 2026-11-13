import 'package:flutter/material.dart';

import '../../core/app_info.dart';
import '../../core/protocol_info.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/sl_theme.dart';
import '../../ui/sl_widgets.dart';
import '../connection/connection_controller.dart';

/// Settings. Design: mobile-05-settings-usb.
///
/// Language and the device details are real. Stream quality, input modes
/// and the USB guide depend on features that are not built; they are shown
/// disabled.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.controller, required this.locale});

  final ConnectionController controller;

  /// Null follows the system language.
  final ValueNotifier<Locale?> locale;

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
                  SlSettingRow(title: l.settingsVersion, trailing: Text(AppInfo.version, style: mono)),
                  const Divider(),
                  SlSettingRow(title: l.settingsProtocol, trailing: Text('v${ProtocolInfo.version}', style: mono)),
                ],
              ),
            ),
            const SizedBox(height: SlSpace.gutter),

            _SoonSection(
              icon: Icons.high_quality_outlined,
              title: l.settingsQuality,
              rows: [
                (l.settingsResolution, l.settingsResolutionHelp),
                (l.settingsFrameRate, l.settingsFrameRateHelp),
                (l.settingsLowLatency, l.settingsLowLatencyHelp),
                (l.settingsBattery, l.settingsBatteryHelp),
              ],
            ),
            const SizedBox(height: SlSpace.gutter),
            _SoonSection(
              icon: Icons.touch_app_outlined,
              title: l.settingsInput,
              rows: [
                (l.settingsTouch, l.settingsTouchHelp),
                (l.settingsTrackpad, l.settingsTrackpadHelp),
                (l.settingsStylus, l.settingsStylusHelp),
                (l.settingsWakelock, l.settingsWakelockHelp),
              ],
            ),
            const SizedBox(height: SlSpace.gutter),
            _SoonSection(
              icon: Icons.usb,
              title: l.settingsUsb,
              rows: [(l.usbTitle, l.usbBody)],
            ),
          ],
        ),
      ),
    );
  }
}

class _SoonSection extends StatelessWidget {
  const _SoonSection({required this.icon, required this.title, required this.rows});

  final IconData icon;
  final String title;
  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) => SlCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SlSectionHeader(icon: icon, title: title, trailing: const SoonBadge()),
        const SizedBox(height: SlSpace.sm),
        Unavailable(
          child: Column(
            children: [
              for (final (index, (rowTitle, rowHelp)) in rows.indexed) ...[
                if (index > 0) const Divider(),
                SlSettingRow(
                  title: rowTitle,
                  description: rowHelp,
                  trailing: const Icon(Icons.chevron_right, color: SlColors.outline),
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}
