import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'sl_theme.dart';

/// Hairline-framed surface: the basic container of the design system.
class SlCard extends StatelessWidget {
  const SlCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(SlSpace.gutter),
    this.color = SlColors.low,
    this.borderColor = SlColors.outlineVariant,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color color;
  final Color borderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color,
        borderRadius: SlRadius.card,
        border: Border.all(color: borderColor),
      ),
      child: child,
    );
    if (onTap == null) {
      return card;
    }
    return Material(
      type: MaterialType.transparency,
      child: InkWell(borderRadius: SlRadius.card, onTap: onTap, child: card),
    );
  }
}

/// Monospaced status tag: 22 px high, 4 px radius, tinted by [color].
class SlBadge extends StatelessWidget {
  const SlBadge(this.text, {super.key, this.color = SlColors.onSurfaceVariant, this.dot = false, this.icon});

  final String text;
  final Color color;
  final bool dot;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 22),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: SlRadius.control,
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          if (icon != null) ...[
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(text, style: SlText.labelMd.copyWith(color: color)),
          ),
        ],
      ),
    );
  }
}

/// Marks a part of the UI whose feature is not built yet.
class SoonBadge extends StatelessWidget {
  const SoonBadge({super.key});

  @override
  Widget build(BuildContext context) =>
      SlBadge(AppLocalizations.of(context).soon, color: SlColors.outline, icon: Icons.schedule);
}

/// Shows [child] dimmed and non-interactive: the design's layout for a
/// feature that does not exist yet. Pair with a [SoonBadge].
class Unavailable extends StatelessWidget {
  const Unavailable({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: IgnorePointer(child: Opacity(opacity: 0.45, child: child)),
  );
}

/// Icon in a small bordered square, as used at the start of cards and rows.
class SlIconBox extends StatelessWidget {
  const SlIconBox(this.icon, {super.key, this.color = SlColors.primary, this.size = 40, this.filled = false});

  final IconData icon;
  final Color color;
  final double size;
  final bool filled;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: filled ? color : SlColors.high,
      borderRadius: SlRadius.control,
      border: Border.all(color: filled ? color : SlColors.outlineVariant),
    ),
    child: Icon(icon, size: size * 0.55, color: filled ? SlColors.onPrimary : color),
  );
}

/// Section title with a leading icon and optional trailing widget.
class SlSectionHeader extends StatelessWidget {
  const SlSectionHeader({super.key, required this.title, this.icon, this.trailing, this.style = SlText.headlineMd});

  final String title;
  final IconData? icon;
  final Widget? trailing;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      if (icon != null) ...[
        Icon(icon, size: 20, color: SlColors.primary),
        const SizedBox(width: SlSpace.sm),
      ],
      Expanded(child: Text(title, style: style)),
      if (trailing != null) ...[const SizedBox(width: SlSpace.sm), trailing!],
    ],
  );
}

/// Small label-over-value cell on the darkest surface (telemetry tiles).
class SlStatTile extends StatelessWidget {
  const SlStatTile({super.key, required this.label, required this.value, this.valueColor = SlColors.onSurface});

  final String label;
  final String value;
  final Color valueColor;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: SlSpace.md, vertical: SlSpace.sm),
    decoration: BoxDecoration(
      color: SlColors.lowest,
      borderRadius: SlRadius.control,
      border: Border.all(color: SlColors.outlineVariant),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(), style: SlText.labelSm.copyWith(color: SlColors.outline)),
        const SizedBox(height: 4),
        Text(value, style: SlText.mono(13, color: valueColor)),
      ],
    ),
  );
}

/// A settings-style row: title, description, trailing control.
class SlSettingRow extends StatelessWidget {
  const SlSettingRow({super.key, required this.title, this.description, this.trailing, this.icon});

  final String title;
  final String? description;
  final Widget? trailing;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: SlSpace.md),
    child: Row(
      children: [
        if (icon != null) ...[
          Icon(icon, size: 20, color: SlColors.onSurfaceVariant),
          const SizedBox(width: SlSpace.md),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: SlText.bodyLg),
              if (description != null) ...[
                const SizedBox(height: 2),
                Text(description!, style: SlText.bodySm.copyWith(color: SlColors.onSurfaceVariant)),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: SlSpace.md), trailing!],
      ],
    ),
  );
}

/// The SpaceLink mark.
class SlLogo extends StatelessWidget {
  const SlLogo({super.key, this.size = 40});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: EdgeInsets.all(size * 0.08),
    decoration: BoxDecoration(
      color: SlColors.high,
      borderRadius: SlRadius.control,
      border: Border.all(color: SlColors.outlineVariant),
    ),
    child: Image.asset('assets/images/logo.png', fit: BoxFit.contain),
  );
}

String formatLatency(Duration latency) => '${(latency.inMicroseconds / 1000).toStringAsFixed(1)} ms';
