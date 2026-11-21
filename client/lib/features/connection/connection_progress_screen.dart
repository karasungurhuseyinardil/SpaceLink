import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../core/app_info.dart';
import '../../core/protocol/messages.dart';
import '../../core/protocol_info.dart';
import '../../core/session/host_connection.dart';
import '../../l10n/app_localizations.dart';
import '../../platform/platform_services.dart' show openTrustPage;
import '../../ui/sl_theme.dart';
import '../../ui/sl_widgets.dart';
import 'connection_controller.dart';
import 'diagnosis_sheet.dart';

/// Shown while connecting and when an attempt or session has failed.
/// Design: mobile-02-connecting-errors.
class ConnectionProgressScreen extends StatelessWidget {
  const ConnectionProgressScreen({super.key, required this.controller});

  final ConnectionController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final target = controller.target;
    final connecting = controller.status == ConnectionStatus.connecting || controller.reconnecting;
    final hostLabel = controller.targetName ?? target?.host ?? '';

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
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
                      key: const Key('progress-close'),
                      tooltip: l.close,
                      onPressed: connecting ? controller.cancel : controller.dismissProblem,
                      icon: const Icon(Icons.close, color: SlColors.onSurfaceVariant),
                    ),
                  ],
                ),
                const SizedBox(height: SlSpace.md),
                if (target != null)
                  SlCard(
                    color: SlColors.lowest,
                    padding: const EdgeInsets.symmetric(horizontal: SlSpace.md, vertical: SlSpace.sm),
                    child: Row(
                      children: [
                        const Icon(Icons.desktop_windows_outlined, size: 16, color: SlColors.onSurfaceVariant),
                        const SizedBox(width: SlSpace.sm),
                        Expanded(
                          child: Text(
                            hostLabel.toUpperCase(),
                            style: SlText.mono(12, color: SlColors.onSurface),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text('${target.host}:${target.port}', style: SlText.mono(12, color: SlColors.secondary)),
                      ],
                    ),
                  ),
                const SizedBox(height: SlSpace.md),
                if (connecting)
                  _Connecting(
                    hostLabel: hostLabel,
                    onCancel: controller.cancel,
                    reconnectAttempt: controller.reconnecting ? controller.reconnectAttempt : null,
                  )
                else if (controller.problem case final problem?)
                  _Problem(problem: problem, controller: controller),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Connecting extends StatelessWidget {
  const _Connecting({required this.hostLabel, required this.onCancel, this.reconnectAttempt});

  final String hostLabel;
  final VoidCallback onCancel;

  /// Set while getting a dropped session back: attempts made so far.
  final int? reconnectAttempt;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SlCard(
      padding: const EdgeInsets.all(SlSpace.lg),
      child: Column(
        children: [
          const SizedBox(height: SlSpace.md),
          Container(
            width: 112,
            height: 112,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: SlRadius.card,
              border: Border.all(color: SlColors.secondary),
            ),
            child: const SizedBox(
              width: 36,
              height: 36,
              child: CircularProgressIndicator(strokeWidth: 3, color: SlColors.primary),
            ),
          ),
          const SizedBox(height: SlSpace.lg),
          Text(
            reconnectAttempt == null ? l.connectingTitle(hostLabel) : l.reconnectingTitle(hostLabel),
            key: const Key('connecting-title'),
            style: SlText.headlineMd,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: SlSpace.xs),
          Text(
            reconnectAttempt == null ? l.connectingSubtitle : l.reconnectingSubtitle(reconnectAttempt!),
            style: SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: SlSpace.lg),
          const Divider(),
          const SizedBox(height: SlSpace.md),
          _Step(
            index: 1,
            title: l.stepHandshake,
            state: SlBadge(l.stepInProgress, color: SlColors.secondary),
            active: true,
          ),
          const SizedBox(height: SlSpace.sm),
          _Step(
            index: 2,
            title: l.stepAuth,
            state: SlBadge(l.stepQueued, color: SlColors.outline),
          ),
          const SizedBox(height: SlSpace.sm),
          _Step(
            index: 3,
            title: l.stepVideo,
            state: SlBadge(l.stepQueued, color: SlColors.outline),
          ),
          const SizedBox(height: SlSpace.lg),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const Key('cancel-connect'),
              onPressed: onCancel,
              icon: const Icon(Icons.cancel_outlined, size: 18, color: SlColors.error),
              label: Text(l.cancelConnect),
            ),
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.index, required this.title, required this.state, this.active = false});

  final int index;
  final String title;
  final Widget state;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final row = Container(
      padding: const EdgeInsets.all(SlSpace.md),
      decoration: BoxDecoration(
        color: active ? SlColors.high : SlColors.lowest,
        borderRadius: SlRadius.control,
        border: Border.all(color: SlColors.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '$index. $title',
              style: SlText.bodyLg.copyWith(color: active ? SlColors.onSurface : SlColors.outline),
            ),
          ),
          const SizedBox(width: SlSpace.sm),
          state,
        ],
      ),
    );
    return row;
  }
}

class _Problem extends StatelessWidget {
  const _Problem({required this.problem, required this.controller});

  final ConnectionProblem problem;
  final ConnectionController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final target = controller.target;
    final address = target == null ? '' : '${target.host}:${target.port}';

