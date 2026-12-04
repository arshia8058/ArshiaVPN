import '../engine/models.dart';
import '../storage/prefs.dart';
import 'quality.dart';

/// One location's Smart score and what it is made of. Lower is better.
class SmartScore {
  const SmartScore({
    required this.code,
    required this.latencyMs,
    required this.successRate,
    required this.reachable,
    required this.score,
    required this.attempts,
    this.jitterMs,
    this.loss,
    this.tests = 0,
  });

  final String code;

  /// The delay through the location: the median of the recent tests when
  /// there are enough, else the last test; 0 when not measured.
  final int latencyMs;

  /// The share of this phone's connections there that worked, with a
  /// neutral prior (1 of 2) so one failure does not rule a place out.
  final double successRate;

  /// Connections counted for [successRate].
  final int attempts;

  /// How much the delay varied between the recent tests (standard
  /// deviation), and the share of them that failed; null with fewer than
  /// [QualityBook.minSamples] tests.
  final double? jitterMs;
  final double? loss;

  /// The delay tests counted for [jitterMs] and [loss].
  final int tests;

  /// The last delay test reached the location.
  final bool reachable;

  final double score;
}

/// The pieces of a Smart score, each in milliseconds of delay. Pure, so
/// the weights are tested on their own.
double smartScore({
  required double latencyMs,
  double? jitterMs,
  double? loss,
  required double successRate,
  bool cached = false,
  bool reachable = true,
  SmartWeights w = const SmartWeights(),
}) {
  var score = latencyMs;
  if (jitterMs != null) score += jitterMs * w.jitterWeight;
  if (loss != null) score += loss * w.lossPenaltyMs;
  score += (1 - successRate) * 2 * w.failurePenaltyMs;
  if (cached) score += w.cachedPenaltyMs;
  if (!reachable) score += w.unreachablePenaltyMs;
  return score;
}

class SmartWeights {
  const SmartWeights({
    this.failurePenaltyMs = 600,
    this.cachedPenaltyMs = 120,
    this.jitterWeight = 1.5,
    this.lossPenaltyMs = 1000,
    this.unreachablePenaltyMs = 100000,
  });

  /// What a location that always failed to connect costs on top of its
  /// delay; a share of it for a partly failing one.
  final double failurePenaltyMs;

  /// A figure carried over from an earlier test counts as this much slower.
  final double cachedPenaltyMs;

  /// Each millisecond of variation between tests counts this much.
  final double jitterWeight;

  /// A location whose every test failed costs this much; a share of it for
  /// some failed tests.
  final double lossPenaltyMs;
  final double unreachablePenaltyMs;
}

/// Picks the best location from what was really measured: the delay of
/// the tests, how much it varied and how often they failed (from the
/// session's tests, once there are enough), this phone's own connection
/// history there, and whether the last test reached it. No server load is
/// used: Mozilla does not publish one.
class SmartSelector {
  const SmartSelector({
    this.weights = const SmartWeights(),
    this.unmeasuredMs = 5000,
  });

  final SmartWeights weights;

  /// The delay assumed for a location with no figure at all.
  final double unmeasuredMs;

  /// Scores every country location (not Mozilla's "recommended" one, which
  /// is not a place), best first. Unreachable locations come last.
  List<SmartScore> rank(
    Iterable<Location> locations,
    Map<String, Outcome> outcomes, {
    QualityBook? book,
    DateTime? now,
  }) {
    final at = now ?? DateTime.now();
    final out = <SmartScore>[];
    for (final l in locations) {
      if (l.recommended || l.code.toUpperCase() == 'REC' || l.code.isEmpty) {
        continue;
      }
      final code = l.code.toUpperCase();
      final o = outcomes[code];
      final ok = o?.ok ?? 0;
      final total = o?.total ?? 0;
      final rate = (ok + 1) / (total + 2);
      final reachable = l.answered && l.pingError.isEmpty;
      final q = book?.quality(code, at);
      final useMedian = q != null && q.enough && q.medianMs != null;
      final latency = useMedian
          ? q.medianMs!.toDouble()
          : l.answered
          ? l.pingMs.toDouble()
          : unmeasuredMs;
      final score = smartScore(
        latencyMs: latency,
        jitterMs: q?.jitterMs,
        loss: q?.loss,
        successRate: rate,
        cached: l.cached,
        reachable: reachable,
        w: weights,
      );
      out.add(
        SmartScore(
          code: code,
          latencyMs: useMedian ? q.medianMs! : (l.answered ? l.pingMs : 0),
          successRate: rate,
          reachable: reachable,
          score: score,
          attempts: total,
          jitterMs: q?.jitterMs,
          loss: q?.loss,
          tests: q?.attempts ?? 0,
        ),
      );
    }
    out.sort((a, b) {
      final c = a.score.compareTo(b.score);
      return c != 0 ? c : a.code.compareTo(b.code);
    });
    return out;
  }

  /// The best reachable location, or null when none was reached.
  SmartScore? best(
    Iterable<Location> locations,
    Map<String, Outcome> outcomes, {
    QualityBook? book,
    DateTime? now,
  }) {
    final ranked = rank(locations, outcomes, book: book, now: now);
    return ranked.isNotEmpty && ranked.first.reachable ? ranked.first : null;
  }
}
