import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../host/host_trust.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/sl_theme.dart';
import '../../ui/sl_widgets.dart';
import 'share_controller.dart';

/// Entry on the Discover tab: opens [ShareScreen].
class ShareCard extends StatelessWidget {
  const ShareCard({super.key, required this.controller, required this.onTap});

  final ShareController controller;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final live = controller.state == ShareState.sharing;
        return SlCard(
          key: const Key('share-card'),
          onTap: onTap,
          borderColor: live ? SlColors.tertiary : SlColors.outlineVariant,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SlIconBox(Icons.screen_share_outlined, color: live ? SlColors.tertiary : SlColors.primary),
              const SizedBox(width: SlSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l.shareCardTitle.toUpperCase(),
                            style: SlText.labelMd.copyWith(color: live ? SlColors.tertiary : SlColors.primary),
                          ),
                        ),
                        if (live) SlBadge(l.shareLive, color: SlColors.tertiary, dot: true),
                        const Icon(Icons.chevron_right, size: 18, color: SlColors.onSurfaceVariant),
                      ],
                    ),
                    const SizedBox(height: SlSpace.xs),
                    Text(l.shareCardBody, style: SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant)),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// This phone as a SpaceLink host: start and stop, the address, PIN and QR
/// code, requests to approve, viewers, control and paired devices.
class ShareScreen extends StatefulWidget {
  const ShareScreen({super.key, required this.controller});

  final ShareController controller;

  @override
  State<ShareScreen> createState() => _ShareScreenState();
}

