import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/protocol/pairing_link.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/sl_theme.dart';
import '../../ui/sl_widgets.dart';

/// QR scanner and pairing-link entry. Design: mobile-03-qr-pin-pairing.
///
/// SpaceLink Host shows a QR code holding a [PairingLink]: the computer's
/// addresses and its current PIN. Scanning it (Android, iOS, browsers on
/// https or localhost) or pasting the link (any platform) connects and pairs
/// in one step. Typing the PIN by hand happens after connecting by address.
class PairingScreen extends StatefulWidget {
  const PairingScreen({super.key, required this.onLink, required this.onManualAddress, this.scannerSupported});

  /// Called once with a valid link and this screen's context.
  final void Function(BuildContext context, PairingLink link) onLink;

  /// Called with this screen's context when the user chooses manual entry.
  final void Function(BuildContext context) onManualAddress;

  /// Overrides the platform check (tests).
  final bool? scannerSupported;

  /// Camera scanning exists on Android, iOS and in browsers; not on Windows.
  static bool get platformHasScanner =>
      kIsWeb || defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  final _paste = TextEditingController();
  bool _done = false;
  bool _wrongCode = false;
  String? _pasteError;

  @override
  void dispose() {
    _paste.dispose();
    super.dispose();
  }

  void _use(PairingLink link) {
    if (_done) {
      return;
    }
    _done = true;
    widget.onLink(context, link);
  }

  void _onDetect(BarcodeCapture capture) {
    for (final code in capture.barcodes) {
      final link = PairingLink.tryParse(code.rawValue ?? '');
      if (link != null) {
        _use(link);
        return;
      }
    }
    if (!_wrongCode && capture.barcodes.isNotEmpty) {
      setState(() => _wrongCode = true);
    }
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text case final text?) {
      _paste.text = text.trim();
      _submitPaste();
    }
  }

  void _submitPaste() {
    final link = PairingLink.tryParse(_paste.text);
    if (link == null) {
      setState(() => _pasteError = AppLocalizations.of(context).pairingLinkInvalid);
      return;
    }
    _use(link);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final muted = SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant);
    final scanner = widget.scannerSupported ?? PairingScreen.platformHasScanner;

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
                      if (scanner) ...[
                        AspectRatio(
                          aspectRatio: 1,
                          child: ClipRRect(
                            borderRadius: SlRadius.card,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: SlColors.lowest,
                                border: Border.all(color: SlColors.primary),
                                borderRadius: SlRadius.card,
                              ),
                              child: MobileScanner(
                                key: const Key('qr-scanner'),
                                onDetect: _onDetect,
                                errorBuilder: (context, error) => Padding(
                                  padding: const EdgeInsets.all(SlSpace.margin),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(Icons.no_photography_outlined, size: 48, color: SlColors.outline),
                                      const SizedBox(height: SlSpace.md),
                                      Text(
                                        error.errorCode == MobileScannerErrorCode.permissionDenied
                                            ? l.cameraDenied
                                            : l.cameraUnavailable,
                                        style: muted,
                                        textAlign: TextAlign.center,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: SlSpace.gutter),
                        Text(l.pairingAlign, style: SlText.headlineMd, textAlign: TextAlign.center),
                        if (_wrongCode) ...[
                          const SizedBox(height: SlSpace.sm),
                          Text(
                            l.pairingNotSpaceLink,
                            key: const Key('qr-wrong'),
                            style: SlText.bodyMd.copyWith(color: SlColors.error),
                            textAlign: TextAlign.center,
                          ),
                        ],
                        const SizedBox(height: SlSpace.lg),
                      ],
                      SlCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SlSectionHeader(icon: Icons.link, title: l.pairingLinkTitle),
                            const SizedBox(height: SlSpace.sm),
                            Text(scanner ? l.pairingLinkHelp : l.pairingLinkHelpNoCamera, style: muted),
                            const SizedBox(height: SlSpace.md),
                            TextField(
                              key: const Key('pairing-link'),
                              controller: _paste,
                              autocorrect: false,
                              style: SlText.mono(12, color: SlColors.onSurface),
                              decoration: InputDecoration(
                                hintText: 'spacelink://pair?…',
                                errorText: _pasteError,
                                suffixIcon: IconButton(
                                  tooltip: l.paste,
                                  onPressed: _pasteFromClipboard,
                                  icon: const Icon(Icons.content_paste, size: 18),
                                ),
                              ),
                              onSubmitted: (_) => _submitPaste(),
                            ),
                            const SizedBox(height: SlSpace.md),
                            FilledButton.icon(
                              key: const Key('pairing-link-connect'),
                              onPressed: _submitPaste,
                              icon: const Icon(Icons.bolt, size: 18),
                              label: Text(l.pairingConnect),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: SlSpace.gutter),
                      SlCard(
                        color: SlColors.lowest,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.pin_outlined, size: 20, color: SlColors.onSurfaceVariant),
                            const SizedBox(width: SlSpace.md),
                            Expanded(child: Text(l.pairingPinLater, style: muted)),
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
                      onPressed: () => widget.onManualAddress(context),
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
