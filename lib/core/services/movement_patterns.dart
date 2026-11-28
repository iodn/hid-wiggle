import 'dart:math';
import '../models/jiggle_config.dart';

class PatternStep {
  final int dx;
  final int dy;
  final double intervalMultiplier;
  final bool continuous;
  const PatternStep({
    required this.dx,
    required this.dy,
    this.intervalMultiplier = 1,
    this.continuous = false,
  });
}

abstract class MovementPattern {
  PatternStep next(JiggleConfig cfg);
}

class MovementPatternFactory {
  static MovementPattern create(String patternId, Random rng) {
    final pattern = switch (patternId) {
      'random_drift' => _RandomDrift(rng),
      'square' => _Square(rng),
      'figure8' => _Figure8(rng),
      'pulse' => _Pulse(rng),
      _ => _MicroWiggle(rng),
    };
    return _DirectedPattern(pattern);
  }
}

class _DirectedPattern implements MovementPattern {
  final MovementPattern pattern;
  _DirectedPattern(this.pattern);

  @override
  PatternStep next(JiggleConfig cfg) {
    final step = pattern.next(cfg);
    final (dx, dy) = cfg.orientation == MovementDirection.vertical
        ? (-step.dy, step.dx)
        : (step.dx, step.dy);
    return PatternStep(
      dx: dx,
      dy: dy,
      intervalMultiplier: step.intervalMultiplier,
      continuous: step.continuous,
    );
  }
}

int movementDelayMs(JiggleConfig cfg, Random rng, {PatternStep? step}) {
  final multiplier = step?.intervalMultiplier ?? 1;
  final jitter = cfg.jitter.isFinite ? cfg.jitter.clamp(0.0, 1.0) : 0.0;
  final factor = 1 + (rng.nextDouble() * 2 - 1) * jitter;
  return (cfg.intervalMs.clamp(80, 60000) *
          (multiplier.isFinite && multiplier > 0 ? multiplier : 1) *
          factor)
      .round()
      .clamp(80, 60000);
}

Iterable<PatternStep> mouseReportChunks(PatternStep step) sync* {
  var dx = step.dx, dy = step.dy;
  while (dx != 0 || dy != 0) {
    final x = dx.clamp(-127, 127), y = dy.clamp(-127, 127);
    yield PatternStep(dx: x, dy: y);
    dx -= x;
    dy -= y;
  }
}

double _amplitude(Random rng, JiggleConfig cfg, {double scale = 1}) {
  final variation =
      cfg.randomness.clamp(0.0, 1.0) * .45 +
      cfg.humanLike.clamp(0.0, 1.0) * .08;
  return max(
    1,
    cfg.amplitudePx * scale * (1 + (rng.nextDouble() * 2 - 1) * variation),
  );
}

class _MicroWiggle implements MovementPattern {
  final Random _rng;
  PatternStep? _return;
  _MicroWiggle(this._rng);

  @override
  PatternStep next(JiggleConfig cfg) {
    final returning = _return;
    if (returning != null) {
      _return = null;
      return returning;
    }
    final dx = _amplitude(_rng, cfg, scale: .78).round();
    final dy =
        ((_rng.nextDouble() * 2 - 1) * dx * .2 * cfg.randomness * cfg.humanLike)
            .round();
    // Return to exactly the same anchor instead of accumulating random drift.
    _return = PatternStep(
      dx: -dx,
      dy: -dy,
      intervalMultiplier: 1 + cfg.humanLike.clamp(0.0, 1.0) * .5,
    );
    return PatternStep(dx: dx, dy: dy);
  }
}

class _RandomDrift implements MovementPattern {
  final Random _rng;
  late double _angle;
  double _vx = 0, _vy = 0, _rx = 0, _ry = 0, _speed = 0;
  int _remaining = 0;
  _RandomDrift(this._rng) {
    _angle = _rng.nextDouble() * 2 * pi;
  }

