import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models/jiggle_config.dart';
import '../core/platform/gadget_channel.dart';
import '../core/platform/gadget_providers.dart';
import '../core/services/movement_patterns.dart';
import '../core/services/motion_frames.dart';
import 'app_settings_controller.dart';
import 'scheduler_enforcement_provider.dart';

class JigglerError extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? message) => state = message;
}

final jigglerErrorProvider = NotifierProvider<JigglerError, String?>(
  JigglerError.new,
);

final jigglerControllerProvider = Provider<JigglerController>((ref) {
  final controller = JigglerController._(ref);
  scheduleMicrotask(() {
    if (ref.mounted) controller._bind();
  });
  ref.onDispose(controller.dispose);
  return controller;
});

class JigglerController {
  final Ref _ref;
  final Random _rng = Random();
  final Stopwatch _clock = Stopwatch()..start();
  bool? _awake;
  int _heartbeatAt = 0;
  Timer? _timer;
  Timer? _frameTimer;
  Completer<void>? _frameWait;
  int? _pendingDelay;
  bool _disposed = false;
  bool _inFlight = false;
  bool _settingsReady = false;
  int _generation = 0;
  int _failures = 0;
  ProviderSubscription<SchedulerEnforcement>? _enforcementSub;
  GadgetStatus _status = GadgetStatus.defaults();
  JiggleConfig _cfg = JiggleConfig.defaults();
  late MovementPattern _pattern;

  JigglerController._(this._ref) {
    _pattern = MovementPatternFactory.create(_cfg.patternId, _rng);
  }

  void _bind() {
    _ref.listen(appSettingsControllerProvider, (previous, next) {
      final settings = next.asData?.value;
      final changed =
          _settingsReady != (settings != null) ||
          (settings != null && settings.jiggle != _cfg);
      _settingsReady = settings != null;
      if (settings != null) {
        _cfg = settings.jiggle;
      }
      if (changed) _reschedule();
    }, fireImmediately: true);

    _ref.listen<AsyncValue<GadgetStatus>>(gadgetStatusProvider, (
      previous,
      next,
    ) {
      final status = next.asData?.value;
      final wasActive = _status.state == 'ACTIVE';
      _status = status ?? GadgetStatus.defaults();
      if (_status.state == 'ACTIVE' && !wasActive) {
        _failures = 0;
        _ref.read(jigglerActivatedAtProvider.notifier).set(DateTime.now());
        _enforcementSub ??= _ref.listen<SchedulerEnforcement>(
          schedulerEnforcementProvider,
          (previous, next) {
            if (previous != null &&
                (previous.shouldPause != next.shouldPause ||
                    previous.autoStopTriggered != next.autoStopTriggered)) {
              _reschedule(delay: 0);
            }
          },
        );
        _reschedule(delay: 350);
      } else if (_status.state != 'ACTIVE') {
        _ref.read(scheduleWindowOverrideProvider.notifier).set(false);
        _awake = null;
        _enforcementSub?.close();
        _enforcementSub = null;
        _ref.read(jigglerActivatedAtProvider.notifier).clear();
        _ref.read(jigglerErrorProvider.notifier).set(null);
        _reschedule();
      }
    }, fireImmediately: true);
  }

  void _reschedule({int? delay}) {
    _generation++;
    _pendingDelay = delay;
    _cancelFrameWait();
    _pattern = MovementPatternFactory.create(_cfg.patternId, _rng);
    _timer?.cancel();
    _timer = null;
    if (!_inFlight) _schedule(delay);
  }

  void _cancelFrameWait() {
    _frameTimer?.cancel();
    final waiting = _frameWait;
    if (waiting != null && !waiting.isCompleted) waiting.complete();
  }

  Future<void> _waitForFrame(int milliseconds) async {
    final waiting = Completer<void>();
    _frameWait = waiting;
    _frameTimer = Timer(Duration(milliseconds: milliseconds), waiting.complete);
    await waiting.future;
    if (identical(_frameWait, waiting)) {
      _frameWait = null;
      _frameTimer = null;
    }
  }

  void _schedule([int? delay]) {
    if (_disposed || !_settingsReady || _status.state != 'ACTIVE') return;
    _timer?.cancel();
    _timer = Timer(
      Duration(milliseconds: delay ?? movementDelayMs(_cfg, _rng)),
      () {
        _timer = null;
        unawaited(_tick());
      },
    );
  }

  bool _current(int generation) =>
      !_disposed &&
      _settingsReady &&
      _status.state == 'ACTIVE' &&
      generation == _generation;

  Future<void> _movementAwake(bool active) async {
    final now = _clock.elapsedMilliseconds;
    if (_awake == active && (!active || now - _heartbeatAt < 30000)) return;
    final generation = _generation;
    await _ref.read(gadgetChannelProvider).setMovementAwake(active);
    if (generation == _generation) {
      _awake = active;
      _heartbeatAt = now;
    }
  }

  Future<void> _tick() async {
    if (_disposed || _inFlight || !_settingsReady || _status.state != 'ACTIVE')
      return;
    _inFlight = true;
    final generation = _generation;
    int? delay;
    try {
      final enforcement = _ref.read(schedulerEnforcementProvider);
      final channel = _ref.read(gadgetChannelProvider);
      await _movementAwake(
        !enforcement.shouldPause && !enforcement.autoStopTriggered,
      );
      if (!_current(generation)) return;
      if (enforcement.autoStopTriggered) {
        await channel.deactivate();
        // A successful disable must also be reflected in status. Do not emit input
        // while waiting for that event, or if a retry is needed.
        delay = 1000;
      } else if (enforcement.shouldPause) {
        delay = (enforcement.nextWakeDelay ?? const Duration(seconds: 2))
            .inMilliseconds
            .clamp(80, 60000);
      } else {
        final step = _pattern.next(_cfg);
        final frames = movementFrames(step, _cfg, _rng);
        for (final frame in frames) {
          if (!_current(generation)) break;
          await _waitForFrame(frame.delayMs);
          if (!_current(generation)) break;
          final latest = _ref.read(schedulerEnforcementProvider);
          if (latest.shouldPause || latest.autoStopTriggered) break;
          if (frame.dx == 0 && frame.dy == 0) continue;
          await _movementAwake(true);
          if (!_current(generation)) break;
          await channel.testMouseMove(dx: frame.dx, dy: frame.dy);
          if (_current(generation) && _failures > 0) {
            _failures = 0;
            _ref.read(jigglerErrorProvider.notifier).set(null);
          }
        }
        if (_current(generation)) {
          delay = 0;
        }
      }
    } catch (error) {
      if (_current(generation)) {
        try {
          await _movementAwake(false);
        } catch (_) {}
        if (!_current(generation)) return;
        _failures++;
        _pattern = MovementPatternFactory.create(_cfg.patternId, _rng);
        _ref
            .read(jigglerErrorProvider.notifier)
            .set(error is GadgetFailure ? error.message : error.toString());
        delay = (250 * pow(1.6, min(_failures - 1, 10))).round().clamp(
          250,
          5000,
        );
      }
    } finally {
      _inFlight = false;
      _schedule(generation == _generation ? delay : _pendingDelay);
    }
  }

  void dispose() {
    _disposed = true;
    _cancelFrameWait();
    _enforcementSub?.close();
    _generation++;
    _timer?.cancel();
    _timer = null;
  }
}
