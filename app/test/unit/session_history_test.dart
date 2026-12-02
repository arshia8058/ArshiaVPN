import 'package:flutter_test/flutter_test.dart';
import 'package:arshia_vpn/monitor/session_history.dart';
import 'package:arshia_vpn/engine/models.dart';

CoreStatus status({String phase = 'running', String country = 'de'}) =>
    CoreStatus.fromJson({
      'state': {'phase': phase},
      'proxy': {
        'country_code': country,
        'country_name': country.toUpperCase(),
        'transport': 'h3',
      },
    });

void main() {
  reasonsAndBytes();
  final t0 = DateTime(2026, 12, 1, 20);

  test(
    'a session starts when the core reports connected and ends when off',
    () {
      final h = ConnectionHistory.memory();
      h.observe(status(), connected: true, now: t0);
      expect(h.current, isNotNull);
      expect(h.entries.single.country, 'de');
      expect(h.entries.single.transport, 'h3');

      h.observe(
        status(phase: 'off'),
        connected: false,
        now: t0.add(const Duration(minutes: 5)),
      );
      expect(h.current, isNull);
      expect(h.entries.single.duration, const Duration(minutes: 5));
    },
  );

  test('nothing is recorded while the core never confirms the connection', () {
    final h = ConnectionHistory.memory();
    h.observe(status(phase: 'starting'), connected: false, now: t0);
    h.observe(
      status(),
      connected: false,
      now: t0.add(const Duration(seconds: 30)),
    );
    expect(h.entries, isEmpty);
  });

  test('a short unconfirmed spell (a network change) is the same session', () {
    final h = ConnectionHistory.memory();
    h.observe(status(), connected: true, now: t0);
    h.observe(
      status(),
      connected: false,
      now: t0.add(const Duration(seconds: 5)),
    );
    h.observe(
      status(),
      connected: true,
      now: t0.add(const Duration(seconds: 12)),
    );
    expect(h.entries, hasLength(1));
    expect(h.current, isNotNull);
  });

  test('a long unconfirmed spell ends the session when it began', () {
    final h = ConnectionHistory.memory();
    h.observe(status(), connected: true, now: t0);
    final lost = t0.add(const Duration(minutes: 1));
    h.observe(status(), connected: false, now: lost);
    h.observe(
      status(),
      connected: false,
      now: lost.add(const Duration(seconds: 25)),
    );
    expect(h.current, isNull);
    expect(h.entries.single.end, lost);
  });

  test('another location ends one session and starts the next', () {
    final h = ConnectionHistory.memory();
    h.observe(status(country: 'de'), connected: true, now: t0);
    h.observe(
      status(country: 'nl'),
      connected: true,
      now: t0.add(const Duration(minutes: 2)),
    );
    expect(h.entries.map((e) => e.country), ['nl', 'de']);
    expect(h.entries.last.end, isNotNull);
  });

  test('entries keep no address or account', () {
    final e = HistoryEntry(
      start: t0,
      end: t0,
      country: 'de',
      countryName: 'Germany',
    );
    expect(
      e.toJson().keys,
      everyElement(
        isIn(['start', 'end', 'country', 'country_name', 'city', 'transport']),
      ),
    );
  });
}

CoreStatus withTraffic(
  int down,
  int up, {
  bool noNetwork = false,
  bool off = false,
}) => CoreStatus.fromJson({
  'state': {'phase': off ? 'off' : 'running'},
  if (noNetwork) 'no_network': true,
  'proxy': {
    'country_code': 'nl',
    'country_name': 'NL',
    'city_name': 'Amsterdam',
  },
  'traffic': {'down': down, 'up': up},
});

void reasonsAndBytes() {
  final t0 = DateTime(2026, 12, 1, 20);

  test('a session counts the bytes the engine carried during it', () {
    final h = ConnectionHistory.memory();
    h.observe(withTraffic(1000, 100), connected: true, now: t0);
    h.observe(
      withTraffic(5000, 700),
      connected: true,
      now: t0.add(const Duration(seconds: 2)),
    );
    // The proxy restarted: its counters start from zero again.
    h.observe(
      withTraffic(300, 30),
      connected: true,
      now: t0.add(const Duration(seconds: 4)),
    );
    h.observe(
      withTraffic(800, 50),
      connected: true,
      now: t0.add(const Duration(seconds: 6)),
    );
    expect(h.current!.bytesDown, 4000 + 500);
    expect(h.current!.bytesUp, 600 + 20);
  });

  test('the user ending it is recorded as theirs', () {
    final h = ConnectionHistory.memory();
    h.observe(withTraffic(0, 0), connected: true, now: t0);
    h.markUserDisconnect(t0.add(const Duration(minutes: 1)));
    h.observe(
      withTraffic(0, 0, off: true),
      connected: false,
      now: t0.add(const Duration(minutes: 1)),
    );
    expect(h.entries.single.reason, EndReason.user);
  });

  test('a lost network that never came back is recorded as such', () {
    final h = ConnectionHistory.memory();
    h.observe(withTraffic(0, 0), connected: true, now: t0);
    h.observe(
      withTraffic(0, 0, noNetwork: true),
      connected: false,
      now: t0.add(const Duration(seconds: 1)),
    );
    h.observe(
      withTraffic(0, 0, noNetwork: true),
      connected: false,
      now: t0.add(const Duration(seconds: 40)),
    );
    expect(h.entries.single.reason, EndReason.network);
  });

  test('entries survive a round trip through JSON', () {
    final e = HistoryEntry(
      start: t0,
      end: t0.add(const Duration(minutes: 3)),
      country: 'de',
      countryName: 'Germany',
      city: 'Frankfurt',
      reason: EndReason.switched,
      bytesDown: 123,
      bytesUp: 45,
    );
    final back = HistoryEntry.fromJson(e.toJson());
    expect(back.reason, EndReason.switched);
    expect(back.bytesDown, 123);
    expect(back.bytesUp, 45);
    expect(back.duration, const Duration(minutes: 3));
  });
}