    final (IconData icon, String title, String body, String code, bool canRetry) = switch (problem) {
      ConnectFailed(kind: ConnectionFailure.timeout) => (
        Icons.cloud_off_outlined,
        l.problemOfflineTitle,
        l.problemTimeoutBody(address),
        'HOST_TIMEOUT',
        true,
      ),
      ConnectFailed(kind: ConnectionFailure.unreachable) => (
        Icons.cloud_off_outlined,
        l.problemOfflineTitle,
        kIsWeb
            ? '${l.problemUnreachableBody(address, ProtocolInfo.defaultPort)}\n\n${l.problemUnreachableWeb}'
            : l.problemUnreachableBody(address, ProtocolInfo.defaultPort),
        'HOST_UNREACHABLE',
        true,
      ),
      // Cancelling clears the problem, so this case is not shown; listed for completeness.
      ConnectFailed(kind: ConnectionFailure.cancelled) => (Icons.close, l.problemOfflineTitle, '', 'CANCELLED', true),
      ConnectFailed(kind: ConnectionFailure.certificateChanged) => (
        Icons.gpp_bad_outlined,
        l.problemCertificateTitle,
        l.problemCertificateBody,
        'CERTIFICATE_CHANGED',
        false,
      ),
      ConnectFailed(kind: ConnectionFailure.notSpaceLink) => (
        Icons.help_outline,
        l.problemNotSpaceLinkTitle,
        l.problemNotSpaceLinkBody(address),
        'NOT_SPACELINK_HOST',
        true,
      ),
      ConnectRejected(reason: PairingRejectReasons.hostRejected) => (
        Icons.gpp_maybe_outlined,
        l.problemRejectedTitle,
        l.pairHostRejectedBody,
        'PAIRING_REJECTED',
        true,
      ),
      ConnectRejected(reason: PairingRejectReasons.tooManyAttempts) => (
        Icons.gpp_maybe_outlined,
        l.problemRejectedTitle,
        l.pairTooManyBody,
        'TOO_MANY_ATTEMPTS',
        true,
      ),
      ConnectRejected(reason: PairingRejectReasons.timeout) => (
        Icons.timer_off_outlined,
        l.problemRejectedTitle,
        l.pairTimeoutBody,
        'PAIRING_TIMEOUT',
        true,
      ),
      ConnectRejected(reason: PairingRejectReasons.cooldown) => (
        Icons.timer_outlined,
        l.problemRejectedTitle,
        l.pairCooldownBody,
        'PAIRING_COOLDOWN',
        true,
      ),
      ConnectRejected(reason: RejectReasons.versionMismatch, :final hostProtocolVersion) => (
        Icons.gpp_maybe_outlined,
        l.problemRejectedTitle,
        l.problemVersionBody(hostProtocolVersion, ProtocolInfo.version),
        'VERSION_MISMATCH',
        false,
      ),
      ConnectRejected(:final reason, :final hostMessage) => (
        Icons.gpp_maybe_outlined,
        l.problemRejectedTitle,
        hostMessage,
        reason.toUpperCase(),
        false,
      ),
      SessionEnded(end: SessionEnd.hostEnded) => (
        Icons.link_off,
        l.problemEndedTitle,
        l.problemHostEndedBody,
        'HOST_DISCONNECT',
        true,
      ),
      SessionEnded(end: SessionEnd.protocolError) => (
        Icons.link_off,
        l.problemEndedTitle,
        l.problemProtocolBody,
        'PROTOCOL_ERROR',
        true,
      ),
      SessionEnded() => (Icons.link_off, l.problemEndedTitle, l.problemLostBody, 'CONNECTION_LOST', true),
    };

    return SlCard(
      borderColor: SlColors.error.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SlIconBox(icon, color: SlColors.error),
              const SizedBox(width: SlSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: SlText.headlineMd),
                    const SizedBox(height: SlSpace.xs),
                    Text(
                      body,
                      key: const Key('problem-body'),
                      style: SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: SlSpace.md),
          Container(
            padding: const EdgeInsets.all(SlSpace.md),
            decoration: BoxDecoration(
              color: SlColors.lowest,
              borderRadius: SlRadius.control,
              border: Border.all(color: SlColors.outlineVariant),
            ),
            child: Text('${l.errorCode}: $code', style: SlText.mono(12, color: SlColors.error)),
          ),
          const SizedBox(height: SlSpace.md),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: SlSpace.sm,
            runSpacing: SlSpace.sm,
            children: [
              if (kIsWeb &&
                  target != null &&
                  problem is ConnectFailed &&
                  (problem as ConnectFailed).kind == ConnectionFailure.unreachable)
                OutlinedButton.icon(
                  key: const Key('trust-certificate'),
                  onPressed: () => openTrustPage(target),
                  icon: const Icon(Icons.lock_open_outlined, size: 18),
                  label: Text(l.trustCertificate),
                ),
              if (problem case ConnectFailed(kind: ConnectionFailure.certificateChanged, hostId: _?))
                OutlinedButton.icon(
                  key: const Key('forget-host'),
                  onPressed: controller.forgetHostAndRetry,
                  icon: const Icon(Icons.restart_alt, size: 18, color: SlColors.error),
                  label: Text(l.forgetAndPair),
                ),
              if (target != null)
                OutlinedButton.icon(
                  key: const Key('diagnose'),
                  onPressed: () => showDiagnosisSheet(context, target),
                  icon: const Icon(Icons.network_check, size: 18),
                  label: Text(l.diagnose),
                ),
              OutlinedButton.icon(
                key: const Key('choose-other'),
                onPressed: controller.dismissProblem,
                icon: const Icon(Icons.devices_other, size: 18),
                label: Text(l.chooseOther),
              ),
              if (canRetry)
                FilledButton.icon(
                  key: const Key('retry'),
                  onPressed: controller.retry,
                  icon: const Icon(Icons.refresh, size: 18),
                  label: Text(l.retry),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
