import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_info.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/sl_theme.dart';
import '../../ui/sl_widgets.dart';
import '../connection/connection_controller.dart';

/// Shown when a host asks this device to pair: enter the PIN shown on the
/// host, or wait for the host user to approve. Design: the PIN part of
/// mobile-03-qr-pin-pairing.
class PinEntryScreen extends StatefulWidget {
  const PinEntryScreen({super.key, required this.controller});

  final ConnectionController controller;

  @override
  State<PinEntryScreen> createState() => _PinEntryScreenState();
}

class _PinEntryScreenState extends State<PinEntryScreen> {
  static const _length = 6;
  final _pin = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _pin.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    // A wrong PIN: clear the boxes for the next try.
    if (widget.controller.lastPinWrong && !widget.controller.pinPending && _pin.text.isNotEmpty) {
      _pin.clear();
      _focus.requestFocus();
    }
  }

  void _submit() {
    if (_pin.text.length == _length) {
      widget.controller.submitPin(_pin.text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final controller = widget.controller;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListenableBuilder(
              listenable: controller,
              builder: (context, _) => ListView(
                padding: const EdgeInsets.all(SlSpace.gutter),
                children: [
                  Row(
                    children: [
                      const SlLogo(size: 32),
                      const SizedBox(width: SlSpace.sm),
                      Expanded(
                        child: Text(AppInfo.name, style: SlText.headlineMd.copyWith(color: SlColors.primary)),
                      ),
                      IconButton(
                        key: const Key('pairing-close'),
                        tooltip: l.close,
                        onPressed: controller.cancel,
                        icon: const Icon(Icons.close, color: SlColors.onSurfaceVariant),
                      ),
                    ],
                  ),
                  const SizedBox(height: SlSpace.lg),
                  Text(
                    controller.pairingApprovalOnly ? l.approvalTitle : l.pairingTitle,
                    style: SlText.headlineLg,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: SlSpace.xs),
                  Text(
                    controller.pairingApprovalOnly
                        ? l.approvalSubtitle(controller.pairingHostName ?? '')
                        : l.pinScreenSubtitle(controller.pairingHostName ?? ''),
                    style: SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: SlSpace.margin),
                  if (controller.pairingApprovalOnly)
                    SlCard(
                      key: const Key('approval-waiting'),
                      child: Column(
                        children: [
                          const SizedBox(
                            width: 28,
                            height: 28,
                            child: CircularProgressIndicator(strokeWidth: 3, color: SlColors.secondary),
                          ),
                          const SizedBox(height: SlSpace.md),
                          Text(l.approvalWaitingTitle, style: SlText.headlineMd, textAlign: TextAlign.center),
                          const SizedBox(height: SlSpace.xs),
                          Text(
                            l.approvalWaitingBody(controller.pairingHostName ?? ''),
                            style: SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    )
                  else ...[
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
                          _PinBoxes(
                            controller: _pin,
                            focusNode: _focus,
                            length: _length,
                            onCompleted: _submit,
                            enabled: !controller.pinPending,
                          ),
                          if (controller.lastPinWrong) ...[
                            const SizedBox(height: SlSpace.sm),
                            Text(
                              l.pinWrong(controller.pinAttemptsLeft),
                              key: const Key('pin-wrong'),
                              style: SlText.bodyMd.copyWith(color: SlColors.error),
                            ),
                          ],
                          const SizedBox(height: SlSpace.md),
                          ValueListenableBuilder(
                            valueListenable: _pin,
                            builder: (context, value, _) => FilledButton.icon(
                              key: const Key('pin-submit'),
                              onPressed: value.text.length == _length && !controller.pinPending ? _submit : null,
                              icon: controller.pinPending
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : const Icon(Icons.bolt, size: 18),
                              label: Text(l.pairingConnect),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: SlSpace.md),
                    SlCard(
                      color: SlColors.lowest,
                      child: Row(
                        children: [
                          const Icon(Icons.desktop_windows_outlined, size: 20, color: SlColors.secondary),
                          const SizedBox(width: SlSpace.md),
                          Expanded(
                            child: Text(
                              l.pinOrApprove,
                              style: SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (controller.pairingCertificate case final certificate? when !controller.pairingApprovalOnly) ...[
                    const SizedBox(height: SlSpace.md),
                    SlCard(
                      key: const Key('pairing-fingerprint'),
                      color: SlColors.lowest,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.verified_user_outlined, size: 18, color: SlColors.tertiary),
                              const SizedBox(width: SlSpace.sm),
                              Expanded(child: Text(l.fingerprintTitle, style: SlText.labelMd)),
                            ],
                          ),
                          const SizedBox(height: SlSpace.sm),
                          Text(
                            formatFingerprint(certificate),
                            style: SlText.mono(12, color: SlColors.onSurfaceVariant),
                          ),
                          const SizedBox(height: SlSpace.xs),
                          Text(l.fingerprintHelp, style: SlText.bodySm.copyWith(color: SlColors.outline)),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: SlSpace.lg),
                  OutlinedButton(
                    key: const Key('pairing-cancel'),
                    onPressed: controller.cancel,
                    child: Text(l.cancelConnect),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Six digit boxes over one hidden text field, so the system keyboard,
/// paste and backspace all behave normally.
class _PinBoxes extends StatelessWidget {
  const _PinBoxes({
    required this.controller,
    required this.focusNode,
    required this.length,
    required this.onCompleted,
    required this.enabled,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final int length;
  final VoidCallback onCompleted;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ValueListenableBuilder(
          valueListenable: controller,
          builder: (context, value, _) => Row(
            children: [
              for (var i = 0; i < length; i++) ...[
                if (i > 0) const SizedBox(width: SlSpace.sm),
                Expanded(
                  child: Container(
                    height: 60,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: SlColors.high,
                      borderRadius: SlRadius.control,
                      border: Border.all(
                        color: i == value.text.length && focusNode.hasFocus
                            ? SlColors.primary
                            : SlColors.outlineVariant,
                      ),
                    ),
                    child: Text(
                      i < value.text.length ? value.text[i] : '',
                      style: SlText.mono(26, weight: FontWeight.w600, color: SlColors.onSurface),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        // Invisible input covering the boxes: taps focus it, typing fills them.
        Positioned.fill(
          child: Opacity(
            opacity: 0,
            child: TextField(
              key: const Key('pin-input'),
              controller: controller,
              focusNode: focusNode,
              enabled: enabled,
              autofocus: true,
              keyboardType: TextInputType.number,
              maxLength: length,
              showCursor: false,
              enableInteractiveSelection: false,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(counterText: '', border: InputBorder.none, filled: false),
              onChanged: (text) {
                if (text.length == length) {
                  onCompleted();
                }
              },
            ),
          ),
        ),
      ],
    );
  }
}
