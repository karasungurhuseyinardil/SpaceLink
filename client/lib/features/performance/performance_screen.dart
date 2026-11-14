import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../platform/platform_services.dart';
import '../../ui/sl_theme.dart';
import '../../ui/sl_widgets.dart';
import '../../ui/sparkline.dart';
import '../connection/connection_controller.dart';

/// Live session telemetry: latency, frame rate, bitrate over the last
/// minute, and session totals. After a session ends its last minute stays
/// visible until the next connection.
class PerformanceScreen extends StatelessWidget {
  const PerformanceScreen({super.key, required this.controller, required this.onFindHost});

  final ConnectionController controller;

  /// Leads to host selection from the idle state.
  final VoidCallback onFindHost;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final live = controller.status == ConnectionStatus.connected;
        final hasHistory = controller.fpsHistory.isNotEmpty;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.all(SlSpace.gutter),
              children: [
                SlSectionHeader(
                  title: l.tabPerformance,
                  style: SlText.headlineLg,
                  trailing: live
                      ? SlBadge(l.perfLive, color: SlColors.tertiary, dot: true)
                      : hasHistory
                      ? SlBadge(l.perfLastSession, color: SlColors.outline)
                      : null,
                ),
                const SizedBox(height: SlSpace.gutter),
                if (!live && !hasHistory)
                  SlCard(
                    key: const Key('perf-idle'),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SlIconBox(Icons.insights),
                        const SizedBox(height: SlSpace.md),
                        Text(l.perfNotConnected, style: SlText.headlineMd),
                        const SizedBox(height: SlSpace.xs),
                        Text(l.performanceBody, style: SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant)),
                        const SizedBox(height: SlSpace.md),
                        FilledButton.icon(
                          onPressed: onFindHost,
                          icon: const Icon(Icons.explore_outlined, size: 18),
                          label: Text(l.perfFindHost),
                        ),
                      ],
                    ),
                  )
                else
                  ..._graphs(context, l, live),
              ],
            ),
          ),
        );
      },
    );
  }

  List<Widget> _graphs(BuildContext context, AppLocalizations l, bool live) {
    final c = controller;
    final latency = c.latencyHistory.whereType<double>();
    final lastLatency = latency.isEmpty ? null : latency.last;
    final video = c.video;
    final since = c.connectedSince;
    final decoder = videoDecoderName();

    return [
      _GraphCard(
        key: const Key('perf-latency'),
        title: l.perfLatency,
        value: lastLatency == null ? '—' : '${lastLatency.toStringAsFixed(1)} ms',
        samples: c.latencyHistory,
        color: SlColors.tertiary,
      ),
      const SizedBox(height: SlSpace.md),
      _GraphCard(
        key: const Key('perf-fps'),
        title: l.perfFrameRate,
        value: c.fpsHistory.isEmpty ? '—' : '${c.fpsHistory.last.round()} FPS',
        samples: c.fpsHistory,
        color: SlColors.secondary,
      ),
      const SizedBox(height: SlSpace.md),
      _GraphCard(
        key: const Key('perf-bitrate'),
        title: l.perfBitrate,
        value: c.mbpsHistory.isEmpty ? '—' : '${c.mbpsHistory.last.toStringAsFixed(1)} Mbps',
        samples: c.mbpsHistory,
        color: SlColors.primary,
      ),
      const SizedBox(height: SlSpace.md),
      SlCard(
        child: Wrap(
          spacing: SlSpace.sm,
          runSpacing: SlSpace.sm,
          children: [
            if (live && c.connectedHostName != null) SlStatTile(label: l.perfHost, value: c.connectedHostName!),
            if (video != null)
              SlStatTile(label: l.perfResolution, value: '${video.width}×${video.height} @ ${video.framesPerSecond}'),
            if (video != null)
              SlStatTile(label: l.perfTarget, value: '${(video.bitrateKbps / 1000).toStringAsFixed(1)} Mbps'),
            if (since != null) SlStatTile(label: l.perfDuration, value: _duration(DateTime.now().difference(since))),
            SlStatTile(label: l.perfFrames, value: '${c.framesShown}'),
            SlStatTile(label: l.perfData, value: '${(c.videoBytes / 1e6).toStringAsFixed(1)} MB'),
            SlStatTile(
              label: l.perfDecoder,
              value: c.videoUnsupported || decoder == null ? l.perfDecoderNone : decoder,
            ),
          ],
        ),
      ),
    ];
  }

  static String _duration(Duration d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.inHours)}:${two(d.inMinutes % 60)}:${two(d.inSeconds % 60)}';
  }
}

class _GraphCard extends StatelessWidget {
  const _GraphCard({super.key, required this.title, required this.value, required this.samples, required this.color});

  final String title;
  final String value;
  final List<double?> samples;
  final Color color;

  @override
  Widget build(BuildContext context) => SlCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: SlText.bodyLg)),
            Text(value, style: SlText.mono(15, color: color)),
          ],
        ),
        const SizedBox(height: SlSpace.md),
        Sparkline(samples: samples, capacity: ConnectionController.historyLength, color: color),
      ],
    ),
  );
}
