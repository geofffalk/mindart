import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Meditation progress laid out by time, with a small waypoint tick where
/// each step begins. The fill moves smoothly through the current step, so
/// skipping forward or back visibly jumps to the next or previous tick.
class StepProgressBar extends StatelessWidget {
  /// Duration of each step in seconds (zero or missing counts as 1).
  final List<int> stepDurations;

  /// Index of the current step.
  final int currentStep;

  /// How far through the current step we are, 0..1.
  final double stepFraction;

  final Color color;
  final Color trackColor;

  const StepProgressBar({
    super.key,
    required this.stepDurations,
    required this.currentStep,
    required this.stepFraction,
    required this.color,
    required this.trackColor,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 14,
      width: double.infinity,
      child: CustomPaint(
        painter: _StepProgressPainter(
          durations: stepDurations.map((d) => math.max(1, d)).toList(),
          current: currentStep,
          fraction: stepFraction.clamp(0.0, 1.0),
          color: color,
          trackColor: trackColor,
        ),
      ),
    );
  }
}

class _StepProgressPainter extends CustomPainter {
  final List<int> durations;
  final int current;
  final double fraction;
  final Color color;
  final Color trackColor;

  _StepProgressPainter({
    required this.durations,
    required this.current,
    required this.fraction,
    required this.color,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (durations.isEmpty) return;
    final total = durations.fold<int>(0, (a, b) => a + b).toDouble();
    final y = size.height / 2;
    const thickness = 4.0;

    // step start positions along the bar
    final starts = <double>[];
    var acc = 0.0;
    for (final d in durations) {
      starts.add(acc / total * size.width);
      acc += d;
    }

    final idx = current.clamp(0, durations.length - 1);
    final progressX = starts[idx] + durations[idx] / total * size.width * fraction;

    final track = Paint()
      ..color = trackColor
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, y), Offset(size.width, y), track);
    if (progressX > 0) {
      canvas.drawLine(Offset(0, y), Offset(progressX, y), track..color = color);
    }

    // waypoint ticks where steps begin; very short steps that would crowd
    // the bar are merged (a tick needs some space from the previous one),
    // but the next step's tick always shows
    const minGap = 8.0;
    var lastX = -minGap;
    for (var i = 1; i < starts.length; i++) {
      final x = starts[i];
      final isNextStep = i == idx + 1;
      if (!isNextStep && x - lastX < minGap) continue;
      // the current step's tick gives way if the next step's tick is too close
      if (!isNextStep && i == idx && i + 1 < starts.length && starts[i + 1] - x < minGap) {
        continue;
      }
      lastX = x;
      final passed = x <= progressX;
      final isNext = i == idx + 1;
      final tick = Paint()
        ..color = passed ? color.withValues(alpha: 0.9) : color.withValues(alpha: isNext ? 0.6 : 0.3)
        ..strokeWidth = isNext ? 1.6 : 1.1
        ..strokeCap = StrokeCap.round;
      final h = isNext ? 6.0 : 4.5;
      canvas.drawLine(Offset(x, y - h), Offset(x, y + h), tick);
    }

    // marker at the current position
    canvas.drawCircle(Offset(progressX.clamp(0, size.width), y), 4.2, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _StepProgressPainter old) =>
      old.current != current || old.fraction != fraction || old.color != color ||
      old.durations.length != durations.length;
}
