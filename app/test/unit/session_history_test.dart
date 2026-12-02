import 'package:flutter_test/flutter_test.dart';
import 'package:arshia_vpn/core/connection_history.dart';
import 'package:arshia_vpn/core/models.dart';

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
