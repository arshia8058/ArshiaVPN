import '../engine/models.dart';

/// The VPN bytes of each of the [count] days up to [today] (oldest first),
/// with 0 for a day the core has no record of: a gap shows as a gap, not as
/// two neighbouring points.
List<UsageBytes> dailyVpn(
  List<UsageDay> days,
  DateTime today, {
  int count = 30,
}) {
  final day0 = DateTime(today.year, today.month, today.day);
  final byDay = <DateTime, UsageBytes>{};
  for (final d in days) {
    final date = d.date;
    if (date == null) continue;
    final key = DateTime(date.year, date.month, date.day);
    byDay[key] = (byDay[key] ?? const UsageBytes(0, 0)) + d.counts.vpn;
  }
  return [
    for (var i = count - 1; i >= 0; i--)
      // Calendar days, not 24-hour steps: a clock change is no gap.
      byDay[DateTime(day0.year, day0.month, day0.day - i)] ??
          const UsageBytes(0, 0),
  ];
}

/// One calendar month's use.
class MonthUsage {
  const MonthUsage(this.year, this.month, this.counts, this.days);
  final int year, month;

  /// VPN and direct (routing rules), summed over the month's [days]
  /// recorded days.
  final UsageCounts counts;
  final int days;
}

/// The recorded days summed by calendar month, newest first. [monthOf]
/// gives a day's (year, month): the Gregorian one by default, the Jalali
/// one for Persian. Only months with records are listed: nothing is made
/// up for a month the core did not count.
List<MonthUsage> monthlyTotals(
  List<UsageDay> days, {
  (int, int) Function(DateTime day)? monthOf,
}) {
  final of = monthOf ?? (d) => (d.year, d.month);
  final sums = <(int, int), List<UsageCounts>>{};
  for (final d in days) {
    final date = d.date;
    if (date == null) continue;
    sums.putIfAbsent(of(date), () => []).add(d.counts);
  }
  final out = [
    for (final e in sums.entries)
      MonthUsage(e.key.$1, e.key.$2, UsageCounts.sum(e.value), e.value.length),
  ];
  out.sort((a, b) => a.year != b.year ? b.year - a.year : b.month - a.month);
  return out;
}
