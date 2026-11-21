import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/settings/client_settings.dart';
import '../../l10n/app_localizations.dart';
import '../../ui/sl_theme.dart';
import '../../ui/sl_widgets.dart';
import '../connection/connection_controller.dart';
import '../input/input_layer.dart';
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
  bool _keyboard = false;

  static bool get _canRotate =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  @override
  void initState() {
    super.initState();
    if (_canRotate) {
      // The host's screen gets the whole display; a swipe from an edge shows the system bars.
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
  }

  @override
  void dispose() {
    if (_orientation != _Orientation.auto) {
      SystemChrome.setPreferredOrientations(const []);
    }
    if (_canRotate) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    super.dispose();
  }

  bool _savingScreenshot = false;

  /// Gets a full-resolution screenshot from the host and saves it on this device.
  Future<void> _screenshot(BuildContext context) async {
    if (_savingScreenshot) {
      return;
    }
    _savingScreenshot = true;
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final shot = await widget.controller.takeScreenshot(screenshotFileName(DateTime.now()));
      final where = shot.savedTo;
      messenger.showSnackBar(
        SnackBar(
          key: const Key('screenshot-result'),
          content: Text(
            !shot.received
                ? l.screenshotFailed
                : where == null
                ? l.screenshotNotSaved
                : l.screenshotSaved(where),
          ),
        ),
      );
    } finally {
      _savingScreenshot = false;
    }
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
    final physical = View.of(context).physicalSize;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => controller.reportScreenSize(physical.width.round(), physical.height.round()),
    );
    final latency = controller.latency;
    final size = MediaQuery.sizeOf(context);
    // A phone held sideways: the dock moves to the right edge so the picture gets the height.
    final side = size.width > size.height && size.height < 520;
    final compact = side || size.width < _DockItem.compactBelow;

    final stats = [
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
        _Stat(key: const Key('hud-bitrate'), text: '${mbps.toStringAsFixed(1)} Mbps', color: SlColors.primary),
    ];

    final dockItems = <Widget>[
      if (controller.inputAllowed) ...[
        _DockItem(
          key: const Key('dock-touch-mode'),
          compact: compact,
          icon: widget.settings.touchMode == TouchMode.direct ? Icons.touch_app_outlined : Icons.mouse_outlined,
          label: widget.settings.touchMode == TouchMode.direct ? l.touchModeDirect : l.touchModeTrackpad,
          onTap: () => widget.settings.setTouchMode(
            widget.settings.touchMode == TouchMode.direct ? TouchMode.trackpad : TouchMode.direct,
          ),
        ),
        _DockItem(
          key: const Key('dock-keyboard'),
          compact: compact,
          icon: Icons.keyboard_outlined,
          label: l.keyboard,
          selected: _keyboard,
          onTap: () => setState(() => _keyboard = !_keyboard),
        ),
      ] else
        Padding(
          key: const Key('view-only'),
          padding: const EdgeInsets.all(SlSpace.sm),
          child: Tooltip(
            message: '${l.viewOnly}. ${l.viewOnlyHelp}',
            child: compact
                ? const Icon(Icons.visibility_outlined, size: 20, color: SlColors.outline)
                : SlBadge(l.viewOnly, color: SlColors.outline, icon: Icons.visibility_outlined),
          ),
        ),
      if (_canRotate)
        _DockItem(
          key: const Key('dock-rotate'),
          compact: compact,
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
        key: const Key('dock-screenshot'),
        compact: compact,
        icon: Icons.photo_camera_outlined,
        label: l.screenshot,
        onTap: () => _screenshot(context),
      ),
      _DockItem(
        key: const Key('dock-picture'),
        compact: compact,
        icon: Icons.tune,
        label: l.pictureOptions,
        onTap: () => showPictureOptions(context, widget.settings),
      ),
      _DockItem(
        key: const Key('dock-stats'),
        compact: compact,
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
    ];

    final disconnect = Tooltip(
      message: l.disconnect,
      child: OutlinedButton.icon(
        key: const Key('disconnect'),
        onPressed: controller.disconnect,
        style: OutlinedButton.styleFrom(
          foregroundColor: SlColors.error,
          backgroundColor: SlColors.errorContainer.withValues(alpha: 0.25),
          side: BorderSide(color: SlColors.error.withValues(alpha: 0.4)),
          padding: compact ? const EdgeInsets.symmetric(horizontal: SlSpace.md) : null,
          minimumSize: compact ? const Size(44, 40) : null,
        ),
        icon: const Icon(Icons.power_settings_new, size: 18),
        label: compact ? const SizedBox.shrink() : Text(l.disconnect),
      ),
    );

    final viewport = Column(
      children: [
        Expanded(
          child: controller.textureId != null && controller.video != null
              ? RemotePicture(controller: controller, settings: widget.settings)
              : _Waiting(controller: controller),
        ),
        if (_keyboard && controller.inputAllowed) ...[
          const SizedBox(height: SlSpace.sm),
          SoftKeyboardBar(key: const Key('soft-keyboard'), send: controller.sendInput),
        ],
      ],
    );

    final panel = BoxDecoration(
      color: SlColors.low,
      borderRadius: SlRadius.overlay,
      border: Border.all(color: SlColors.outlineVariant),
    );

    final Widget body;
    if (side) {
      // A phone held sideways, often in a browser with its own bars: little
      // height. The readouts give way first (they are on the Performance page
      // too), then the buttons go into two columns, so none is cut off.
      final dockHeight = size.height - MediaQuery.paddingOf(context).vertical - 2 * SlSpace.sm;
      final showStats = dockHeight >= 420;
      const itemExtent = 44.0;
      final forItems = dockHeight - 2 * SlSpace.sm - (showStats ? 96 : 0) - 52;
      final perColumn = math.max(1, (forItems / itemExtent).floor());
      final columns = (dockItems.length / perColumn).ceil().clamp(1, 2);
      body = Row(
        children: [
          Expanded(child: viewport),
          const SizedBox(width: SlSpace.sm),
          Container(
            key: const Key('side-dock'),
            width: columns == 1 ? 64 : 112,
            padding: const EdgeInsets.symmetric(vertical: SlSpace.sm),
            decoration: panel,
            child: Column(
              children: [
                if (showStats) ...[
                  Text(
                    controller.videoFps == null ? '—' : '${controller.videoFps}',
                    style: SlText.mono(13, color: SlColors.secondary),
                  ),
                  Text('FPS', style: SlText.labelSm.copyWith(color: SlColors.outline)),
                  const SizedBox(height: SlSpace.xs),
                  Text(
                    latency == null ? '—' : (latency.inMicroseconds / 1000).toStringAsFixed(0),
                    style: SlText.mono(13, color: SlColors.tertiary),
                  ),
                  Text('ms', style: SlText.labelSm.copyWith(color: SlColors.outline)),
                  const Divider(height: SlSpace.lg),
                ],
                Expanded(
                  child: SingleChildScrollView(
                    child: columns == 1
                        ? Column(children: dockItems)
                        : Wrap(alignment: WrapAlignment.center, children: dockItems),
                  ),
                ),
                const SizedBox(height: SlSpace.xs),
                disconnect,
              ],
            ),
          ),
        ],
      );
    } else {
      body = Column(
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: SlSpace.md, vertical: SlSpace.sm),
              decoration: panel,
              child: Wrap(
                spacing: SlSpace.md,
                runSpacing: SlSpace.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: stats,
              ),
            ),
          ),
          const SizedBox(height: SlSpace.md),
          Expanded(child: viewport),
          const SizedBox(height: SlSpace.md),
          Container(
            padding: const EdgeInsets.all(SlSpace.sm),
            decoration: panel,
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(children: dockItems),
                  ),
                ),
                const SizedBox(width: SlSpace.sm),
                disconnect,
              ],
            ),
          ),
        ],
      );
    }

    return Scaffold(
      backgroundColor: SlColors.lowest,
      body: SafeArea(
        child: Padding(padding: EdgeInsets.all(side ? SlSpace.sm : SlSpace.md), child: body),
      ),
    );
  }
}

