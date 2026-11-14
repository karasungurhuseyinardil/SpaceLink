import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'sl_theme.dart';

/// Line graph of the last samples, newest on the right. Null samples are
/// gaps. The scale starts at zero and grows to the largest sample.
class Sparkline extends StatelessWidget {
  const Sparkline({
    super.key,
    required this.samples,
    required this.capacity,
    this.color = SlColors.secondary,
    this.height = 72,
  });

  final List<double?> samples;

  /// Number of samples the full width stands for.
  final int capacity;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: CustomPaint(painter: _SparklinePainter(samples, capacity, color)),
  );
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter(this.samples, this.capacity, this.color);

  final List<double?> samples;
  final int capacity;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = SlColors.outlineVariant
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final y = size.height * i / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    final values = samples.whereType<double>();
    if (values.isEmpty) {
      return;
    }
    final top = math.max(values.reduce(math.max) * 1.15, 1e-6);
    final step = size.width / math.max(capacity - 1, 1);
    final start = size.width - (samples.length - 1) * step;

    final line = Path();
    final fill = Path();
    var drawing = false;
    double? lastX;
    for (var i = 0; i < samples.length; i++) {
      final value = samples[i];
      final x = start + i * step;
      if (value == null) {
        if (drawing) {
          fill
            ..lineTo(lastX!, size.height)
            ..close();
        }
        drawing = false;
        continue;
      }
      final y = size.height - value / top * size.height;
      if (!drawing) {
        line.moveTo(x, y);
        fill
          ..moveTo(x, size.height)
          ..lineTo(x, y);
        drawing = true;
      } else {
        line.lineTo(x, y);
        fill.lineTo(x, y);
      }
      lastX = x;
    }
    if (drawing) {
      fill
        ..lineTo(lastX!, size.height)
        ..close();
    }

    canvas.drawPath(fill, Paint()..color = color.withValues(alpha: 0.12));
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_SparklinePainter old) => true;
}