class _ShareScreenState extends State<ShareScreen> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.refreshControl();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Back from Android's accessibility settings: see whether control is on now.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.controller.refreshControl();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final muted = SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant);
    return Scaffold(
      appBar: AppBar(title: Text(l.shareTitle)),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) {
            final c = widget.controller;
            final sharing = c.state == ShareState.sharing;
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: ListView(
                  padding: const EdgeInsets.all(SlSpace.gutter),
                  children: [
                    Text(l.shareIntro, style: muted),
                    const SizedBox(height: SlSpace.gutter),
                    if (c.problem != null) ...[_ProblemCard(controller: c), const SizedBox(height: SlSpace.gutter)],
                    if (sharing) ...[
                      _LiveCard(controller: c),
                      if (c.pending.isNotEmpty) ...[
                        const SizedBox(height: SlSpace.gutter),
                        _RequestsCard(controller: c),
                      ],
                      const SizedBox(height: SlSpace.gutter),
                      _ViewersCard(controller: c),
                      const SizedBox(height: SlSpace.gutter),
                      OutlinedButton.icon(
                        key: const Key('share-stop'),
                        onPressed: c.stop,
                        style: OutlinedButton.styleFrom(foregroundColor: SlColors.error),
                        icon: const Icon(Icons.stop_screen_share_outlined, size: 18),
                        label: Text(l.shareStop),
                      ),
                      const SizedBox(height: SlSpace.sm),
                      Text(l.shareBackgroundNote, style: SlText.bodySm.copyWith(color: SlColors.onSurfaceVariant)),
                    ] else
                      FilledButton.icon(
                        key: const Key('share-start'),
                        onPressed: c.state == ShareState.idle ? c.start : null,
                        icon: const Icon(Icons.screen_share_outlined, size: 18),
                        label: Text(c.state == ShareState.starting ? l.shareStarting : l.shareStart),
                      ),
                    const SizedBox(height: SlSpace.gutter),
                    _ControlCard(controller: c),
                    if (c.devices.isNotEmpty) ...[const SizedBox(height: SlSpace.gutter), _PairedCard(controller: c)],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _ProblemCard extends StatelessWidget {
  const _ProblemCard({required this.controller});

  final ShareController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final text = switch (controller.problem!) {
      ShareProblem.denied => l.shareProblemDenied,
      ShareProblem.portInUse => l.shareProblemPort(controller.port),
      ShareProblem.captureFailed => l.shareProblemCapture,
      ShareProblem.stoppedBySystem => l.shareProblemSystem,
    };
    return SlCard(
      color: SlColors.errorContainer.withValues(alpha: 0.35),
      borderColor: SlColors.error,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline, color: SlColors.error, size: 20),
          const SizedBox(width: SlSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: SlText.bodyMd.copyWith(color: SlColors.onErrorContainer)),
                if (controller.problemDetail case final detail? when detail.isNotEmpty)
                  Text(detail, style: SlText.mono(11, color: SlColors.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveCard extends StatelessWidget {
  const _LiveCard({required this.controller});

  final ShareController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final link = controller.pairingLink;
    final fingerprint = controller.certificate;
    return SlCard(
      borderColor: SlColors.tertiary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SlSectionHeader(
            icon: Icons.screen_share_outlined,
            title: controller.hostName,
            trailing: SlBadge(l.shareLive, color: SlColors.tertiary, dot: true),
          ),
          const SizedBox(height: SlSpace.md),
          Text(l.shareAddress.toUpperCase(), style: SlText.labelSm.copyWith(color: SlColors.onSurfaceVariant)),
          for (final address in controller.addresses)
            SelectableText('$address:${controller.port}', style: SlText.mono(15, color: SlColors.secondary)),
          const SizedBox(height: SlSpace.md),
          Text(l.sharePin.toUpperCase(), style: SlText.labelSm.copyWith(color: SlColors.onSurfaceVariant)),
          SelectableText(
            key: const Key('share-pin'),
            _groupPin(controller.pin ?? ''),
            style: SlText.mono(32, weight: FontWeight.w600, color: SlColors.primary),
          ),
          if (link != null) ...[
            const SizedBox(height: SlSpace.md),
            Center(
              child: Container(
                padding: const EdgeInsets.all(SlSpace.md),
                decoration: const BoxDecoration(color: Colors.white, borderRadius: SlRadius.card),
                child: QrImageView(data: link.toString(), size: 220, backgroundColor: Colors.white),
              ),
            ),
            const SizedBox(height: SlSpace.sm),
            Text(
              l.shareQrHint,
              textAlign: TextAlign.center,
              style: SlText.bodySm.copyWith(color: SlColors.onSurfaceVariant),
            ),
          ],
          if (fingerprint != null) ...[
            const SizedBox(height: SlSpace.md),
            Text(l.shareFingerprint.toUpperCase(), style: SlText.labelSm.copyWith(color: SlColors.onSurfaceVariant)),
            SelectableText(_groupFingerprint(fingerprint), style: SlText.mono(11, color: SlColors.onSurfaceVariant)),
          ],
        ],
      ),
    );
  }

  static String _groupPin(String pin) => pin.length == 6 ? '${pin.substring(0, 3)} ${pin.substring(3)}' : pin;

  static String _groupFingerprint(String hex) =>
      [for (var i = 0; i < hex.length; i += 4) hex.substring(i, i + 4 > hex.length ? hex.length : i + 4)].join(' ');
}

class _RequestsCard extends StatelessWidget {
  const _RequestsCard({required this.controller});

  final ShareController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SlCard(
      borderColor: SlColors.warning,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SlSectionHeader(icon: Icons.notifications_active_outlined, title: l.shareRequests),
          for (final PendingRequest request in controller.pending) ...[
            const SizedBox(height: SlSpace.md),
            Text(request.clientName, style: SlText.bodyLg),
            Text(
              '${request.knownDevice ? l.shareRequestKnown : l.shareRequestNew} · ${request.address}',
              style: SlText.bodySm.copyWith(color: SlColors.onSurfaceVariant),
            ),
            const SizedBox(height: SlSpace.sm),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(onPressed: () => controller.reject(request.id), child: Text(l.shareReject)),
                ),
                const SizedBox(width: SlSpace.sm),
                Expanded(
                  child: FilledButton(onPressed: () => controller.approve(request.id), child: Text(l.shareApprove)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ViewersCard extends StatelessWidget {
  const _ViewersCard({required this.controller});

  final ShareController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final viewers = controller.viewers;
    return SlCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SlSectionHeader(icon: Icons.devices_outlined, title: l.shareViewers),
          const SizedBox(height: SlSpace.sm),
          if (viewers.isEmpty) Text(l.shareNoViewers, style: SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant)),
          for (final ViewerInfo viewer in viewers)
            SlSettingRow(
              icon: _platformIcon(viewer.platform),
              title: viewer.name,
              description:
                  '${viewer.address}${viewer.latency == null ? '' : ' · ${viewer.latency!.inMilliseconds} ms'}',
              trailing: TextButton(onPressed: () => controller.disconnect(viewer.id), child: Text(l.shareDisconnect)),
            ),
        ],
      ),
    );
  }
}

class _ControlCard extends StatelessWidget {
  const _ControlCard({required this.controller});

  final ShareController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final muted = SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant);
    return SlCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SlSectionHeader(
            icon: Icons.touch_app_outlined,
            title: l.shareControlTitle,
            trailing: controller.controlAvailable
                ? const Icon(Icons.check_circle, color: SlColors.tertiary, size: 20)
                : null,
          ),
          const SizedBox(height: SlSpace.sm),
          if (!controller.controlAvailable) ...[
            Text(l.shareControlOff, style: muted),
            const SizedBox(height: SlSpace.md),
            OutlinedButton.icon(
              key: const Key('share-control-settings'),
              onPressed: controller.openControlSettings,
              icon: const Icon(Icons.accessibility_new, size: 18),
              label: Text(l.shareControlOpen),
            ),
          ] else ...[
            Text(l.shareControlReady, style: muted),
            SlSettingRow(
              title: l.shareAllowControl,
              description: l.shareAllowControlBody,
              trailing: Switch(value: controller.allowControl, onChanged: (v) => controller.allowControl = v),
            ),
          ],
          SlSettingRow(
            title: l.shareAsk,
            description: l.shareAskBody,
            trailing: Switch(
              value: controller.askBeforeConnecting,
              onChanged: (v) => controller.askBeforeConnecting = v,
            ),
          ),
        ],
      ),
    );
  }
}

class _PairedCard extends StatelessWidget {
  const _PairedCard({required this.controller});

  final ShareController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SlCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SlSectionHeader(icon: Icons.verified_user_outlined, title: l.sharePaired),
          const SizedBox(height: SlSpace.sm),
          for (final TrustedDevice device in controller.devices)
            SlSettingRow(
              icon: _platformIcon(device.platform),
              title: device.name,
              trailing: TextButton(
                onPressed: () => controller.forget(device.clientId),
                style: TextButton.styleFrom(foregroundColor: SlColors.error),
                child: Text(l.shareForget),
              ),
            ),
        ],
      ),
    );
  }
}

IconData _platformIcon(String platform) => switch (platform) {
  'android' => Icons.smartphone,
  'web' => Icons.language,
  _ => Icons.laptop,
};
