import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/protocol_info.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/sl_theme.dart';
import '../../ui/sl_widgets.dart';

/// How to connect over a USB cable. The host listens on every network
/// interface, so a cable works in two ways without anything USB-specific in
/// SpaceLink: USB tethering makes the cable a small network (the host then
/// shows up in discovery), and `adb reverse` forwards a port on the phone to
/// the computer (the app connects to 127.0.0.1).
/// Design: mobile-05-settings-usb.
class UsbGuideScreen extends StatelessWidget {
  const UsbGuideScreen({super.key, required this.onConnectLoopback});

  /// Connects to 127.0.0.1 on the default port (after `adb reverse`).
  final VoidCallback onConnectLoopback;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final muted = SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant);
    final apple = defaultTargetPlatform == TargetPlatform.iOS;
    const port = ProtocolInfo.defaultPort;

    return Scaffold(
      appBar: AppBar(title: Text(l.usbGuideTitle)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(SlSpace.gutter),
              children: [
                Text(l.usbGuideIntro, style: muted),
                const SizedBox(height: SlSpace.gutter),
                SlCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SlSectionHeader(
                        icon: Icons.usb,
                        title: l.usbTetherTitle,
                        trailing: SlBadge(l.usbRecommended, color: SlColors.tertiary),
                      ),
                      const SizedBox(height: SlSpace.sm),
                      Text(l.usbTetherBody, style: muted),
                      const SizedBox(height: SlSpace.md),
                      _Step(1, l.usbTetherStep1),
                      _Step(2, apple ? l.usbTetherStep2Ios : l.usbTetherStep2Android),
                      _Step(3, l.usbTetherStep3),
                    ],
                  ),
                ),
                if (!apple) ...[
                  const SizedBox(height: SlSpace.gutter),
                  SlCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SlSectionHeader(icon: Icons.terminal, title: l.usbAdbTitle),
                        const SizedBox(height: SlSpace.sm),
                        Text(l.usbAdbBody, style: muted),
                        const SizedBox(height: SlSpace.md),
                        _Step(1, l.usbAdbStep1),
                        _Step(2, l.usbAdbStep2),
                        Container(
                          margin: const EdgeInsets.only(left: 32, bottom: SlSpace.md),
                          padding: const EdgeInsets.all(SlSpace.md),
                          decoration: BoxDecoration(
                            color: SlColors.lowest,
                            borderRadius: SlRadius.control,
                            border: Border.all(color: SlColors.outlineVariant),
                          ),
                          child: SelectableText(
                            'adb reverse tcp:$port tcp:$port',
                            style: SlText.mono(13, color: SlColors.secondary),
                          ),
                        ),
                        _Step(3, l.usbAdbStep3),
                        const SizedBox(height: SlSpace.sm),
                        FilledButton.icon(
                          key: const Key('usb-loopback'),
                          onPressed: onConnectLoopback,
                          icon: const Icon(Icons.link, size: 18),
                          label: Text(l.usbAdbConnect(port)),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: SlSpace.gutter),
                SlCard(
                  color: SlColors.lowest,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.info_outline, size: 20, color: SlColors.onSurfaceVariant),
                      const SizedBox(width: SlSpace.md),
                      Expanded(child: Text(l.usbFirewallNote, style: muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(this.number, this.text);

  final int number;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: SlSpace.md),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: SlColors.high,
            borderRadius: SlRadius.control,
            border: Border.all(color: SlColors.outlineVariant),
          ),
          child: Text('$number', style: SlText.mono(12, color: SlColors.primary)),
        ),
        const SizedBox(width: SlSpace.sm + 2),
        Expanded(child: Text(text, style: SlText.bodyMd)),
      ],
    ),
  );
}
