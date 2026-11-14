import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../ui/sl_theme.dart';
import '../../ui/sl_widgets.dart';
import '../connection/connection_controller.dart';

/// The connected state: status HUD, the host's screen, and the control dock.
/// Design: mobile-04-connected-hud.
///
/// Input does not exist yet (milestone 3), so the input controls are shown
/// disabled. On the web the picture is not decoded yet (milestone 4).
class ConnectedScreen extends StatelessWidget {
  const ConnectedScreen({super.key, required this.controller});

  final ConnectionController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final latency = controller.latency;

    return Scaffold(
      backgroundColor: SlColors.lowest,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(SlSpace.md),
          child: Column(
            children: [
              // Status strip.
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: SlSpace.md, vertical: SlSpace.sm),
                  decoration: BoxDecoration(
                    color: SlColors.low,
                    borderRadius: SlRadius.overlay,
                    border: Border.all(color: SlColors.outlineVariant),
                  ),
                  child: Wrap(
                    spacing: SlSpace.md,
                    runSpacing: SlSpace.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _Stat(dot: true, text: l.connected, color: SlColors.onSurface),
                      _Stat(
                        key: const Key('hud-latency'),
                        icon: Icons.speed,
                        text: latency == null ? l.latencyMeasuring : l.latencyValue(formatLatency(latency)),
                        color: SlColors.tertiary,
                      ),
                      _Stat(
                        key: const Key('hud-fps'),
                        text: controller.videoFps == null ? '— FPS' : '${controller.videoFps} FPS',
                        color: controller.videoFps == null ? SlColors.outline : SlColors.secondary,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: SlSpace.md),

              // Viewport.
              Expanded(
                child: controller.textureId != null && controller.video != null
                    ? _Picture(textureId: controller.textureId!, width: controller.video!.width, height: controller.video!.height)
                    : Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: SlColors.background,
                    borderRadius: SlRadius.card,
                    border: Border.all(color: SlColors.outlineVariant),
                  ),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(SlSpace.margin),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SlIconBox(Icons.desktop_windows_outlined, size: 56),
                      const SizedBox(height: SlSpace.lg),
                      Text(
                        l.connectedTo(controller.connectedHostName ?? ''),
                        key: const Key('hud-host'),
                        style: SlText.headlineMd,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: SlSpace.sm),
                      Text(
                        controller.videoUnsupported ? l.noVideoYet : l.videoWaiting,
                        key: const Key('hud-video-state'),
                        style: SlText.bodyMd.copyWith(color: SlColors.onSurfaceVariant),
                        textAlign: TextAlign.center,
                      ),
                      if (controller.videoUnsupported) ...[
                        const SizedBox(height: SlSpace.md),
                        const SoonBadge(),
                      ] else ...[
                        const SizedBox(height: SlSpace.md),
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: SlColors.secondary),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: SlSpace.md),

              // Control dock.
              Container(
                padding: const EdgeInsets.all(SlSpace.sm),
                decoration: BoxDecoration(
                  color: SlColors.low,
                  borderRadius: SlRadius.overlay,
                  border: Border.all(color: SlColors.outlineVariant),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Unavailable(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _DockItem(icon: Icons.mouse_outlined, label: l.inputMouse),
                              _DockItem(icon: Icons.edit_outlined, label: l.inputPen),
                              const _DockItem(icon: Icons.keyboard_outlined),
                              const _DockItem(icon: Icons.screen_rotation_outlined),
                              const _DockItem(icon: Icons.tune),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: SlSpace.sm),
                    OutlinedButton.icon(
                      key: const Key('disconnect'),
                      onPressed: controller.disconnect,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: SlColors.error,
                        backgroundColor: SlColors.errorContainer.withValues(alpha: 0.25),
                        side: BorderSide(color: SlColors.error.withValues(alpha: 0.4)),
                      ),
                      icon: const Icon(Icons.power_settings_new, size: 18),
                      label: Text(l.disconnect),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The decoded host screen, letterboxed to keep its aspect ratio.
class _Picture extends StatelessWidget {
  const _Picture({required this.textureId, required this.width, required this.height});

  final int textureId;
  final int width;
  final int height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: SlRadius.card,
    child: ColoredBox(
      color: Colors.black,
      child: Center(
        child: AspectRatio(
          aspectRatio: width / height,
          child: Texture(key: const Key('hud-picture'), textureId: textureId, filterQuality: FilterQuality.medium),
        ),
      ),
    ),
  );
}

class _Stat extends StatelessWidget {
  const _Stat({super.key, required this.text, required this.color, this.icon, this.dot = false});

  final String text;
  final Color color;
  final IconData? icon;
  final bool dot;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (dot) ...[
        Container(
          width: 8,
          height: 8,
          decoration: const BoxDecoration(color: SlColors.tertiary, shape: BoxShape.circle),
        ),
        const SizedBox(width: SlSpace.sm),
      ],
      if (icon != null) ...[Icon(icon, size: 15, color: color), const SizedBox(width: SlSpace.xs)],
      Text(text, style: SlText.labelMd.copyWith(color: color)),
    ],
  );
}

class _DockItem extends StatelessWidget {
  const _DockItem({required this.icon, this.label});

  final IconData icon;
  final String? label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: SlSpace.sm, vertical: SlSpace.sm),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20, color: SlColors.onSurfaceVariant),
        if (label != null) ...[
          const SizedBox(width: SlSpace.xs),
          Text(label!, style: SlText.labelMd.copyWith(color: SlColors.onSurfaceVariant)),
        ],
      ],
    ),
  );
}
