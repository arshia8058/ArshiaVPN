import 'dart:async';

import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../engine/models.dart';
import '../l10n/app_localizations.dart';
import '../monitor/session_history.dart';
import '../monitor/usage_series.dart';
import 'app.dart';
import 'app_usage_page.dart';
import 'components.dart';
import 'format.dart' show jalaliMonths, toJalali;
import 'history_page.dart';
import 'home_page.dart' show VpnPhase, vpnPhase;
import 'strings.dart';
import 'theme.dart';
import 'visible_polling.dart';
import 'widgets.dart' show warpOrange;

/// Live speed, this session's totals, delay and stability, the data used
/// through Mozilla, and the latest connections.
class StatsPage extends StatefulWidget {
  const StatsPage({super.key});

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  DataUsage? _usage;
  DateTime? _usageAt;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (TickerMode.valuesOf(context).enabled &&
        (_usageAt == null ||
            DateTime.now().difference(_usageAt!) >
                const Duration(minutes: 1))) {
      _usageAt = DateTime.now();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_loadUsage());
      });
    }
  }

  Future<void> _loadUsage() async {
    final app = ArshiaScope.of(context);
    try {
      final u = await app.core.call((api) => api.usage());
      if (mounted) setState(() => _usage = u);
    } catch (_) {
      // Shown as nothing; the core may still be starting.
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    return ShownListenableBuilder(
      listenable: Listenable.merge([app.stats, app.history, app.core]),
      builder: (context, _) {
        final stats = app.stats;
        final connected = vpnPhase(app.core) == VpnPhase.connected;
        final current = app.history.current;
        final rate = stats.successRate;
        final jitter = stats.jitterMs;
        final dur = current == null
            ? Duration.zero
            : DateTime.now().difference(current.start);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            TabTitle(s.statistics, inList: true),
            _LiveChart(),
            SectionLabel(s.thisSession),
            if (!connected && current == null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  s.noSession,
                  style: const TextStyle(
                    color: Palette.textMuted,
                    fontSize: 13,
                  ),
                ),
              ),
            _Grid(
              tiles: [
                (s.downloaded, bytesText(s, current?.bytesDown ?? 0), null),
                (s.uploaded, bytesText(s, current?.bytesUp ?? 0), null),
                (s.duration, clockText(s, dur), null),
                (
                  s.responseTime,
                  stats.delayMs > 0 ? '${s.n(stats.delayMs)} ${s.ms}' : '—',
                  stats.delayMs > 0
                      ? pingColor(stats.delayMs, AccentScope.of(context).bright)
                      : null,
                ),
                (
                  s.stability,
                  rate == null ? '—' : '${s.n((rate * 100).round())}%',
                  null,
                ),
                (
                  s.jitter,
                  jitter == null ? '—' : '${s.n(jitter.round())} ${s.ms}',
                  null,
                ),
                (
                  s.engine,
                  current == null
                      ? '—'
                      : current.viaWarp
                      ? 'Mozilla + WARP'
                      : 'Mozilla',
                  current?.viaWarp ?? false ? warpOrange : null,
                ),
                (
                  s.warpSessions,
                  s.n(
                    '${app.history.entries.where((e) => e.viaWarp).length}'
                    ' / ${app.history.entries.length}',
                  ),
                  null,
                ),
              ],
              footnote: rate == null
                  ? null
                  : s.estimatedFrom(stats.probes.length),
            ),
            if (_usage != null || AppUsagePage.available)
              SectionLabel(s.dataUsage),
            if (_usage != null) _UsageCard(usage: _usage!),
            // Each app's data, from Android's own count (Android only).
            if (AppUsagePage.available) ...[
              if (_usage != null) const SizedBox(height: 8),
              CardList(
                children: [
                  NavRow(
                    key: const ValueKey('per-app-usage'),
                    leading: Icon(
                      Icons.apps_rounded,
                      color: AccentScope.of(context).accent,
                    ),
                    title: s.appUsage,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ArshiaScope(
                          state: app,
                          child: const AppUsagePage(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            SectionLabel(
              s.history,
              trailing: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        ArshiaScope(state: app, child: const HistoryPage()),
                  ),
                ),
                child: Text(s.seeAll),
              ),
            ),
            if (app.history.entries.isEmpty)
              GlassCard(
                child: Text(
                  s.noHistory,
                  style: const TextStyle(color: Palette.textMuted),
                ),
              )
            else
              CardList(
                children: [
                  for (final e in app.history.entries.take(3))
                    SessionTile(entry: e),
                ],
              ),
          ],
        );
      },
    );
  }
}

