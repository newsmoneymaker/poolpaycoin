import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Purely decorative analog-speedometer gauge for the mining screen -- user's own request
/// ("спидометр с аналоговой стрелкой", a fun/interactive touch, not a precision instrument).
/// Needle sweeps across a fixed 0..maxValue scale; values past maxValue just pin at the top end.
class SpeedometerGauge extends StatefulWidget {
  final double value; // current hash rate, H/s
  final double maxValue;
  final String label;

  const SpeedometerGauge({super.key, required this.value, this.maxValue = 300, required this.label});

  @override
  State<SpeedometerGauge> createState() => _SpeedometerGaugeState();
}

class _SpeedometerGaugeState extends State<SpeedometerGauge> {
  // Starts AT the incoming value instead of 0 -- mining itself never actually stopped just
  // because this screen was rebuilt (leaving the mining tab and coming back destroys and
  // recreates this whole widget), so sweeping the needle up from empty every single time looked
  // exactly like the miner had restarted, which it hadn't. Only animates real CHANGES from here
  // on (see didUpdateWidget).
  late double _displayed = widget.value.clamp(0, widget.maxValue).toDouble();

  @override
  void didUpdateWidget(covariant SpeedometerGauge oldWidget) {
    super.didUpdateWidget(oldWidget);
    _displayed = oldWidget.value.clamp(0, oldWidget.maxValue).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final clamped = widget.value.clamp(0, widget.maxValue).toDouble();
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: _displayed, end: clamped),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (context, animated, _) => SizedBox(
        width: 220,
        height: 220,
        child: CustomPaint(
          painter: _GaugePainter(value: animated, maxValue: widget.maxValue, scheme: Theme.of(context).colorScheme),
          child: Center(
            child: Padding(
              padding: const EdgeInsets.only(top: 70),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    animated.toStringAsFixed(1),
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
                  ),
                  Text(widget.label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  final double value;
  final double maxValue;
  final ColorScheme scheme;
  _GaugePainter({required this.value, required this.maxValue, required this.scheme});

  // Classic speedometer sweep: -120deg to +120deg from the vertical (240deg of arc total).
  static const _startAngle = 150 * math.pi / 180; // measured from positive x-axis
  static const _sweepAngle = 240 * math.pi / 180;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 12;

    // Colored zone bands (green -> amber -> red), same convention as a car's rev counter.
    final zones = [
      (0.0, 0.55, Colors.green),
      (0.55, 0.8, Colors.amber),
      (0.8, 1.0, Colors.redAccent),
    ];
    for (final (from, to, color) in zones) {
      final paint = Paint()
        ..color = color.withValues(alpha: 0.8)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        _startAngle + _sweepAngle * from,
        _sweepAngle * (to - from),
        false,
        paint,
      );
    }

    // Tick marks every 10% of the scale.
    final tickPaint = Paint()
      ..color = scheme.onSurface.withValues(alpha: 0.6)
      ..strokeWidth = 2;
    for (var i = 0; i <= 10; i++) {
      final a = _startAngle + _sweepAngle * (i / 10);
      final outer = center + Offset(math.cos(a), math.sin(a)) * radius;
      final inner = center + Offset(math.cos(a), math.sin(a)) * (radius - 10);
      canvas.drawLine(inner, outer, tickPaint);
    }

    // Needle.
    final frac = (maxValue <= 0) ? 0.0 : (value / maxValue).clamp(0.0, 1.0);
    final needleAngle = _startAngle + _sweepAngle * frac;
    final needlePaint = Paint()
      ..color = scheme.primary
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final needleTip = center + Offset(math.cos(needleAngle), math.sin(needleAngle)) * (radius - 16);
    canvas.drawLine(center, needleTip, needlePaint);
    canvas.drawCircle(center, 8, Paint()..color = scheme.primary);
  }

  @override
  bool shouldRepaint(covariant _GaugePainter oldDelegate) => oldDelegate.value != value;
}
