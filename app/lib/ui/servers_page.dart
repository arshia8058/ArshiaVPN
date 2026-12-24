import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../engine/models.dart';
import '../l10n/app_localizations.dart';
import '../servers/smart_select.dart';
import 'app.dart';
import 'components.dart';
import 'format.dart' show foldForSearch, formatAgo;
import 'home_page.dart' show currentPlace;
import 'strings.dart';
import 'theme.dart';
import 'visible_polling.dart';
import 'widgets.dart' show countryName;
import 'world_map.dart';

/// Why no location answered, in words for what was tried: through WARP
/// too, WARP still looking, WARP off (turn it on), or no WARP in this
/// build at all.
String noLocationMessage(
  AppLocalizations l, {
  required bool pingedThroughWarp,
  required bool warpAvailable,
  required bool warpOn,
}) => pingedThroughWarp
    ? l.noLocationAnsweredWarp
    : !warpAvailable
    ? l.noLocationAnsweredPlain
    : warpOn
    ? l.noLocationAnsweredWarpLater
    : l.noLocationAnswered;

/// Mozilla's locations: a list with Smart selection, favorites and recents,
/// or an offline world map.
class ServersPage extends StatefulWidget {
  const ServersPage({super.key});

  @override
  State<ServersPage> createState() => _ServersPageState();
}

