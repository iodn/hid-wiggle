import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:hid_wiggle/core/models/jiggle_config.dart';
import 'package:hid_wiggle/core/models/schedule_settings.dart';
import 'package:hid_wiggle/core/models/time_window.dart';
import 'package:hid_wiggle/core/services/movement_patterns.dart';
import 'package:hid_wiggle/state/scheduler_enforcement_provider.dart';

void main() {
  test('Run now bypasses only the window, not safety pauses or auto-stop', () {
    final now = DateTime(2026, 11, 28, 12);
    final settings = ScheduleSettings.defaults().copyWith(
      windows: [
        const TimeWindow(
          id: 'weekday',
          days: [1],
          startMinutes: 540,
          endMinutes: 1020,
        ),
      ],
      pauseWhenCharging: true,
      autoStopMinutes: 10,
    );
    SchedulerEnforcement evaluate(
      SchedulerDeviceSignals signals, {
      bool manual = false,
    }) => SchedulerEnforcement.evaluate(
      now: now,
      settings: settings,
      activatedAt: now.subtract(const Duration(minutes: 1)),
      signals: signals,
      ignoreWindow: true,
      manualControl: manual,
    );
    const ready = SchedulerDeviceSignals(
      supported: true,
      screenOff: false,
      charging: false,
      batteryLow: false,
    );
    expect(evaluate(ready).shouldPause, isFalse);
    expect(evaluate(ready).isWithinWindowNow, isFalse);
    expect(evaluate(ready, manual: true).shouldPause, isTrue);
    expect(
      evaluate(
        const SchedulerDeviceSignals(
          supported: true,
          screenOff: true,
          charging: true,
          batteryLow: true,
        ),
      ).reasons,
      containsAll(['Screen off', 'Charging', 'Battery low']),
    );
    expect(
      evaluate(const SchedulerDeviceSignals.unsupported()).shouldPause,
      isTrue,
    );
    expect(
      SchedulerEnforcement.evaluate(
        now: now,
        settings: settings,
        activatedAt: now.subtract(const Duration(minutes: 11)),
        signals: ready,
        ignoreWindow: true,
      ).autoStopTriggered,
      isTrue,
    );
  });

  test(
    'direction is persisted and older settings keep the pattern direction',
    () {
      final cfg = JiggleConfig.defaults().copyWith(
        direction: MovementDirection.up,
      );
      expect(
        JiggleConfig.fromJson(cfg.toJson()).direction,
        MovementDirection.up,
      );
      final old = cfg.toJson()..remove('direction');
      expect(JiggleConfig.fromJson(old).direction, MovementDirection.pattern);
    },
  );

  for (final pattern in JiggleConfig.patternIds) {
    test('$pattern preserves its geometry for every saved direction', () {
      for (final direction in MovementDirection.values) {
        for (final amplitude in [1, 1920]) {
          final generator = MovementPatternFactory.create(pattern, Random(42));
          final reference = MovementPatternFactory.create(pattern, Random(42));
          final cfg = JiggleConfig.defaults().copyWith(
            patternId: pattern,
            amplitudePx: amplitude,
            direction: direction,
          );
          var moved = false;
          for (var i = 0; i < 100; i++) {
            final step = generator.next(cfg);
            final original = reference.next(
              cfg.copyWith(direction: MovementDirection.pattern),
            );
            moved = moved || step.dx != 0 || step.dy != 0;
            final vertical = const [
              MovementDirection.vertical,
              MovementDirection.up,
              MovementDirection.down,
            ].contains(direction);
            expect(step.dx, vertical ? -original.dy : original.dx);
            expect(step.dy, vertical ? original.dx : original.dy);
            expect(step.intervalMultiplier, original.intervalMultiplier);
            expect(step.continuous, original.continuous);
            final reports = mouseReportChunks(step).toList();
            expect(reports.fold<int>(0, (sum, s) => sum + s.dx), step.dx);
            expect(reports.fold<int>(0, (sum, s) => sum + s.dy), step.dy);
            expect(
              reports.every((s) => s.dx.abs() <= 127 && s.dy.abs() <= 127),
              isTrue,
            );
          }
          expect(moved, isTrue, reason: '$pattern must move in $direction');
        }
      }
    });
  }

  test(
    'stationary steps stay stationary and vertical micro-wiggle actually moves',
    () {
      expect(mouseReportChunks(const PatternStep(dx: 0, dy: 0)), isEmpty);
      final micro = MovementPatternFactory.create('micro', Random(1));
      final cfg = JiggleConfig.defaults().copyWith(
        direction: MovementDirection.vertical,
        randomness: 0,
        humanLike: 0,
      );
      final first = micro.next(cfg);
      final second = micro.next(cfg);
      expect(first.dx, 0);
      expect(first.dy, isNot(0));
      expect(first.dy, -second.dy);
    },
  );

  test('figure-8 stays bounded on both axes for every saved direction', () {
    for (final direction in MovementDirection.values) {
      final pattern = MovementPatternFactory.create('figure8', Random(1));
      final cfg = JiggleConfig.defaults().copyWith(
        direction: direction,
        amplitudePx: 50,
        randomness: 0,
        humanLike: 0,
      );
      int x = 0, y = 0;
      for (var i = 0; i < 2000; i++) {
        final step = pattern.next(cfg);
        x += step.dx;
        y += step.dy;
        expect(x.abs(), lessThanOrEqualTo(58));
        expect(y.abs(), lessThanOrEqualTo(58));
      }
    }
  });

  test(
    'timing uses interval, jitter, and pulse cadence within safe limits',
    () {
      final cfg = JiggleConfig.defaults().copyWith(intervalMs: 1000, jitter: 0);
      expect(movementDelayMs(cfg, Random(1)), 1000);
      expect(
        movementDelayMs(
          cfg,
          Random(1),
          step: const PatternStep(dx: 1, dy: 0, intervalMultiplier: 1.85),
        ),
        1850,
      );
      final times = List.generate(
        50,
        (i) => movementDelayMs(cfg.copyWith(jitter: .5), Random(i)),
      );
      expect(times.toSet().length, greaterThan(1));
      expect(times.every((t) => t >= 500 && t <= 1500), isTrue);
      expect(
        movementDelayMs(cfg.copyWith(jitter: 1), Random(3)),
        isNot(movementDelayMs(cfg.copyWith(jitter: .85), Random(3))),
      );
      expect(
        movementDelayMs(cfg.copyWith(intervalMs: 60000, jitter: 1), Random(2)),
        lessThanOrEqualTo(60000),
      );
    },
  );

  test('every movement tuning parameter affects generated output', () {
    List<(int, int)> trace(JiggleConfig cfg) {
      final p = MovementPatternFactory.create('random_drift', Random(16));
      return List.generate(100, (_) {
        final s = p.next(cfg);
        return (s.dx, s.dy);
      });
    }

    final cfg = JiggleConfig.defaults().copyWith(amplitudePx: 50);
    final reference = trace(cfg);
    expect(trace(cfg.copyWith(amplitudePx: 100)), isNot(reference));
    expect(trace(cfg.copyWith(randomness: 1)), isNot(reference));
    expect(trace(cfg.copyWith(humanLike: 0)), isNot(reference));
  });

  test(
    'empty schedules survive reload and initial setup has no hidden weekday rule',
    () {
      expect(ScheduleSettings.defaults().windows, isEmpty);
      expect(
        ScheduleSettings.fromJson(ScheduleSettings.defaults().toJson()).windows,
        isEmpty,
      );
    },
  );

  test(
    'overnight windows, pause signals, and auto-stop are actually enforced',
    () {
      final now = DateTime(
        2026,
        11,
        28,
        1,
      ); // Saturday, Friday's overnight window.
      final settings = ScheduleSettings.defaults().copyWith(
        windows: [
          const TimeWindow(
            id: 'overnight',
            days: [5],
            startMinutes: 22 * 60,
            endMinutes: 2 * 60,
          ),
        ],
        autoStopMinutes: 10,
        pauseWhenCharging: true,
      );
      SchedulerEnforcement evaluate(
        SchedulerDeviceSignals signals, {
        DateTime? activated,
      }) => SchedulerEnforcement.evaluate(
        now: now,
        settings: settings,
        activatedAt: activated,
        signals: signals,
      );
      expect(
        evaluate(
          const SchedulerDeviceSignals(
            supported: true,
            screenOff: false,
            charging: false,
            batteryLow: false,
          ),
        ).shouldPause,
        isFalse,
      );
      expect(
        evaluate(
          const SchedulerDeviceSignals(
            supported: true,
            screenOff: true,
            charging: true,
            batteryLow: true,
          ),
        ).reasons,
        containsAll(['Screen off', 'Charging', 'Battery low']),
      );
      expect(
        evaluate(const SchedulerDeviceSignals.unsupported()).shouldPause,
        isTrue,
      );
      expect(
        evaluate(
          const SchedulerDeviceSignals.unsupported(),
          activated: now.subtract(const Duration(minutes: 10)),
        ).autoStopTriggered,
        isTrue,
      );
    },
  );
}
