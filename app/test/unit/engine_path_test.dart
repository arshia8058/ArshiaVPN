import 'package:arshia_vpn/engine/engine_path.dart';
import 'package:arshia_vpn/engine/models.dart';
import 'package:arshia_vpn/monitor/session_history.dart';
import 'package:arshia_vpn/ui/settings_tab.dart' show setWarpBackup;
import 'package:flutter_test/flutter_test.dart';

CoreStatus status({
  String phase = 'running',
  bool active = false,
  bool ready = false,
  bool starting = false,
  String country = 'de',
}) => CoreStatus.fromJson({
  'state': {'phase': phase},
  'proxy': {'country_code': country, 'country_name': 'Germany'},
  'warp': {
    'available': true,
    'on': true,
    'active': active,
    'ready': ready,
    'starting': starting,
  },
});

void main() {
  test('the engine path follows the core, never a guess', () {
    expect(enginePath(null), EnginePath.none);
    expect(enginePath(status(phase: 'off')), EnginePath.none);
    expect(enginePath(status()), EnginePath.mozilla);
    expect(enginePath(status(starting: true)), EnginePath.warpStarting);
    expect(
      enginePath(status(active: true, ready: true)),
      EnginePath.mozillaViaWarp,
    );
  });

  test('a WARP backup that lost its tunnel is searching, not connected', () {
    expect(status(active: true, ready: true).warpSearching, isFalse);
    expect(status(active: true).warpSearching, isTrue);
    expect(status(starting: true).warpSearching, isTrue);
    expect(status().warpSearching, isFalse);
  });

  test('the history records which engine carried a connection', () {
    final t0 = DateTime(2026, 12, 2, 20);
    final h = ConnectionHistory.memory();
    h.observe(status(), connected: true, now: t0);
    expect(h.current!.engine, EngineUsed.mozilla);
    expect(h.current!.viaWarp, isFalse);
    // WARP takes over during the connection: the entry says so, and keeps
    // saying so after WARP is gone.
    h.observe(
      status(active: true, ready: true),
      connected: true,
      now: t0.add(const Duration(minutes: 1)),
    );
    expect(h.current!.viaWarp, isTrue);
    h.observe(
      status(),
      connected: true,
      now: t0.add(const Duration(minutes: 2)),
    );
    expect(h.current!.engine, EngineUsed.mozillaViaWarp);
    final saved = HistoryEntry.fromJson(h.current!.toJson());
    expect(saved.engine, EngineUsed.mozillaViaWarp);
    // Older entries have no engine.
    expect(
      HistoryEntry.fromJson({'start': 0, 'country': 'nl'}).engine,
      isEmpty,
    );
  });

  test('a connection that starts through WARP is recorded as such', () {
    final h = ConnectionHistory.memory();
    h.observe(status(active: true, ready: true), connected: true);
    expect(h.current!.engine, EngineUsed.mozillaViaWarp);
  });

  test('the WARP switch never turns on WARP alone or WARP always', () {
    final config = <String, Object?>{
      'network': <String, Object?>{
        'warp_enabled': false,
        'warp_only': true,
        'warp_always': true,
        'upstream_proxy': 'keep',
      },
    };
    setWarpBackup(config, true);
    final n = config['network']! as Map<String, Object?>;
    expect(n['warp_enabled'], isTrue);
    expect(n['warp_only'], isFalse);
    expect(n['warp_always'], isFalse);
    expect(n['upstream_proxy'], 'keep');
    final empty = <String, Object?>{};
    setWarpBackup(empty, false);
    expect((empty['network']! as Map)['warp_enabled'], isFalse);
  });
}