  @override
  PatternStep next(JiggleConfig cfg) {
    if (_remaining-- <= 0) {
      _angle += (_rng.nextDouble() * 2 - 1) * (.15 + .85 * cfg.randomness);
      _speed =
          _amplitude(_rng, cfg, scale: .65) * (.35 + .65 * _rng.nextDouble());
      _remaining = 4 + _rng.nextInt(7);
    }
    final blend = .5 - .35 * cfg.humanLike.clamp(0.0, 1.0);
    _vx += (cos(_angle) * _speed - _vx) * blend;
    _vy += (sin(_angle) * _speed - _vy) * blend;
    final x = _vx + _rx, y = _vy + _ry;
    final dx = x.round(), dy = y.round();
    // Keep fractional displacement; never bias stationary samples to the right.
    _rx = x - dx;
    _ry = y - dy;
    return PatternStep(dx: dx, dy: dy, continuous: true);
  }
}

class _Square implements MovementPattern {
  final Random _rng;
  int _index = 0, _x = 0, _y = 0;
  double _size = 0;
  double _targetSize = 0;
  int? _amplitudeSetting;
  _Square(this._rng);

  (double, double) _position(double t, double size, double human) {
    final radius = size * (.15 + .55 * human);
    final edge = size - radius;
    final straight = 2 * edge, arc = pi * radius / 2;
    var distance = t * 4 * (straight + arc);
    (double, double) rotate(double x, double y, int side) => switch (side) {
      0 => (x, y),
      1 => (-y, x),
      2 => (-x, -y),
      _ => (y, -x),
    };
    for (var side = 0; side < 4; side++) {
      if (distance <= straight) return rotate(-edge + distance, -size, side);
      distance -= straight;
      if (distance <= arc) {
        final angle = -pi / 2 + distance / radius;
        return rotate(
          edge + cos(angle) * radius,
          -edge + sin(angle) * radius,
          side,
        );
      }
      distance -= arc;
    }
    return (-edge, -size);
  }

  @override
  PatternStep next(JiggleConfig cfg) {
    if (_index % 64 == 0 || _amplitudeSetting != cfg.amplitudePx) {
      _targetSize = _amplitude(_rng, cfg, scale: 1.05);
      _amplitudeSetting = cfg.amplitudePx;
    }
    _size = _size == 0 ? _targetSize : _size + (_targetSize - _size) * .08;
    final (px, py) = _position(
      (_index++ % 64) / 64,
      _size,
      cfg.humanLike.clamp(0.0, 1.0),
    );
    final x = px.round(), y = py.round();
    final step = PatternStep(dx: x - _x, dy: y - _y, continuous: _index > 1);
    _x = x;
    _y = y;
    return step;
  }
}

class _Figure8 implements MovementPattern {
  final Random _rng;
  double _t = 0, _radius = 0;
  double _targetRadius = 0;
  int? _amplitudeSetting;
  int _x = 0, _y = 0;
  bool _started = false;
  _Figure8(this._rng);

  @override
  PatternStep next(JiggleConfig cfg) {
    if (_radius == 0 || _t >= 2 * pi || _amplitudeSetting != cfg.amplitudePx) {
      _t %= 2 * pi;
      _targetRadius = _amplitude(_rng, cfg, scale: 1.15);
      _amplitudeSetting = cfg.amplitudePx;
    }
    _radius = _radius == 0
        ? _targetRadius
        : _radius + (_targetRadius - _radius) * .08;
    _t +=
        (2 * pi / 64) *
        (1 + (_rng.nextDouble() * 2 - 1) * cfg.randomness * .06);
    final x = (sin(_t) * _radius).round();
    final y = (sin(2 * _t) * _radius * .78).round();
    final step = PatternStep(dx: x - _x, dy: y - _y, continuous: _started);
    _started = true;
    _x = x;
    _y = y;
    return step;
  }
}

class _Pulse implements MovementPattern {
  final Random _rng;
  bool _pause = false;
  late double _angle;
  _Pulse(this._rng) {
    _angle = _rng.nextDouble() * 2 * pi;
  }

  @override
  PatternStep next(JiggleConfig cfg) {
    _pause = !_pause;
    if (!_pause)
      return PatternStep(
        dx: 0,
        dy: 0,
        intervalMultiplier: 4 + 8 * cfg.humanLike.clamp(0.0, 1.0),
      );
    _angle += (_rng.nextDouble() * 2 - 1) * (.15 + .9 * cfg.randomness);
    final amplitude = _amplitude(_rng, cfg, scale: 1.35);
    final dx = (cos(_angle) * amplitude).round();
    final dy = (sin(_angle) * amplitude).round();
    return PatternStep(dx: dx, dy: dy);
  }
}
