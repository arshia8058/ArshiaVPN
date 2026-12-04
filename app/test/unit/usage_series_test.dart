import 'package:arshia_vpn/engine/models.dart';
import 'package:arshia_vpn/monitor/usage_series.dart';
import 'package:flutter_test/flutter_test.dart';

UsageDay day(String date, int vpnDown, {int direct = 0}) => UsageDay.fromJson({
  'date': date,
  'vpn': {'down': vpnDown, 'up': 0},
  'direct': {'down': direct, 'up': 0},
});

void main() {
  test('the 30 days are all there, idle days as zero', () {
    final s = dailyVpn([
      day('2026-12-04', 40),
      day('2026-11-20', 10),
      day('2026-10-01', 99),
    ], DateTime(2026, 12, 4, 15));
    expect(s.length, 30);
    expect(s.last.total, 40);
    expect(s[30 - 1 - 14].total, 10);
    expect(s.where((b) => b.total > 0).length, 2);
    // A day older than the window is left out.
    expect(s.fold<int>(0, (a, b) => a + b.total), 50);
  });

  test('monthly totals sum only recorded days, newest first', () {
    final m = monthlyTotals([
      day('2026-12-02', 5, direct: 1),
      day('2026-12-01', 7),
      day('2026-11-30', 3),
    ]);
    expect([for (final x in m) (x.year, x.month)], [(2026, 12), (2026, 11)]);
    expect(m.first.counts.vpn.total, 12);
    expect(m.first.counts.direct.total, 1);
    expect(m.first.days, 2);
  });

  test('another calendar groups by its own months', () {
    final m = monthlyTotals([
      day('2026-12-02', 5),
      day('2026-11-30', 3),
    ], monthOf: (d) => (1405, d.day <= 20 ? 9 : 8));
    expect(m.map((x) => x.month), [9, 8]);
  });
}
