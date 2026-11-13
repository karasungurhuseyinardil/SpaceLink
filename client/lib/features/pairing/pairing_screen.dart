import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../ui/sl_theme.dart';
import '../../ui/sl_widgets.dart';
import '../connection/discover_screen.dart' show PinBoxes;

/// QR scanner and PIN entry. Design: mobile-03-qr-pin-pairing.
///
/// Pairing is not built. The screen shows the designed layout, disabled,
/// and offers the one way to connect that works: a manual address.
class PairingScreen extends StatelessWidget {
  const PairingScreen({super.key, required this.onManualAddress});

  /// Called with this screen's context when the user chooses manual entry.
  final void Function(BuildContext context) onManualAddress;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final muted = SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(SlSpace.gutter),
                  child: Row(
                    children: [
                      OutlinedButton(
                        onPressed: () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(minimumSize: const Size(44, 44), padding: EdgeInsets.zero),
                        child: const Icon(Icons.arrow_back, size: 20),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            Text(l.pairingTitle, style: SlText.headlineLg),
                            Text(
                              l.pairingSubtitle.toUpperCase(),
                              style: SlText.labelMd.copyWith(color: SlColors.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 44),
                    ],
                  ),
                ),
                const Divider(),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(SlSpace.gutter),
                    children: [
                      SlCard(
                        color: SlColors.lowest,
                        child: Row(
                          children: [
                            const SoonBadge(),
                            const SizedBox(width: SlSpace.md),
                            Expanded(child: Text(l.pairingSoonBody, style: muted)),
                          ],
                        ),
                      ),
                      const SizedBox(height: SlSpace.gutter),
                      Unavailable(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AspectRatio(
                              aspectRatio: 1,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: SlColors.lowest,
                                  borderRadius: SlRadius.card,
                                  border: Border.all(color: SlColors.outlineVariant),
                                ),
                                alignment: Alignment.center,
                                child: const Icon(Icons.qr_code_2, size: 96, color: SlColors.outline),
                              ),
                            ),
                            const SizedBox(height: SlSpace.gutter),
                            Text(l.pairingAlign, style: SlText.headlineMd, textAlign: TextAlign.center),
                            const SizedBox(height: SlSpace.lg),
                            Row(
                              children: [
                                const Expanded(child: Divider()),
                                Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: SlSpace.md),
                                  child: Text(
                                    l.pairingOrPin.toUpperCase(),
                                    style: SlText.labelMd.copyWith(color: SlColors.onSurfaceVariant),
                                  ),
                                ),
                                const Expanded(child: Divider()),
                              ],
                            ),
                            const SizedBox(height: SlSpace.lg),
                            SlCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  SlSectionHeader(
                                    icon: Icons.pin_outlined,
                                    title: l.pairingCode,
                                    style: SlText.labelMd.copyWith(fontSize: 14),
                                  ),
                                  const SizedBox(height: SlSpace.md),
                                  const PinBoxes(height: 60),
                                  const SizedBox(height: SlSpace.md),
                                  FilledButton.icon(
                                    onPressed: null,
                                    icon: const Icon(Icons.bolt, size: 18),
                                    label: Text(l.pairingConnect),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: SlSpace.gutter, vertical: SlSpace.sm),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      key: const Key('pairing-manual'),
                      onPressed: () => onManualAddress(context),
                      icon: const Icon(Icons.router_outlined, size: 18),
                      label: Text(l.pairingManual, style: SlText.bodyLg.copyWith(color: SlColors.onSurface)),
                    ),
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