/// SpaceLink 2026-11-21 14-05-09.png
String screenshotFileName(DateTime time) {
  String two(int v) => v.toString().padLeft(2, '0');
  return 'SpaceLink ${time.year}-${two(time.month)}-${two(time.day)} ${two(time.hour)}-${two(time.minute)}-${two(time.second)}.png';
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
          SlSettingRow(title: l.touchModeTitle, description: l.touchModeHelp),
          SegmentedButton<TouchMode>(
            key: const Key('touch-mode'),
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: TouchMode.direct,
                label: Text(l.touchModeDirect),
                icon: const Icon(Icons.touch_app_outlined),
              ),
              ButtonSegment(
                value: TouchMode.trackpad,
                label: Text(l.touchModeTrackpad),
                icon: const Icon(Icons.mouse_outlined),
              ),
            ],
            selected: {settings.touchMode},
            onSelectionChanged: (selection) => settings.setTouchMode(selection.first),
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
  const _DockItem({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    required this.compact,
    this.selected = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;

  /// Icon only, with the label as tooltip.
  final bool compact;

  /// Below this width the dock shows icons only, with the label as tooltip.
  static const compactBelow = 600.0;

  @override
  Widget build(BuildContext context) {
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
              Icon(icon, size: 20, color: selected ? SlColors.primary : SlColors.onSurfaceVariant),
              if (!compact) ...[
                const SizedBox(width: SlSpace.xs),
                Text(
                  label,
                  style: SlText.labelMd.copyWith(color: selected ? SlColors.primary : SlColors.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
