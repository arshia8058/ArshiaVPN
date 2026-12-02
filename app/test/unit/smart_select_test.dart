import 'package:arshia_vpn/engine/models.dart';
import 'package:arshia_vpn/servers/smart_select.dart';
import 'package:arshia_vpn/storage/prefs.dart';
import 'package:flutter_test/flutter_test.dart';

Location loc(
  String code, {
  int ping = 0,
  String error = '',
  bool cached = false,
  bool rec = false,
}) => Location.fromJson({
  'code': code,
  'name': code,
  'ping_ms': ping,
  'ping_error': error,
  'cached': cached,
  'recommended': rec,
});

void main() {
  const s = SmartSelector();

  test('the lowest measured delay wins when nothing else differs', () {
    final best = s.best([
      loc('DE', ping: 80),
      loc('NL', ping: 40),
      loc('FR', ping: 60),
    ], {});
    expect(best?.code, 'NL');
    expect(best?.latencyMs, 40);
  });

  test("Mozilla's recommended pseudo-location is never picked", () {
    final ranked = s.rank([
      loc('REC', ping: 5, rec: true),
      loc('DE', ping: 80),
    ], {});
    expect(ranked.map((r) => r.code), ['DE']);
  });

  test('an unreachable location ranks last and is never the best', () {
    final ranked = s.rank([
      loc('JP', error: 'timeout'),
      loc('US', ping: 300),
    ], {});
    expect(ranked.first.code, 'US');
    expect(ranked.last.reachable, isFalse);
    expect(s.best([loc('JP', error: 'timeout'), loc('AU')], {}), isNull);
  });

  test('a history of failures outweighs a slightly lower delay', () {
    final outcomes = {
      'NL': Outcome(ok: 0, failed: 6),
      'DE': Outcome(ok: 8, failed: 0),
    };
    expect(
      s.best([loc('NL', ping: 40), loc('DE', ping: 90)], outcomes)?.code,
      'DE',
    );
  });

  test('one failure does not rule a fast location out', () {
    final outcomes = {'NL': Outcome(ok: 0, failed: 1)};
    expect(
      s.best([loc('NL', ping: 40), loc('DE', ping: 400)], outcomes)?.code,
      'NL',
    );
  });

  test('a carried-over figure counts as slower than a fresh one', () {
    expect(
      s.best([
        loc('NL', ping: 50, cached: true),
        loc('DE', ping: 100),
      ], {})?.code,
      'DE',
    );
  });

  test('the success rate starts neutral', () {
    final r = s.rank([loc('DE', ping: 10)], {}).single;
    expect(r.successRate, 0.5);
    expect(r.attempts, 0);
  });
}
