enum MovementDirection { pattern, horizontal, vertical, left, right, up, down }

class JiggleConfig {
  static const patternIds = [
    'micro',
    'random_drift',
    'square',
    'figure8',
    'pulse',
  ];
  final MovementDirection direction;
  // Keep legacy saved directions readable, but never flatten a pattern into a line.
  MovementDirection get orientation => switch (direction) {
    MovementDirection.vertical ||
    MovementDirection.up ||
    MovementDirection.down => MovementDirection.vertical,
    _ => MovementDirection.horizontal,
  };
  final String patternId;
  final int intervalMs;
  final int amplitudePx;
  final double jitter;
  final double randomness;
  final double humanLike;

  @override
  bool operator ==(Object other) =>
      other is JiggleConfig &&
      patternId == other.patternId &&
      direction == other.direction &&
      intervalMs == other.intervalMs &&
      amplitudePx == other.amplitudePx &&
      jitter == other.jitter &&
      randomness == other.randomness &&
      humanLike == other.humanLike;

  @override
  int get hashCode => Object.hash(
    patternId,
    direction,
    intervalMs,
    amplitudePx,
    jitter,
    randomness,
    humanLike,
  );

  const JiggleConfig({
    this.direction = MovementDirection.pattern,
    required this.patternId,
    required this.intervalMs,
    required this.amplitudePx,
    required this.jitter,
    required this.randomness,
    required this.humanLike,
  });

  factory JiggleConfig.defaults() => const JiggleConfig(
    patternId: 'micro',
    intervalMs: 80,
    amplitudePx: 10,
    jitter: 0.08,
    randomness: 0.12,
    humanLike: 0.60,
  );

  JiggleConfig copyWith({
    MovementDirection? direction,
    String? patternId,
    int? intervalMs,
    int? amplitudePx,
    double? jitter,
    double? randomness,
    double? humanLike,
  }) {
    return JiggleConfig(
      direction: direction ?? this.direction,
      patternId: patternId ?? this.patternId,
      intervalMs: intervalMs ?? this.intervalMs,
      amplitudePx: amplitudePx ?? this.amplitudePx,
      jitter: jitter ?? this.jitter,
      randomness: randomness ?? this.randomness,
      humanLike: humanLike ?? this.humanLike,
    );
  }

  Map<String, dynamic> toJson() => {
    'direction': direction.name,
    'patternId': patternId,
    'intervalMs': intervalMs,
    'amplitudePx': amplitudePx,
    'jitter': jitter,
    'randomness': randomness,
    'humanLike': humanLike,
  };

  factory JiggleConfig.fromJson(Map<String, dynamic> json) {
    return JiggleConfig(
      direction:
          MovementDirection.values
              .where((d) => d.name == json['direction'])
              .firstOrNull ??
          MovementDirection.pattern,
      patternId: (json['patternId'] as String?) ?? 'micro',
      intervalMs: (json['intervalMs'] as num?)?.toInt() ?? 80,
      amplitudePx: (json['amplitudePx'] as num?)?.toInt() ?? 10,
      jitter: (json['jitter'] as num?)?.toDouble() ?? 0.08,
      randomness: (json['randomness'] as num?)?.toDouble() ?? 0.12,
      humanLike: (json['humanLike'] as num?)?.toDouble() ?? 0.60,
    );
  }
}