class _ServersPageState extends State<ServersPage> {
  bool _map = false;
  String _query = '';
  bool _loadedOnce = false;

  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    return ShownListenableBuilder(
      listenable: Listenable.merge([app.catalog, app.prefs, app.placeView]),
      builder: (context, _) {
        if (!_loadedOnce && app.core.connected) {
          _loadedOnce = true;
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => app.catalog.load(),
          );
        }
        final catalog = app.catalog;
        return Column(
          children: [
            TabTitle(
              s.servers,
              trailing: _Segmented(
                map: _map,
                onChanged: (v) {
                  tapFeedback(app.prefs.haptics);
                  setState(() => _map = v);
                },
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: catalog.load,
                child: _body(context, s),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _body(BuildContext context, S s) {
    final app = ArshiaScope.of(context);
    final catalog = app.catalog;
    final status = app.core.status;
    if (status != null && status.totalAccounts == 0) {
      return ListView(
        padding: const EdgeInsets.all(18),
        children: [
          GlassCard(
            highlight: true,
            onTap: () => app.openAccounts(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.needAccountServers),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => app.openAccounts(context),
                  child: Text(s.addAccount),
                ),
              ],
            ),
          ),
        ],
      );
    }
    if (catalog.locations.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(18),
        children: [
          if (catalog.loading || !app.core.connected)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            GlassCard(
              child: Row(
                children: [
                  Expanded(child: Text(s.loadFailed)),
                  TextButton(onPressed: catalog.load, child: Text(s.retry)),
                ],
              ),
            ),
        ],
      );
    }
    final selected = currentPlace(status).code.toUpperCase();
    final l = AppLocalizations.of(context);
    final ranking = {for (final r in catalog.ranking) r.code: r};
    if (_map) {
      final sorted = [...catalog.countries]..sort(_byPing);
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          WorldMap(
            locations: catalog.locations,
            selected: selected,
            onPin: (pin) => _showLocation(
              context,
              pin.location,
              ranking[pin.location.code.toUpperCase()],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    s.mapHint,
                    style: const TextStyle(
                      color: Palette.textMuted,
                      fontSize: 12.5,
                    ),
                  ),
                ),
                _PingButton(),
              ],
            ),
          ),
          const SizedBox(height: 6),
          for (final loc in sorted.take(40))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _LocationRow(
                location: loc,
                score: ranking[loc.code.toUpperCase()],
                selected: loc.code.toUpperCase() == selected,
                onTap: () => _showLocation(
                  context,
                  loc,
                  ranking[loc.code.toUpperCase()],
                ),
              ),
            ),
        ],
      );
    }
    final q = foldForSearch(_query);
    bool matches(Location loc) =>
        q.isEmpty ||
        foldForSearch(countryName(l, loc.code, loc.name)).contains(q) ||
        foldForSearch(loc.name).contains(q) ||
        loc.code.toLowerCase() == q ||
        [...loc.cities, loc.city].any((c) => foldForSearch(c).contains(q));
    final all = [...catalog.countries.where(matches)]..sort(_byPing);
    final favs = [
      for (final c in app.prefs.favorites)
        if (catalog.byCode(c) case final loc? when matches(loc)) loc,
    ];
    final recents = [
      for (final c in app.prefs.recents)
        if (catalog.byCode(c) case final loc?
            when matches(loc) && !app.prefs.isFavorite(c))
          loc,
    ];
    Widget row(Location loc) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: _LocationRow(
        location: loc,
        score: ranking[loc.code.toUpperCase()],
        selected: !app.prefs.smart && loc.code.toUpperCase() == selected,
        onTap: () => _use(context, loc.code),
        onLongPress: () =>
            _showLocation(context, loc, ranking[loc.code.toUpperCase()]),
      ),
    );
    // Measured, and not one location answered: say what was tried.
    final noneAnswered =
        catalog.pingedAt != null &&
        !catalog.pinging &&
        catalog.countries.isNotEmpty &&
        catalog.countries.every((c) => !c.answered);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        if (noneAnswered) ...[
          GlassCard(
            key: const ValueKey('no-location-answered'),
            child: Row(
              children: [
                const Icon(
                  Icons.cloud_off_outlined,
                  color: Palette.amber,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    noLocationMessage(
                      l,
                      pingedThroughWarp: catalog.pingedThroughWarp,
                      warpAvailable: status?.warpAvailable ?? false,
                      warpOn: status?.warpOn ?? false,
                    ),
                    style: const TextStyle(
                      color: Palette.textSoft,
                      fontSize: 13.5,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        _SmartCard(selected: app.prefs.smart),
        const SizedBox(height: 10),
        _MozillaRow(selected: !app.prefs.smart && status?.selection == ''),
        const SizedBox(height: 12),
        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: s.search,
            prefixIcon: const Icon(
              Icons.search_rounded,
              color: Palette.textMuted,
            ),
            isDense: true,
          ),
        ),
        if (favs.isNotEmpty) ...[SectionLabel(s.favorites), ...favs.map(row)],
        if (recents.isNotEmpty) ...[
          SectionLabel(s.recents),
          ...recents.map(row),
        ],
        SectionLabel(s.allLocations, trailing: _PingButton()),
        ...all.map(row),
      ],
    );
  }

  static int _byPing(Location a, Location b) {
    int key(Location l) =>
        l.answered && l.pingError.isEmpty ? l.pingMs : 1 << 30;
    final c = key(a).compareTo(key(b));
    return c != 0 ? c : a.name.compareTo(b.name);
  }

  Future<void> _use(BuildContext context, String code) async {
    final app = ArshiaScope.of(context);
    tapFeedback(app.prefs.haptics);
    try {
      await app.catalog.choose(code);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  void _showLocation(BuildContext context, Location loc, SmartScore? score) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheet) => ArshiaScope(
        state: ArshiaScope.of(context),
        child: _LocationSheet(
          code: loc.code,
          score: score,
          onUse: () async {
            Navigator.of(sheet).pop();
            await _use(context, loc.code);
          },
        ),
      ),
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({required this.map, required this.onChanged});
  final bool map;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final accent = AccentScope.of(context).accent;
    Widget item(bool value, Glyph g, String label) => Semantics(
      selected: map == value,
      button: true,
      label: label,
      child: GestureDetector(
        onTap: () => onChanged(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: map == value
                ? accent.withValues(alpha: 0.16)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GlyphIcon(
                g,
                size: 17,
                color: map == value ? accent : Palette.textMuted,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  color: map == value ? Palette.text : Palette.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Palette.graphite,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Palette.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          item(false, Glyph.list, s.list),
          item(true, Glyph.map, s.map),
        ],
      ),
    );
  }
}

class _PingButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    final busy = app.catalog.pinging;
    return TextButton.icon(
      onPressed: busy
          ? () => unawaited(app.catalog.cancelPing())
          : () {
              tapFeedback(app.prefs.haptics);
              unawaited(app.catalog.ping());
            },
      icon: busy
          ? const SizedBox.square(
              dimension: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const GlyphIcon(Glyph.bolt, size: 17),
      label: Text(busy ? s.testing : s.testPing),
    );
  }
}

class _SmartCard extends StatefulWidget {
  const _SmartCard({required this.selected});
  final bool selected;

