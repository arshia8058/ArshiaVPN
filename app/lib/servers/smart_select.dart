import '../engine/models.dart';
import '../storage/prefs.dart';

/// One location's Smart score and what it is made of. Lower is better.
class SmartScore {
  const SmartScore({
    required this.code,
    required this.latencyMs,
    required this.successRate,
    required this.reachable,
    required this.score,
    required this.attempts,
  });

  final String code;

  /// The measured delay through the location, 0 when not measured.
  final int latencyMs;

  /// The share of this phone's connections there that worked, with a
  /// neutral prior (1 of 2) so one failure does not rule a place out.
  final double successRate;

  /// Connections counted for [successRate].
  final int attempts;

  /// The last delay test reached the location.
  final bool reachable;

  final double score;
}

/// Picks the best location from what was really measured: the delay of
/// the last test, this phone's own success history there, and whether the
/// test reached it. No server load is used: Mozilla does not publish one.
class SmartSelector {
  const SmartSelector({
    this.failurePenaltyMs = 600,
    this.cachedPenaltyMs = 120,
    this.unmeasuredMs = 5000,
  });

  /// What a location that always failed costs on top of its delay, in
  /// milliseconds of delay; a share of it for a partly failing one.
  final double failurePenaltyMs;

  /// A figure carried over from an earlier test (the location was slow
  /// then and left out of this one) counts as this much slower.
  final double cachedPenaltyMs;

  /// The delay assumed for a location with no figure at all.
  final double unmeasuredMs;

  /// Scores every country location (not Mozilla's "recommended" one, which
  /// is not a place), best first. Unreachable locations come last.
  List<SmartScore> rank(
    Iterable<Location> locations,
    Map<String, Outcome> outcomes,
  ) {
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
      final measured = l.answered ? l.pingMs.toDouble() : unmeasuredMs;
      var score = measured + (1 - rate) * 2 * failurePenaltyMs;
      if (l.cached) score += cachedPenaltyMs;
      if (!reachable) score += 100000;
      out.add(
        SmartScore(
          code: code,
          latencyMs: l.answered ? l.pingMs : 0,
          successRate: rate,
          reachable: reachable,
          score: score,
          attempts: total,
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
    Map<String, Outcome> outcomes,
  ) {
    final ranked = rank(locations, outcomes);
    return ranked.isNotEmpty && ranked.first.reachable ? ranked.first : null;
  }
}
