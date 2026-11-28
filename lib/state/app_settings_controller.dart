import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models/app_settings.dart';
import '../core/models/jiggle_config.dart';
import '../core/models/schedule_settings.dart';
import '../core/models/usb_identity_settings.dart';
import '../core/services/preferences_repository.dart';

final appSettingsControllerProvider =
    AsyncNotifierProvider<AppSettingsController, AppSettings>(
      AppSettingsController.new,
    );

class AppSettingsController extends AsyncNotifier<AppSettings> {
  late PreferencesRepository _repo;
  Future<void> _pending = Future<void>.value();

  static const int _minStableIntervalMs = 80;
  static const int _maxAmplitudePx = 1920;

  @override
  Future<AppSettings> build() async {
    _repo = await ref.read(preferencesRepositoryProvider.future);

    final loaded = await _repo.loadSettings();
    final initial = loaded ?? AppSettings.defaults();
    final normalized = _normalize(initial);

    // CRITICAL FIX:
    // On first install (loaded == null), persist defaults immediately so any
    // platform-side code relying on stored settings sees a valid config.
    final shouldPersist = loaded == null || _isDifferent(initial, normalized);
    if (shouldPersist) {
      await _repo.saveSettings(normalized);
    }

    return normalized;
  }

  static double _clamp01(double v) =>
      v.isFinite ? v.clamp(0.0, 1.0).toDouble() : 0;

  AppSettings _normalize(AppSettings s) {
    final j = s.jiggle;
    final nextJ = JiggleConfig(
      direction: j.direction,
      patternId: JiggleConfig.patternIds.contains(j.patternId)
          ? j.patternId
          : 'micro',
      intervalMs: j.intervalMs.clamp(_minStableIntervalMs, 60000),
      amplitudePx: j.amplitudePx.clamp(1, _maxAmplitudePx),
      jitter: _clamp01(j.jitter),
      randomness: _clamp01(j.randomness),
      humanLike: _clamp01(j.humanLike),
    );
    return s.copyWith(jiggle: nextJ);
  }

  bool _isDifferent(AppSettings a, AppSettings b) {
    final aj = a.jiggle;
    final bj = b.jiggle;

    return aj.patternId != bj.patternId ||
        aj.intervalMs != bj.intervalMs ||
        aj.amplitudePx != bj.amplitudePx ||
        aj.jitter != bj.jitter ||
        aj.randomness != bj.randomness ||
        aj.humanLike != bj.humanLike ||
        a.themeMode != b.themeMode ||
        a.scheduler.autoStopMinutes != b.scheduler.autoStopMinutes ||
        a.scheduler.pauseWhenBatteryLow != b.scheduler.pauseWhenBatteryLow ||
        a.scheduler.pauseWhenCharging != b.scheduler.pauseWhenCharging ||
        a.scheduler.pauseWhenScreenOff != b.scheduler.pauseWhenScreenOff ||
        a.scheduler.windows.length != b.scheduler.windows.length ||
        a.usbIdentity.vidPidLabel != b.usbIdentity.vidPidLabel;
  }

  Future<void> _update(AppSettings Function(AppSettings) transform) {
    final operation = _pending.then((_) async {
      final current = state.value ?? await future;
      final next = _normalize(transform(current));
      await _repo.saveSettings(next);
      if (ref.mounted) state = AsyncData(next);
    });
    _pending = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> updateThemeMode(ThemeMode mode) async {
    await _update((cur) => cur.copyWith(themeMode: mode));
  }

  Future<void> updateJiggle(JiggleConfig next) async {
    await _update((cur) => cur.copyWith(jiggle: next));
  }

  Future<void> updateScheduler(ScheduleSettings next) async {
    await _update((cur) => cur.copyWith(scheduler: next));
  }

  Future<void> updateUsbIdentity(UsbIdentitySettings next) async {
    await _update((cur) => cur.copyWith(usbIdentity: next));
  }

  Future<void> resetToDefaults() async {
    await _update((_) => AppSettings.defaults());
  }
}
