import 'dart:async';

import 'package:arshia_vpn/engine/core_controller.dart';
import 'package:arshia_vpn/engine/models.dart';
import 'package:arshia_vpn/servers/outcome_tracker.dart';
import 'package:arshia_vpn/servers/quality.dart';
import 'package:arshia_vpn/servers/server_catalog.dart';
import 'package:arshia_vpn/servers/smart_select.dart';
import 'package:arshia_vpn/storage/prefs.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_api.dart';

Location loc(String code, {int ping = 0, String error = ''}) =>
    Location.fromJson({
      'code': code,
      'name': code,
      'ping_ms': ping,
      'ping_error': error,
    });

void main() {
  final t0 = DateTime(2026, 12, 4, 12);

  group('QualityBook', () {
    test('jitter and loss need three tests; fewer are shown as such', () {
      final b = QualityBook();
      b.add('DE', 80, t0);
      b.add('DE', 100, t0.add(const Duration(minutes: 1)));
      var q = b.quality('DE', t0.add(const Duration(minutes: 2)));
      expect(q.attempts, 2);
      expect(q.enough, isFalse);
      expect(q.jitterMs, isNull);
      expect(q.loss, isNull);
      b.add('DE', null, t0.add(const Duration(minutes: 2)));
      q = b.quality('DE', t0.add(const Duration(minutes: 3)));
      expect(q.enough, isTrue);
      expect(q.loss, closeTo(1 / 3, 1e-9));
      // Two answers only: still not enough for jitter.
      expect(q.jitterMs, isNull);
      b.add('DE', 120, t0.add(const Duration(minutes: 3)));
      q = b.quality('DE', t0.add(const Duration(minutes: 4)));
      // 80, 100, 120: population standard deviation 16.33.
      expect(q.jitterMs, closeTo(16.33, 0.01));
      expect(q.medianMs, 100);
      expect(q.latestMs, 120);
      expect(q.loss, 0.25);
    });

    test('a run where nothing answered is the network, not the places', () {
      final b = QualityBook();
      b.addRun({'DE': null, 'NL': null, 'FR': null}, t0);
      expect(b.quality('DE', t0).attempts, 0);
      b.addRun({'DE': null, 'NL': 40}, t0);
      expect(b.quality('DE', t0).attempts, 1);
      expect(b.quality('DE', t0).lastFailed, isTrue);
    });

    test('results are fresh for the TTL, then stale', () {
      final b = QualityBook(ttl: const Duration(minutes: 10));
      b.add('DE', 50, t0);
      expect(b.isFresh('de', t0.add(const Duration(minutes: 9))), isTrue);
      expect(b.stale(['DE', 'NL'], t0.add(const Duration(minutes: 9))), ['NL']);
      expect(b.isFresh('DE', t0.add(const Duration(minutes: 10))), isFalse);
    });

    test('old samples drop out and the count is capped', () {
      final b = QualityBook(maxSamples: 3, maxAge: const Duration(hours: 1));
      for (var i = 0; i < 5; i++) {
        b.add('DE', 50 + i, t0.add(Duration(minutes: i)));
      }
      expect(b.quality('DE', t0.add(const Duration(minutes: 5))).attempts, 3);
      expect(b.quality('DE', t0.add(const Duration(hours: 2))).attempts, 0);
    });
  });

  group('smartScore', () {
    test('jitter and loss add to the delay; unknown adds nothing', () {
      final base = smartScore(latencyMs: 100, successRate: 1);
      expect(base, 100);
      expect(
        smartScore(latencyMs: 100, jitterMs: 20, successRate: 1),
        100 + 20 * 1.5,
      );
      expect(smartScore(latencyMs: 100, loss: 0.5, successRate: 1), 600);
      expect(smartScore(latencyMs: 100, successRate: 0.5), 100 + 0.5 * 2 * 600);
      expect(
        smartScore(latencyMs: 100, successRate: 1, reachable: false),
        greaterThan(100000),
      );
    });

    test('a steady location beats a slightly faster jittery one', () {
      final b = QualityBook();
      for (final (i, ms) in [40, 140, 45, 150].indexed) {
        b.add('NL', ms, t0.add(Duration(minutes: i)));
      }
      for (final (i, ms) in [90, 92, 91, 90].indexed) {
        b.add('DE', ms, t0.add(Duration(minutes: i)));
      }
      final best = const SmartSelector().best(
        [loc('NL', ping: 45), loc('DE', ping: 90)],
        {},
        book: b,
        now: t0.add(const Duration(minutes: 5)),
      );
      expect(best?.code, 'DE');
      expect(best?.tests, 4);
      expect(best?.jitterMs, isNotNull);
    });

    test('a location that keeps failing tests ranks below a slower one', () {
      final b = QualityBook();
      for (var i = 0; i < 4; i++) {
        b.add('NL', i.isEven ? 40 : null, t0.add(Duration(minutes: i)));
        b.add('DE', 120, t0.add(Duration(minutes: i)));
      }
      final ranked = const SmartSelector().rank(
        [loc('NL', ping: 40), loc('DE', ping: 120)],
        {},
        book: b,
        now: t0.add(const Duration(minutes: 5)),
      );
      expect(ranked.first.code, 'DE');
      expect(ranked.last.loss, 0.5);
    });
  });

  group('ServerCatalog', () {
    test('cancelPing ends the waiting test and the Smart choice', () async {
      final api = FakeApi()
        ..locationsJson = [
          {'code': 'DE', 'name': 'Germany'},
          {'code': 'NL', 'name': 'Netherlands'},
        ];
      api.liveEvents = StreamController<PingEvent>();
      final core = CoreController(
        () async => api,
        pollInterval: const Duration(hours: 1),
      );
      await core.refresh();
      final catalog = ServerCatalog(core, UserPrefs());
      await catalog.load();
      final smart = catalog.chooseSmart();
      await Future<void>.delayed(Duration.zero);
      expect(catalog.pinging, isTrue);
      await catalog.cancelPing();
      final pick = await smart.timeout(const Duration(seconds: 2));
      expect(pick, isNull);
      expect(catalog.pinging, isFalse);
      expect(api.location, '');
      catalog.dispose();
      core.dispose();
    });

    test('Smart reuses results within the TTL unless forced', () async {
      var now = t0;
      final api = FakeApi()
        ..locationsJson = [
          {'code': 'DE', 'name': 'Germany', 'ping_ms': 60},
          {'code': 'NL', 'name': 'Netherlands', 'ping_ms': 40},
        ];
      final core = CoreController(
        () async => api,
        pollInterval: const Duration(hours: 1),
      );
      await core.refresh();
      final catalog = ServerCatalog(core, UserPrefs(), now: () => now);
      await catalog.load();
      expect((await catalog.chooseSmart())?.code, 'NL');
      expect(api.pings, 1);
      now = now.add(const Duration(minutes: 5));
      expect((await catalog.chooseSmart())?.code, 'NL');
      expect(api.pings, 1);
      expect((await catalog.chooseSmart(force: true))?.code, 'NL');
      expect(api.pings, 2);
      now = now.add(const Duration(minutes: 11));
      await catalog.chooseSmart();
      expect(api.pings, 3);
      catalog.dispose();
      core.dispose();
    });
  });

  group('OutcomeTracker', () {
    CoreStatus st({
      bool pending = false,
      String failure = '',
      String selection = 'DE',
      String started = '2026-12-04T12:00:00Z',
    }) => CoreStatus.fromJson({
      'state': {'phase': failure.isEmpty ? 'running' : 'off'},
      'proxy': {'country_code': 'DE', 'started_at': started},
      'selection': selection,
      'connect_pending': pending,
      'connect_failure': failure,
    });

    test('launch on a live connection and reconnects are not successes', () {
      final prefs = UserPrefs();
      final core = CoreController(() => throw StateError('no core'));
      final t = OutcomeTracker(core, prefs);
      t.observe(st(), connected: true);
      t.observe(st(), connected: false);
      t.observe(st(), connected: true);
      expect(prefs.outcomes, isEmpty);
      core.dispose();
    });

    test('one attempt counts once, when it is confirmed', () {
      final prefs = UserPrefs();
      final core = CoreController(() => throw StateError('no core'));
      final t = OutcomeTracker(core, prefs);
      t.observe(st(pending: true), connected: false);
      t.observe(st(), connected: true);
      t.observe(st(), connected: true);
      expect(prefs.outcomes['DE']?.ok, 1);
      expect(prefs.outcomes['DE']?.failed, 0);
      core.dispose();
    });

    test('failures that are not the location are not counted', () {
      final prefs = UserPrefs();
      final core = CoreController(() => throw StateError('no core'));
      final t = OutcomeTracker(core, prefs);
      for (final code in ['no_network', 'quota', 'sign_in', 'no_account']) {
        t.observe(st(pending: true), connected: false);
        t.observe(st(failure: code), connected: false);
        t.observe(st(), connected: false);
      }
      expect(prefs.outcomes, isEmpty);
      t.observe(st(pending: true), connected: false);
      t.observe(st(failure: 'server'), connected: false);
      expect(prefs.outcomes['DE']?.failed, 1);
      core.dispose();
    });
  });
}