class _LiveChart extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    final stats = app.stats;
    Widget legend(String label, int rate, Color c) {
      final p = rateParts(s, rate);
      return Expanded(
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: c, shape: BoxShape.circle),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: Palette.textMuted,
                      fontSize: 12.5,
                    ),
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: p.value,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        TextSpan(
                          text: ' ${p.unit}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Palette.textMuted,
                          ),
                        ),
                      ],
                    ),
                    textDirection: TextDirection.ltr,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.liveTraffic,
            style: const TextStyle(color: Palette.textSoft, fontSize: 14),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              legend(s.download, stats.downRate, Palette.download),
              legend(s.upload, stats.upRate, Palette.upload),
            ],
          ),
          const SizedBox(height: 14),
          RepaintBoundary(
            child: SizedBox(
              height: 130,
              child: CustomPaint(
                size: Size.infinite,
                painter: SparkPainter(
                  [
                    stats.series(down: true, last: 90),
                    stats.series(down: false, last: 90),
                  ],
                  [Palette.download, Palette.upload],
                  grid: true,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid({required this.tiles, this.footnote});
  final List<(String, String, Color?)> tiles;
  final String? footnote;

  Widget _tile((String, String, Color?) t) => GlassCard(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t.$1,
          style: const TextStyle(color: Palette.textMuted, fontSize: 12.5),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            t.$2,
            textDirection: TextDirection.ltr,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w500,
              color: t.$3,
            ),
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (var i = 0; i < tiles.length; i += 2)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Expanded(child: _tile(tiles[i])),
              const SizedBox(width: 8),
              Expanded(
                child: i + 1 < tiles.length
                    ? _tile(tiles[i + 1])
                    : const SizedBox(),
              ),
            ],
          ),
        ),
      if (footnote != null)
        Text(
          footnote!,
          style: const TextStyle(color: Palette.textMuted, fontSize: 12),
        ),
    ],
  );
}

class _UsageCard extends StatelessWidget {
  const _UsageCard({required this.usage});
  final DataUsage usage;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final now = DateTime.now();
    // Every one of the 30 days, with 0 for a day with no record.
    final series = dailyVpn(usage.days, now);
    final todayBytes = series.last;
    var monthBytes = const UsageBytes(0, 0);
    for (final b in series) {
      monthBytes += b;
    }
    final months = monthlyTotals(
      usage.days,
      monthOf: s.fa
          ? (d) {
              final j = toJalali(d);
              return (j.year, j.month);
            }
          : null,
    ).take(6).toList();
    String monthName(MonthUsage m) => s.fa
        ? s.n('${jalaliMonths[m.month - 1]} ${m.year}')
        : DateFormat.yMMM('en').format(DateTime(m.year, m.month));
    Widget figure(String label, UsageBytes b) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(color: Palette.textMuted, fontSize: 12.5),
          ),
          const SizedBox(height: 2),
          Text(
            bytesText(s, b.total),
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w500),
          ),
          Text(
            '↓ ${bytesText(s, b.down)}   ↑ ${bytesText(s, b.up)}',
            textDirection: TextDirection.ltr,
            style: const TextStyle(color: Palette.textMuted, fontSize: 11.5),
          ),
        ],
      ),
    );
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              figure(s.today, todayBytes),
              figure(s.last30, monthBytes),
            ],
          ),
          if (monthBytes.total > 0) ...[
            const SizedBox(height: 10),
            Semantics(
              label: '${s.last30}: ${bytesText(s, monthBytes.total)}',
              child: Sparkline(
                values: [for (final b in series) b.total.toDouble()],
                color: AccentScope.of(context).accent,
                height: 34,
              ),
            ),
          ],
          if (months.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              s.monthly,
              style: const TextStyle(color: Palette.textMuted, fontSize: 12.5),
            ),
            for (final m in months)
              Padding(
                key: ValueKey('month-${m.year}-${m.month}'),
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        monthName(m),
                        style: const TextStyle(fontSize: 13.5),
                      ),
                    ),
                    Text(
                      s.recordedDays(m.days),
                      style: const TextStyle(
                        color: Palette.textMuted,
                        fontSize: 11.5,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      bytesText(s, m.counts.vpn.total),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 8),
          Text(
            s.vpnOnlyNote,
            style: const TextStyle(color: Palette.textMuted, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}

/// One connection in the history.
class SessionTile extends StatelessWidget {
  const SessionTile({super.key, required this.entry});
  final HistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final l = AppLocalizations.of(context);
    final e = entry;
    final reason = switch (e.reason) {
      EndReason.user => s.reasonUser,
      EndReason.network => s.reasonNetwork,
      EndReason.failed => s.reasonFailed,
      EndReason.lost => s.reasonLost,
      EndReason.switched => s.reasonSwitched,
      EndReason.unknown => s.reasonUnknown,
      _ => e.end == null ? s.ongoing : '',
    };
    final when = sessionWhen(l, s, e);
    return ListTile(
      leading: FlagDisk(code: e.country.isEmpty ? 'REC' : e.country, size: 34),
      title: Text(
        [
          if (e.city.isNotEmpty) e.city.split(',').first,
          if (e.city.isEmpty) e.countryName,
        ].join(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        [
          when,
          if (e.viaWarp) 'WARP',
          if (reason.isNotEmpty) reason,
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Palette.textMuted, fontSize: 12.5),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            clockText(s, e.duration),
            style: const TextStyle(fontSize: 13.5),
          ),
          Text(
            bytesText(s, e.bytesDown + e.bytesUp),
            style: const TextStyle(color: Palette.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
