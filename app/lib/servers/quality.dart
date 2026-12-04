import 'dart:math' as math;

/// One delay test of one location: the core's figure for it (the best of
/// its CONNECTs through a fresh session), or a failure ([ms] null).
class PingSample {
  const PingSample(this.at, this.ms);
  final DateTime at;
  final int? ms;
  bool get ok => ms != null;
}

/// What the recent tests of one location show. Figures that need several
/// tests ([jitterMs], [loss]) are null until there are [QualityBook.minSamples]
/// of them: too few tests are shown as such, never as a figure.
class LocationQuality {
  const LocationQuality({
    required this.code,
    required this.attempts,
    required this.answered,
    this.latestMs,
    this.medianMs,
    this.jitterMs,
    this.loss,
    this.lastAt,
    this.lastFailed = false,
  });

  final String code;

  /// Tests counted, and those that answered.
  final int attempts, answered;

  /// The newest answered figure, and the median of the answered ones.
  final int? latestMs, medianMs;

  /// The standard deviation of the answered figures (how much the delay
  /// varies from test to test), with at least the minimum of answers.
  final double? jitterMs;

  /// The share of tests that failed (0..1), with at least the minimum of
  /// tests.
  final double? loss;

  /// When the newest test was, and whether it failed.
  final DateTime? lastAt;
  final bool lastFailed;

  bool get enough => attempts >= QualityBook.minSamples;
}

/// The app's memory of recent delay tests, by location, kept for the
/// session (the core's own results are what is measured; this only adds
/// them up). Old tests drop out after [maxAge].
class QualityBook {
  QualityBook({
    this.maxSamples = 10,
    this.maxAge = const Duration(hours: 1),
    this.ttl = const Duration(minutes: 10),
  });

  /// Below this, jitter and loss are not given.
  static const minSamples = 3;

  final int maxSamples;
  final Duration maxAge;

  /// A location tested within this needs no new test unless the user
  /// forces one.
  final Duration ttl;

  final Map<String, List<PingSample>> _samples = {};

  /// Adds one run's results ([ms] by code; null or 0 for a failure). A run
  /// where every location failed says the network failed, not the
  /// locations: its failures are not counted against them.
  void addRun(Map<String, int?> results, DateTime at) {
    if (results.isEmpty) return;
    final anyOk = results.values.any((v) => v != null && v > 0);
    final whole = results.length > 1;
    for (final e in results.entries) {
      final ok = e.value != null && e.value! > 0;
      if (!ok && whole && !anyOk) continue;
      add(e.key, ok ? e.value : null, at);
    }
  }

  void add(String code, int? ms, DateTime at) {
    final c = code.toUpperCase();
    final list = _samples.putIfAbsent(c, () => []);
    list.add(PingSample(at, ms != null && ms > 0 ? ms : null));
    list.sort((a, b) => a.at.compareTo(b.at));
    if (list.length > maxSamples) list.removeRange(0, list.length - maxSamples);
  }

  List<PingSample> samples(String code, DateTime now) => [
    for (final s in _samples[code.toUpperCase()] ?? const <PingSample>[])
      if (now.difference(s.at) <= maxAge) s,
  ];

  LocationQuality quality(String code, DateTime now) {
    final all = samples(code, now);
    final ok = [
      for (final s in all)
        if (s.ok) s.ms!.toDouble(),
    ];
    final sorted = [...ok]..sort();
    int? median;
    if (sorted.isNotEmpty) {
      final mid = sorted.length ~/ 2;
      median =
          (sorted.length.isOdd
                  ? sorted[mid]
                  : (sorted[mid - 1] + sorted[mid]) / 2)
              .round();
    }
    double? jitter;
    if (ok.length >= minSamples) {
      final mean = ok.reduce((a, b) => a + b) / ok.length;
      final variance =
          ok.map((x) => (x - mean) * (x - mean)).reduce((a, b) => a + b) /
          ok.length;
      jitter = math.sqrt(variance);
    }
    final answered = all.where((s) => s.ok);
    final latestMs = answered.isEmpty ? null : answered.last.ms;
    return LocationQuality(
      code: code.toUpperCase(),
      attempts: all.length,
      answered: ok.length,
      latestMs: latestMs,
      medianMs: median,
      jitterMs: jitter,
      loss: all.length >= minSamples
          ? (all.length - ok.length) / all.length
          : null,
      lastAt: all.isEmpty ? null : all.last.at,
      lastFailed: all.isNotEmpty && !all.last.ok,
    );
  }

  /// Tested within [ttl].
  bool isFresh(String code, DateTime now) {
    final list = _samples[code.toUpperCase()];
    if (list == null || list.isEmpty) return false;
    return now.difference(list.last.at) < ttl;
  }

  /// Of [codes], those that need a new test.
  List<String> stale(Iterable<String> codes, DateTime now) => [
    for (final c in codes)
      if (!isFresh(c, now)) c,
  ];

  void clear() => _samples.clear();
}