  @override
  State<_SmartCard> createState() => _SmartCardState();
}

class _SmartCardState extends State<_SmartCard> {
  bool _busy = false;

  Future<void> _run({bool force = false}) async {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    final l = AppLocalizations.of(context);
    tapFeedback(app.prefs.haptics);
    setState(() => _busy = true);
    try {
      final pick = await app.catalog.chooseSmart(force: force);
      if (!mounted) return;
      final stopped = pick == null && !app.catalog.pinging && _stopped;
      _stopped = false;
      final text = stopped
          ? s.smartStopped
          : pick == null
          ? s.smartNone
          : s.smartPicked(
              countryName(l, pick.code),
              '${s.n(pick.latencyMs)} ${s.ms}',
            );
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _stopped = false;

  void _stop() {
    _stopped = true;
    unawaited(ArshiaScope.of(context).catalog.cancelPing());
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final l = AppLocalizations.of(context);
    final accent = AccentScope.of(context);
    final catalog = ArshiaScope.of(context).catalog;
    final at = catalog.pingedAt;
    final hint = _busy
        ? s.smartStop
        : at == null
        ? s.smartBody
        : s.smartMeasuredAgo(s.n(formatAgo(l, at)));
    return Semantics(
      button: true,
      label: '${s.smartTitle}. $hint',
      child: GestureDetector(
        onLongPress: _busy ? null : () => _run(force: true),
        child: GlassCard(
          highlight: widget.selected,
          onTap: _busy ? _stop : _run,
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: accent.accent.withValues(alpha: 0.12),
                  border: Border.all(
                    color: accent.accent.withValues(alpha: 0.4),
                  ),
                ),
                child: Center(
                  child: GlyphIcon(Glyph.bolt, size: 20, color: accent.bright),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.smartTitle,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hint,
                      style: const TextStyle(
                        color: Palette.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (_busy)
                const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (widget.selected)
                StatusPill(label: s.inUse, color: accent.bright)
              else
                Icon(Icons.chevron_right_rounded, color: accent.accent),
            ],
          ),
        ),
      ),
    );
  }
}

class _MozillaRow extends StatelessWidget {
  const _MozillaRow({required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    return GlassCard(
      highlight: selected,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      onTap: () async {
        tapFeedback(app.prefs.haptics);
        await app.catalog.choose('');
      },
      child: Row(
        children: [
          const FlagDisk(code: 'REC', size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Text(s.recommended, style: const TextStyle(fontSize: 15)),
          ),
          if (selected)
            StatusPill(label: s.inUse, color: AccentScope.of(context).bright),
        ],
      ),
    );
  }
}

class _LocationRow extends StatelessWidget {
  const _LocationRow({
    required this.location,
    required this.score,
    required this.selected,
    required this.onTap,
    this.onLongPress,
  });

