import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:hid_wiggle/core/models/jiggle_config.dart';
import 'package:hid_wiggle/core/services/movement_patterns.dart';
import 'package:hid_wiggle/core/services/motion_frames.dart';

void main() {
  test(
    'paced frames conserve displacement, signs, duration, and HID limits',
    () {
      final random = Random(42);
      for (final human in [0.0, .5, 1.0]) {
        for (final continuous in [false, true]) {
          for (var i = 0; i < 100; i++) {
            final dx = random.nextInt(16001) - 8000;
            final dy = random.nextInt(16001) - 8000;
            final cfg = JiggleConfig.defaults().copyWith(
              humanLike: human,
              jitter: 0,
              intervalMs: i.isEven ? 80 : 60000,
            );
            final frames = movementFrames(
              PatternStep(dx: dx, dy: dy, continuous: continuous),
              cfg,
              Random(1),
            );
            expect(frames.fold<int>(0, (sum, f) => sum + f.dx), dx);
            expect(frames.fold<int>(0, (sum, f) => sum + f.dy), dy);
            expect(
              frames.fold<int>(0, (sum, f) => sum + f.delayMs),
              greaterThanOrEqualTo(cfg.intervalMs),
            );
            expect(
              frames.every(
                (f) => f.dx.abs() <= 64 && f.dy.abs() <= 64 && f.delayMs >= 20,
              ),
              isTrue,
            );
            expect(
              frames.every((f) => f.dx * dx >= 0 && f.dy * dy >= 0),
              isTrue,
            );
          }
        }
      }
    },
  );

  test('discrete strokes accelerate and decelerate instead of teleporting', () {
    final cfg = JiggleConfig.defaults().copyWith(
      intervalMs: 400,
      humanLike: 1,
      jitter: 0,
    );
    final frames = movementFrames(
      const PatternStep(dx: 100, dy: 0),
      cfg,
      Random(1),
    );
    final moving = frames.where((f) => f.dx != 0).toList();
    expect(moving.length, greaterThan(4));
    expect(moving[moving.length ~/ 2].dx, greaterThan(moving.first.dx));
    expect(moving[moving.length ~/ 2].dx, greaterThan(moving.last.dx));
    expect(frames.fold<int>(0, (sum, f) => sum + f.delayMs), 400);
  });

  test(
    'tiny and stationary movement never creates a forced rightward drift',
    () {
      final cfg = JiggleConfig.defaults().copyWith(
        intervalMs: 60000,
        jitter: 0,
      );
      final idle = movementFrames(
        const PatternStep(dx: 0, dy: 0),
        cfg,
        Random(1),
      );
      expect(idle.length, 1);
      expect(idle.single.delayMs, 60000);
      final tiny = movementFrames(
        const PatternStep(dx: -1, dy: 0, continuous: true),
        cfg,
        Random(1),
      );
      expect(tiny.where((f) => f.dx != 0).length, 1);
      expect(tiny.length, lessThanOrEqualTo(2));
      expect(tiny.fold<int>(0, (sum, f) => sum + f.dx), -1);
    },
  );

  test('micro-wiggle returns to its anchor after every randomized pair', () {
    final pattern = MovementPatternFactory.create('micro', Random(3));
    final cfg = JiggleConfig.defaults().copyWith(
      randomness: 1,
      humanLike: 1,
      amplitudePx: 600,
    );
    for (var i = 0; i < 1000; i++) {
      final outward = pattern.next(cfg), returning = pattern.next(cfg);
      expect(outward.dx + returning.dx, 0);
      expect(outward.dy + returning.dy, 0);
    }
  });

  test(
    'pulse pauses contain no mouse movement and last longer than strokes',
    () {
      final pattern = MovementPatternFactory.create('pulse', Random(1));
      final cfg = JiggleConfig.defaults().copyWith(humanLike: 1, jitter: 0);
      for (var i = 0; i < 50; i++) {
        final stroke = pattern.next(cfg), pause = pattern.next(cfg);
        expect(stroke.dx != 0 || stroke.dy != 0, isTrue);
        expect(pause.dx, 0);
        expect(pause.dy, 0);
        final frames = movementFrames(pause, cfg, Random(1));
        expect(frames.length, 1);
        expect(frames.single.delayMs, greaterThan(cfg.intervalMs * 4));
      }
    },
  );

  test('rounded square has gradual corner turns and stays bounded', () {
    final pattern = MovementPatternFactory.create('square', Random(1));
    final cfg = JiggleConfig.defaults().copyWith(
      amplitudePx: 300,
      randomness: 0,
      humanLike: 1,
    );
    PatternStep? previous;
    int x = 0, y = 0;
    for (var i = 0; i < 200; i++) {
      final step = pattern.next(cfg);
      x += step.dx;
      y += step.dy;
      expect(x.abs(), lessThanOrEqualTo(341));
      expect(y.abs(), lessThanOrEqualTo(341));
      if (i > 1 && previous != null) {
        final dot = previous.dx * step.dx + previous.dy * step.dy;
        final length = sqrt(
          (previous.dx * previous.dx + previous.dy * previous.dy) *
              (step.dx * step.dx + step.dy * step.dy),
        );
        if (length > 0)
          expect(acos((dot / length).clamp(-1, 1)), lessThan(pi / 4));
      }
      previous = step;
    }
  });

  test('vertical figure-8 rotates both axes without losing either lobe', () {
    final cfg = JiggleConfig.defaults().copyWith(
      amplitudePx: 100,
      randomness: 0,
      humanLike: 0,
    );
    final native = MovementPatternFactory.create('figure8', Random(5));
    final vertical = MovementPatternFactory.create('figure8', Random(5));
    for (var i = 0; i < 200; i++) {
      final original = native.next(cfg);
      final rotated = vertical.next(
        cfg.copyWith(direction: MovementDirection.vertical),
      );
      expect(rotated.dx, -original.dy);
      expect(rotated.dy, original.dx);
    }
  });
}
