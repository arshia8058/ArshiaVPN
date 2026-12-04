import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../engine/core_controller.dart';
import '../engine/models.dart';
import 'session_history.dart';

/// One reading of the engine's speed, in bytes per second.
class SpeedSample {
  const SpeedSample(this.at, this.down, this.up);
  final DateTime at;
  final int down;
  final int up;
}

/// One connection test the engine ran: whether it passed and its delay.
class ProbeSample {
  const ProbeSample(this.at, this.ok, this.delayMs);
  final DateTime at;
  final bool ok;
  final int delayMs;
}

/// Live figures for the Home and Statistics screens, all read from the
/// engine's status (polled every two seconds): its speed, its byte
/// counters, and the connection tests it ran. Nothing is estimated.
class StatsMonitor extends ChangeNotifier {
  StatsMonitor({this.capacity = 90, this.probeCapacity = 30});

  /// How many speed samples are kept (90 x 2 s = 3 minutes).
  final int capacity;
  final int probeCapacity;

  final List<SpeedSample> speeds = [];
  final List<ProbeSample> probes = [];
  CoreController? _core;
  DateTime? _lastTestAt;

  /// The latest status figures.
  int downRate = 0;
  int upRate = 0;
  int totalDown = 0;
  int totalUp = 0;

  /// The delay of the latest passed test, 0 when none.
  int delayMs = 0;

  void attach(CoreController core) {
    _core?.removeListener(_onCore);
    _core = core..addListener(_onCore);
    _onCore();
  }

  void _onCore() {
    final core = _core;
    if (core == null) return;
    observe(core.status, core.lastTest, connected: coreReportsConnected(core));
  }

  /// Takes one status in.
  @visibleForTesting
  void observe(
    CoreStatus? s,
    ConnectionTest? test, {
    required bool connected,
    DateTime? now,
  }) {
    final at = now ?? DateTime.now();
    final t = s?.traffic;
    final on = s?.proxyOn ?? false;
    downRate = on ? (t?.downRate ?? 0) : 0;
    upRate = on ? (t?.upRate ?? 0) : 0;
    totalDown = t?.down ?? 0;
    totalUp = t?.up ?? 0;
    if (speeds.isEmpty || at.difference(speeds.last.at).inMilliseconds >= 900) {
      speeds.add(SpeedSample(at, downRate, upRate));
      if (speeds.length > capacity) speeds.removeAt(0);
    }
    if (test?.at != null && test!.at != _lastTestAt) {
      _lastTestAt = test.at;
      probes.add(ProbeSample(test.at!, test.ok, test.ok ? test.responseMs : 0));
      if (probes.length > probeCapacity) probes.removeAt(0);
    }
    delayMs = connected && (test?.ok ?? false) ? test!.responseMs : 0;
    notifyListeners();
  }

  /// The share of recent connection tests that passed; null without
  /// tests. An estimate from the app's and the engine's connection tests,
  /// not a measured link quality: see [probes] for how many.
  double? get successRate {
    if (probes.isEmpty) return null;
    return probes.where((p) => p.ok).length / probes.length;
  }

  /// The passed tests [jitterMs] is made of.
  int get passedProbes => probes.where((p) => p.ok).length;

  /// The mean change between consecutive passed tests' response times, in
  /// ms; null with fewer than two. It is an estimate from the
  /// connection tests (seconds to minutes apart), not a measured jitter.
  double? get jitterMs {
    final ok = [
      for (final p in probes)
        if (p.ok) p.delayMs,
    ];
    if (ok.length < 2) return null;
    var sum = 0;
    for (var i = 1; i < ok.length; i++) {
      sum += (ok[i] - ok[i - 1]).abs();
    }
    return sum / (ok.length - 1);
  }

  /// The highest speed in the window, for the charts' scale.
  int get peak => speeds.fold(0, (m, s) => math.max(m, math.max(s.down, s.up)));

  List<double> series({required bool down, int last = 30}) {
    final from = math.max(0, speeds.length - last);
    return [
      for (final s in speeds.sublist(from)) (down ? s.down : s.up).toDouble(),
    ];
  }

  @override
  void dispose() {
    _core?.removeListener(_onCore);
    super.dispose();
  }
}
