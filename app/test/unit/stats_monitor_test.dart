import 'package:arshia_vpn/engine/models.dart';
import 'package:arshia_vpn/monitor/stats_monitor.dart';
import 'package:flutter_test/flutter_test.dart';

CoreStatus running({int down = 0, int up = 0, bool on = true}) =>
    CoreStatus.fromJson({
      'state': {'phase': on ? 'running' : 'off'},
      'traffic': {'down': 10, 'up': 5, 'down_rate': down, 'up_rate': up},
    });

ConnectionTest probe(DateTime at, bool ok, int ms) => ConnectionTest.fromJson({
  'at': at.toUtc().toIso8601String(),
  'ok': ok,
  'response_ms': ms,
});

void main() {
  final t0 = DateTime(2026, 12, 1, 20);

  test('speeds come from the engine and are kept in a window', () {
    final m = StatsMonitor(capacity: 3);
    for (var i = 0; i < 5; i++) {
      m.observe(
        running(down: i * 100, up: i),
        null,
        connected: true,
        now: t0.add(Duration(seconds: 2 * i)),
      );
    }
    expect(m.speeds.length, 3);
    expect(m.downRate, 400);
    expect(m.series(down: true), [200, 300, 400]);
    expect(m.peak, 400);
  });

  test('a proxy that is off shows no speed', () {
    final m = StatsMonitor();
    m.observe(running(down: 999, on: false), null, connected: false, now: t0);
    expect(m.downRate, 0);
  });

  test('stability and jitter come from the connection tests only', () {
    final m = StatsMonitor();
    expect(m.successRate, isNull);
    expect(m.jitterMs, isNull);
    final tests = [(true, 50), (true, 70), (false, 0), (true, 60)];
    for (var i = 0; i < tests.length; i++) {
      final at = t0.add(Duration(seconds: 10 * i));
      m.observe(
        running(),
        probe(at, tests[i].$1, tests[i].$2),
        connected: true,
        now: at,
      );
      // The same test seen again is not counted twice.
      m.observe(
        running(),
        probe(at, tests[i].$1, tests[i].$2),
        connected: true,
        now: at,
      );
    }
    expect(m.probes.length, 4);
    expect(m.successRate, 0.75);
    expect(m.jitterMs, 15); // |70-50| and |60-70|
    expect(m.delayMs, 60);
  });

  test('no delay is shown unless connected', () {
    final m = StatsMonitor();
    m.observe(running(), probe(t0, true, 40), connected: false, now: t0);
    expect(m.delayMs, 0);
  });
}
