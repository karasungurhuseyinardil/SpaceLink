import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/settings/client_settings.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/sl_theme.dart';
import '../../ui/sl_widgets.dart';
import '../connection/connection_controller.dart';
import '../performance/performance_screen.dart';

/// The connected state: status HUD, the host's screen, and the control dock.
/// Design: mobile-04-connected-hud.
///
/// The dock holds the orientation lock (phones and tablets), the picture
/// options and disconnect.
class ConnectedScreen extends StatefulWidget {
  const ConnectedScreen({super.key, required this.controller, required this.settings});

  final ConnectionController controller;
  final ClientSettings settings;

  @override
  State<ConnectedScreen> createState() => _ConnectedScreenState();
}

/// Orientation lock cycle of the rotate button.
enum _Orientation { auto, landscape, portrait }

class _ConnectedScreenState extends State<ConnectedScreen> {
  _Orientation _orientation = _Orientation.auto;

  static bool get _canRotate =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void dispose() {
    if (_orientation != _Orientation.auto) {
      SystemChrome.setPreferredOrientations(const []);
    }
    super.dispose();
  }

  void _rotate() {
    final next = _Orientation.values[(_orientation.index + 1) % _Orientation.values.length];
    setState(() => _orientation = next);
    SystemChrome.setPreferredOrientations(switch (next) {
      _Orientation.auto => const [],
      _Orientation.landscape => const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight],
      _Orientation.portrait => const [DeviceOrientation.portraitUp],
    });
  }

  @override
  Widget build(BuildContext context) =>
      ListenableBuilder(listenable: widget.settings, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final controller = widget.controller;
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
                      if (controller.videoMbps case final mbps?)
                        _Stat(
                          key: const Key('hud-bitrate'),
                          text: '${mbps.toStringAsFixed(1)} Mbps',
                          color: SlColors.primary,
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: SlSpace.md),

              // Viewport.
              Expanded(
                child: controller.textureId != null && controller.video != null
                    ? _Picture(
                        textureId: controller.textureId!,
                        width: controller.video!.width,
                        height: controller.video!.height,
                        fit: widget.settings.pictureFit,
                      )
                    : _Waiting(controller: controller),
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
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            if (_canRotate)
                              _DockItem(
                                key: const Key('dock-rotate'),
                                icon: switch (_orientation) {
                                  _Orientation.auto => Icons.screen_rotation_outlined,
                                  _Orientation.landscape => Icons.stay_current_landscape,
                                  _Orientation.portrait => Icons.stay_current_portrait,
                                },
                                label: switch (_orientation) {
                                  _Orientation.auto => l.orientationAuto,
                                  _Orientation.landscape => l.orientationLandscape,
                                  _Orientation.portrait => l.orientationPortrait,
                                },
                                onTap: _rotate,
                              ),
                            _DockItem(
                              key: const Key('dock-picture'),
                              icon: Icons.tune,
                              label: l.pictureOptions,
                              onTap: () => showPictureOptions(context, widget.settings),
                            ),
                            _DockItem(
                              key: const Key('dock-stats'),
                              icon: Icons.insights,
                              label: l.tabPerformance,
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => Scaffold(
                                    appBar: AppBar(),
                                    body: SafeArea(
                                      child: PerformanceScreen(controller: controller, onFindHost: () {}),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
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

/// Before the first picture: host name and what is being waited for.
class _Waiting extends StatelessWidget {
  const _Waiting({required this.controller});

  final ConnectionController controller;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Container(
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
          if (!controller.videoUnsupported) ...[
            const SizedBox(height: SlSpace.md),
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: SlColors.secondary),
            ),
          ],
        ],
      ),
    );
  }
}

/// Picture fit and keep-screen-on, from the dock.
Future<void> showPictureOptions(BuildContext context, ClientSettings settings) => showModalBottomSheet<void>(
  context: context,
  builder: (_) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.all(SlSpace.margin),
      child: PictureOptions(settings: settings),
    ),
  ),
);

/// Picture fit and keep-screen-on controls. Used in the dock sheet and in Settings.
class PictureOptions extends StatelessWidget {
  const PictureOptions({super.key, required this.settings});

  final ClientSettings settings;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SlSettingRow(title: l.pictureFitTitle, description: l.pictureFitHelp),
          SegmentedButton<PictureFit>(
            key: const Key('picture-fit'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: PictureFit.contain,
                label: Text(l.pictureFitContain),
                icon: const Icon(Icons.fit_screen_outlined),
              ),
              ButtonSegment(value: PictureFit.cover, label: Text(l.pictureFitCover), icon: const Icon(Icons.crop_free)),
            ],
            selected: {settings.pictureFit},
            onSelectionChanged: (selection) => settings.setPictureFit(selection.first),
          ),
          const SizedBox(height: SlSpace.sm),
          const Divider(),
          SlSettingRow(
            title: l.settingsWakelock,
            description: l.settingsWakelockHelp,
            trailing: Switch(
              key: const Key('keep-screen-on'),
              value: settings.keepScreenOn,
              onChanged: settings.setKeepScreenOn,
            ),
          ),
        ],
      ),
    );
  }
}

/// The decoded host screen: letterboxed ([PictureFit.contain]) or filling
/// the viewport with the edges cropped ([PictureFit.cover]).
class _Picture extends StatelessWidget {
  const _Picture({required this.textureId, required this.width, required this.height, required this.fit});

  final int textureId;
  final int width;
  final int height;
  final PictureFit fit;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: SlRadius.card,
    child: ColoredBox(
      color: Colors.black,
      child: SizedBox.expand(
        child: FittedBox(
          fit: fit == PictureFit.cover ? BoxFit.cover : BoxFit.contain,
          clipBehavior: Clip.hardEdge,
          child: SizedBox(
            width: width.toDouble(),
            height: height.toDouble(),
            child: Texture(key: const Key('hud-picture'), textureId: textureId, filterQuality: FilterQuality.medium),
          ),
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
  const _DockItem({super.key, required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// Below this width the dock shows icons only, with the label as tooltip.
  static const compactBelow = 600.0;

  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < compactBelow;
    return Tooltip(
      message: compact ? label : '',
      child: InkWell(
        borderRadius: SlRadius.control,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(SlSpace.sm + 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: SlColors.onSurfaceVariant),
              if (!compact) ...[
                const SizedBox(width: SlSpace.xs),
                Text(label, style: SlText.labelMd.copyWith(color: SlColors.onSurfaceVariant)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
