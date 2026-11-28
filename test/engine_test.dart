import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hid_wiggle/core/models/app_settings.dart';
import 'package:hid_wiggle/core/models/jiggle_config.dart';
import 'package:hid_wiggle/core/models/time_window.dart';
import 'package:hid_wiggle/core/platform/gadget_providers.dart';
import 'package:hid_wiggle/core/services/preferences_repository.dart';
import 'package:hid_wiggle/state/app_settings_controller.dart';
import 'package:hid_wiggle/state/jiggler_controller.dart';
import 'package:hid_wiggle/state/scheduler_enforcement_provider.dart';
import 'package:hid_wiggle/state/test_mode_controller.dart';
import 'support/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MemoryPreferences preferences;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = MemoryPreferences(
      await SharedPreferences.getInstance(),
      AppSettings.defaults(),
    );
  });

  ProviderContainer container(FakeChannel channel) => ProviderContainer(
    overrides: [
      preferencesRepositoryProvider.overrideWith((ref) async => preferences),
      gadgetChannelProvider.overrideWithValue(channel),
      schedulerDeviceSignalsProvider.overrideWithValue(
        const SchedulerDeviceSignals(
          supported: true,
          screenOff: false,
          charging: false,
          batteryLow: false,
        ),
      ),
    ],
  );

  test(
    'concurrent setting changes preserve other sections and failed saves are retryable',
    () async {
      final c = container(FakeChannel());
      addTearDown(c.dispose);
      await c.read(appSettingsControllerProvider.future);
      final controller = c.read(appSettingsControllerProvider.notifier);
      final gate = Completer<void>();
      preferences.saveGate = gate.future;
      final first = controller.updateThemeMode(ThemeMode.dark);
      final second = controller.updateJiggle(
        JiggleConfig.defaults().copyWith(direction: MovementDirection.left),
      );
      gate.complete();
      await Future.wait([first, second]);
      expect(preferences.settings.themeMode, ThemeMode.dark);
      expect(preferences.settings.jiggle.direction, MovementDirection.left);
      preferences.fail = true;
      await expectLater(
        controller.updateThemeMode(ThemeMode.light),
        throwsStateError,
      );
      expect(
        c.read(appSettingsControllerProvider).value!.themeMode,
        ThemeMode.dark,
      );
      preferences.fail = false;
      await controller.updateThemeMode(ThemeMode.light);
      expect(
        c.read(appSettingsControllerProvider).value!.themeMode,
        ThemeMode.light,
      );
    },
  );

  testWidgets(
    'Run now wakes a scheduled pause and resets at the next session',
    (tester) async {
      final channel = FakeChannel()..current = status('ACTIVE');
      preferences.settings = preferences.settings.copyWith(
        jiggle: JiggleConfig.defaults().copyWith(
          amplitudePx: 80,
          humanLike: 0,
          randomness: 0,
        ),
        scheduler: preferences.settings.scheduler.copyWith(
          windows: [
            TimeWindow(
              id: 'saved',
              days: [DateTime.now().weekday == 1 ? 2 : 1],
              startMinutes: 540,
              endMinutes: 1020,
            ),
          ],
        ),
      );
      final c = container(channel);
      await c.read(appSettingsControllerProvider.future);
      c.read(jigglerControllerProvider);
      await tester.pump(const Duration(milliseconds: 400));
      expect(channel.reports, isEmpty);
      c.read(scheduleWindowOverrideProvider.notifier).set(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(channel.reports, isNotEmpty);
      channel.emit(status('IDLE'));
      await tester.pump(const Duration(milliseconds: 50));
      expect(c.read(gadgetStatusProvider).value!.state, 'IDLE');
      expect(c.read(scheduleWindowOverrideProvider), isFalse);
      final count = channel.reports.length;
      channel.emit(status('ACTIVE'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(channel.reports.length, count);
      c.dispose();
    },
  );

  testWidgets(
    'settings changes cannot overlap slow writes or continue old chunks after stop',
    (tester) async {
      final gate = Completer<void>();
      final channel = FakeChannel()
        ..current = status('ACTIVE')
        ..mouseGate = gate.future;
      preferences.settings = preferences.settings.copyWith(
        jiggle: JiggleConfig.defaults().copyWith(
          amplitudePx: 1920,
          direction: MovementDirection.left,
        ),
      );
      final c = container(channel);
      await c.read(appSettingsControllerProvider.future);
      c.read(jigglerControllerProvider);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(channel.reports.length, 1);
      await c
          .read(appSettingsControllerProvider.notifier)
          .updateJiggle(
            preferences.settings.jiggle.copyWith(
              direction: MovementDirection.right,
            ),
          );
      await tester.pump(const Duration(seconds: 2));
      expect(channel.reports.length, 1);
      channel.emit(status('IDLE'));
      await tester.pump();
      gate.complete();
      await tester.pump(const Duration(seconds: 2));
      expect(channel.reports.length, 1);
      c.dispose();
    },
  );

  testWidgets('output failures are visible and recovery resumes one loop', (
    tester,
  ) async {
    final channel = FakeChannel()
      ..current = status('ACTIVE')
      ..failure = StateError('Host detached');
    final c = container(channel);
    await c.read(appSettingsControllerProvider.future);
    c.read(jigglerControllerProvider);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(c.read(jigglerErrorProvider), contains('Host detached'));
    final failedCount = channel.reports.length;
    channel.failure = null;
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(channel.reports.length, greaterThan(failedCount));
    expect(c.read(jigglerErrorProvider), isNull);
    c.dispose();
  });

  testWidgets('scheduler pauses output and failed auto-stop is retried', (
    tester,
  ) async {
    final channel = FakeChannel()
      ..current = status('ACTIVE')
      ..stopFailure = StateError('Retry stop');
    final now = DateTime.now();
    final c = ProviderContainer(
      overrides: [
        preferencesRepositoryProvider.overrideWith((ref) async => preferences),
        gadgetChannelProvider.overrideWithValue(channel),
        schedulerEnforcementProvider.overrideWithValue(
          SchedulerEnforcement(
            now: now,
            isWithinWindowNow: true,
            shouldPause: true,
            autoStopTriggered: true,
            autoStopRemaining: Duration.zero,
            nextWakeDelay: Duration.zero,
            reasons: const ['Auto-stop'],
            hasUnimplementedSignals: false,
          ),
        ),
      ],
    );
    await c.read(appSettingsControllerProvider.future);
    c.read(jigglerControllerProvider);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(channel.stops, 1);
    expect(channel.reports, isEmpty);
    expect(channel.awakeRequests, isNotEmpty);
    expect(channel.awakeRequests.every((awake) => !awake), isTrue);
    channel.stopFailure = null;
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(channel.stops, 2);
    expect(channel.reports, isEmpty);
    c.dispose();
  });

  testWidgets('large movements are paced and Stop cancels remaining frames', (
    tester,
  ) async {
    final channel = FakeChannel()..current = status('ACTIVE');
    preferences.settings = preferences.settings.copyWith(
      jiggle: JiggleConfig.defaults().copyWith(
        amplitudePx: 1920,
        humanLike: 0,
        randomness: 0,
        jitter: 0,
      ),
    );
    final c = container(channel);
    await c.read(appSettingsControllerProvider.future);
    c.read(jigglerControllerProvider);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
    expect(channel.reports, isEmpty);
    await tester.pump(const Duration(milliseconds: 19));
    expect(channel.reports, isEmpty);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(channel.reports.length, 1);
    await tester.pump(const Duration(milliseconds: 19));
    expect(channel.reports.length, 1);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(channel.reports.length, 2);
    channel.emit(status('IDLE'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 10));
    expect(channel.reports.length, 2);
    c.dispose();
  });

  testWidgets('manual pause interrupts a long inter-stroke hold immediately', (
    tester,
  ) async {
    final channel = FakeChannel()..current = status('ACTIVE');
    preferences.settings = preferences.settings.copyWith(
      jiggle: JiggleConfig.defaults().copyWith(
        intervalMs: 60000,
        humanLike: 0,
        jitter: 0,
      ),
    );
    final c = container(channel);
    await c.read(appSettingsControllerProvider.future);
    c.read(jigglerControllerProvider);
    await tester.pump();
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(channel.reports, isNotEmpty);
    final count = channel.reports.length;
    c.read(manualMouseControlProvider.notifier).set(true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(channel.awakeRequests.last, isFalse);
    await tester.pump(const Duration(seconds: 2));
    expect(channel.reports.length, count);
    c.dispose();
  });

  testWidgets('manual control suspends and then resumes the automatic engine', (
    tester,
  ) async {
    final channel = FakeChannel()..current = status('ACTIVE');
    final c = container(channel);
    await c.read(appSettingsControllerProvider.future);
    c.read(jigglerControllerProvider);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(channel.reports, isNotEmpty);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
    }
    expect(channel.awakeRequests, [true]);
    final count = channel.reports.length;
    c.read(manualMouseControlProvider.notifier).set(true);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(channel.reports.length, count);
    expect(channel.awakeRequests.last, isFalse);
    c.read(manualMouseControlProvider.notifier).set(false);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(channel.reports.length, greaterThan(count));
    c.dispose();
  });
}