  final Location location;
  final SmartScore? score;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    final l = AppLocalizations.of(context);
    final accent = AccentScope.of(context);
    final loc = location;
    final fav = app.prefs.isFavorite(loc.code);
    final pending = app.catalog.pending.contains(loc.code);
    final cities = loc.cities.isNotEmpty
        ? loc.cities
        : [if (loc.city.isNotEmpty) loc.city];
    final subtitle = cities.length > 1
        ? '${s.cities(cities.length)} · ${cities.take(3).map((c) => c.split(',').first).join(s.fa ? '، ' : ', ')}'
        : cities.isNotEmpty
        ? cities.first
        : '';
    final reachable = loc.answered && loc.pingError.isEmpty;
    final statusColor = pending
        ? Palette.amber
        : reachable
        ? accent.bright
        : loc.pingError.isNotEmpty
        ? Palette.danger
        : Palette.textMuted;
    return GestureDetector(
      onLongPress: onLongPress,
      child: GlassCard(
        highlight: selected,
        onTap: onTap,
        padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 4, 10),
        child: Row(
          children: [
            FlagDisk(code: loc.code, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    countryName(l, loc.code, loc.name),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Palette.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                ],
              ),
            ),
            Container(
              width: 7,
              height: 7,
              margin: const EdgeInsetsDirectional.only(end: 8),
              decoration: BoxDecoration(
                color: statusColor,
                shape: BoxShape.circle,
              ),
            ),
            SizedBox(
              width: 64,
              child: Text(
                pending
                    ? '…'
                    : reachable
                    ? '${s.n(loc.pingMs)} ${s.ms}'
                    : loc.pingError.isNotEmpty
                    ? s.unreachable
                    : '—',
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: reachable
                      ? pingColor(loc.pingMs, accent.bright)
                      : Palette.textMuted,
                  fontSize: 13.5,
                ),
              ),
            ),
            IconButton(
              tooltip: s.favorites,
              onPressed: () {
                tapFeedback(app.prefs.haptics);
                app.prefs.toggleFavorite(loc.code);
              },
              icon: GlyphIcon(
                fav ? Glyph.starFull : Glyph.star,
                size: 20,
                color: fav ? accent.bright : Palette.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A location's details: its cities, its delay, its Smart figures.
class _LocationSheet extends StatelessWidget {
  const _LocationSheet({
    required this.code,
    required this.score,
    required this.onUse,
  });

  final String code;
  final SmartScore? score;
  final VoidCallback onUse;

  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([app.catalog, app.prefs, app.placeView]),
      builder: (context, _) {
        final s = S.of(context);
        final l = AppLocalizations.of(context);
        final accent = AccentScope.of(context);
        final loc = app.catalog.byCode(code);
        if (loc == null) return const SizedBox(height: 120);
        final inUse =
            currentPlace(app.core.status).code.toUpperCase() ==
            code.toUpperCase();
        final cities = loc.cities.isNotEmpty
            ? loc.cities
            : [if (loc.city.isNotEmpty) loc.city];
        final reachable = loc.answered && loc.pingError.isEmpty;
        final pinging = app.catalog.pending.contains(loc.code);
        final o = app.prefs.outcomes[code.toUpperCase()];
        final q = app.catalog.quality(code);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    FlagDisk(code: loc.code, size: 46),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        countryName(l, loc.code, loc.name),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      pinging
                          ? '…'
                          : reachable
                          ? '${s.n(loc.pingMs)} ${s.ms}'
                          : loc.pingError.isNotEmpty
                          ? s.unreachable
                          : s.notMeasured,
                      style: TextStyle(
                        fontSize: 16,
                        color: reachable
                            ? pingColor(loc.pingMs, accent.bright)
                            : Palette.textMuted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    StatusPill(
                      label: reachable
                          ? s.reachable
                          : loc.pingError.isNotEmpty
                          ? s.unreachable
                          : s.notMeasured,
                      color: reachable
                          ? accent.bright
                          : loc.pingError.isNotEmpty
                          ? Palette.danger
                          : Palette.textMuted,
                    ),
                    if (loc.cached)
                      StatusPill(label: s.cachedPing, color: Palette.amber),
                    if (o != null && o.total > 0)
                      StatusPill(
                        label: s.successRate(
                          '${s.n((o.ok * 100 / o.total).round())}%',
                        ),
                        color: Palette.textSoft,
                        filled: false,
                      ),
                    if (q.jitterMs != null)
                      StatusPill(
                        label:
                            '${s.jitterShort} ±${s.n(q.jitterMs!.round())} ${s.ms}',
                        color: Palette.textSoft,
                        filled: false,
                      ),
                    if (q.loss != null)
                      StatusPill(
                        label:
                            '${s.lossShort} ${s.n((q.loss! * 100).round())}%',
                        color: q.loss! > 0 ? Palette.amber : Palette.textSoft,
                        filled: false,
                      ),
                  ],
                ),
                if (q.attempts > 0) ...[
                  const SizedBox(height: 6),
                  Text(
                    q.enough ? s.fromTests(q.attempts) : s.fewTests(q.attempts),
                    style: const TextStyle(
                      color: Palette.textMuted,
                      fontSize: 12,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Text(
                  s.cities(cities.length),
                  style: const TextStyle(
                    color: Palette.textMuted,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final c in cities)
                      Chip(
                        label: Text(c),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  s.citiesNote,
                  style: const TextStyle(
                    color: Palette.textMuted,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: pinging
                            ? null
                            : () => unawaited(app.catalog.ping([loc.code])),
                        child: Text(pinging ? s.testing : s.testPing),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: inUse && !app.prefs.smart ? null : onUse,
                        child: Text(
                          inUse && !app.prefs.smart ? s.inUse : s.useLocation,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
