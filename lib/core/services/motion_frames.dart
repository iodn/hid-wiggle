import 'dart:math';
import '../models/jiggle_config.dart';
import 'movement_patterns.dart';

class MotionFrame {
  final int dx, dy, delayMs;
  const MotionFrame(this.dx, this.dy, this.delayMs);
}

/// Paced relative reports. Rounded cumulative positions conserve every count.
List<MotionFrame> movementFrames(
  PatternStep step,
  JiggleConfig cfg,
  Random rng,
) {
  final period = movementDelayMs(cfg, rng, step: step);
  final distance = max(step.dx.abs(), step.dy.abs());
  if (distance == 0) return [MotionFrame(0, 0, period)];
  final human = cfg.humanLike.clamp(0.0, 1.0);
  final easing = step.continuous ? 0.0 : human;
  final desired = step.continuous
      ? period
      : min(period, (80 + sqrt(distance) * 12 * human).round());
  // The quintic profile peaks at 1.875 times average speed. Keep the
  // per-frame peak below 64 counts instead of bursting large HID chunks.
  final samples = max(
    (desired / 20).ceil(),
    (distance * (1 + .875 * easing) / 63).ceil(),
  );
  final duration = max(desired, samples * 20);
  final result = <MotionFrame>[];
  int x = 0, y = 0, elapsed = 0, waiting = 0;
  for (var i = 1; i <= samples; i++) {
    final t = i / samples;
    final smooth = t * t * t * (10 + t * (-15 + 6 * t));
    final progress = t + (smooth - t) * easing;
    final nextX = (step.dx * progress).round();
    final nextY = (step.dy * progress).round();
    final deadline = (duration * t).round();
    waiting += deadline - elapsed;
    if (nextX != x || nextY != y) {
      result.add(MotionFrame(nextX - x, nextY - y, waiting));
      waiting = 0;
    }
    x = nextX;
    y = nextY;
    elapsed = deadline;
  }
  waiting += max(0, period - duration);
  if (waiting > 0) result.add(MotionFrame(0, 0, waiting));
  return result;
}
