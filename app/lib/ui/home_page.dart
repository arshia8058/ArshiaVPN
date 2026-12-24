import 'dart:math' as math;
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../engine/android_core.dart';
import '../engine/core_controller.dart';
import '../engine/engine_path.dart';
import '../engine/models.dart';
import '../l10n/app_localizations.dart';
import '../monitor/session_history.dart';
import 'announcement_panel.dart';
import 'app.dart';
import 'components.dart';
import 'home_mode_switch.dart';
import 'orbit.dart';
import 'strings.dart';
import 'theme.dart';
import 'visible_polling.dart';
import 'update_ui.dart';
import 'widgets.dart'
    show
        CloudflareLogo,
        countryName,
        failureCodeText,
        isRecommendedPlace,
        warpOrange;

/// What the engine reports, in the four states the screens show. Connected
/// needs the core running AND a connection test through it passing
/// (coreReportsConnected); nothing else counts.
enum VpnPhase { off, connecting, connected, noNetwork }

VpnPhase vpnPhase(CoreController core) {
  final s = core.status;
  if (s == null || !core.connected) return VpnPhase.off;
  if (coreReportsConnected(core)) return VpnPhase.connected;
  if (s.proxyOn || core.switchingProxy) {
    return s.noNetwork ? VpnPhase.noNetwork : VpnPhase.connecting;
  }
  return VpnPhase.off;
}

/// The place the traffic goes to, for the cards: the running proxy's
/// country and city, else the choice.
({String code, String name, String city}) currentPlace(CoreStatus? s) {
  final p = s?.proxy;
  if (p != null && p.countryCode.isNotEmpty) {
    return (code: p.countryCode, name: p.countryName, city: p.cityName);
  }
  final sel = s?.selection ?? '';
  if (sel.length == 2) {
    return (code: sel, name: s?.selectionName ?? '', city: '');
  }
  return (code: 'REC', name: '', city: '');
}

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.onOpenServers, this.onOpenUpdates});
  final VoidCallback onOpenServers;

  /// Opens Settings (where Updates is), for an announcement's action.
  final VoidCallback? onOpenUpdates;

  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    return ShownListenableBuilder(
      listenable: Listenable.merge([
        app.core,
        app.settings,
        app.stats,
        app.prefs,
        app.history,
      ]),
      builder: (context, _) => LayoutBuilder(
        builder: (context, box) {
          final orbit = (box.maxWidth - 40)
              .clamp(200.0, 340.0)
              .toDouble()
              .clamp(
                170.0,
                math.max(
                  170.0,
                  box.maxHeight * (box.maxHeight < 700 ? 0.36 : 0.42),
                ),
              )
              .toDouble();
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
            child: Column(
              children: [
                _Header(),
                SizedBox(height: box.maxHeight > 700 ? 18 : 6),
                _OrbitBlock(size: orbit),
                const SizedBox(height: 10),
                _StatusBlock(),
                if (app.settings.showAppModeSwitch) ...[
                  const SizedBox(height: 12),
                  const HomeModeSwitch(),
                ],
                // A new version: its notice, download and install.
                const UpdateCard(),
                // An announcement from the project's repository, when
                // there is one to show.
                AnnouncementCard(
                  settings: app.settings,
                  onOpenUpdates: onOpenUpdates ?? () {},
                ),
                // Why the VPN last went off, when it was not the user.
                StopNotice(onChangeServer: onOpenServers),
                const SizedBox(height: 18),
                _ServerCard(onTap: onOpenServers),
                const SizedBox(height: 10),
                _TrafficCard(),
                _AccountNotice(),
                const SizedBox(height: 16),
                _Favorites(onOpenServers: onOpenServers),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Why the VPN service last went off (AndroidCore.serviceState), while it is
/// off and the reason was not the user's. Gave-up and hung engines offer
/// another server. Read when Home opens and each time the VPN goes off.
class StopNotice extends StatefulWidget {
  const StopNotice({super.key, required this.onChangeServer});
  final VoidCallback onChangeServer;

  /// Reads the service's state; tests replace it.
  @visibleForTesting
  static Future<ServiceState?> Function() read = AndroidCore.serviceState;

  @override
  State<StopNotice> createState() => _StopNoticeState();
}

class _StopNoticeState extends State<StopNotice> {
  ServiceState? _state;
  VpnPhase? _phase;
  CoreController? _core;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final core = ArshiaScope.of(context).core;
    if (!identical(core, _core)) {
      _core?.removeListener(_changed);
      _core = core..addListener(_changed);
      _changed();
    }
  }

  @override
  void dispose() {
    _core?.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final phase = vpnPhase(_core!);
    if (phase == _phase) return;
    _phase = phase;
    if (phase != VpnPhase.off) {
      if (_state != null) setState(() => _state = null);
      return;
    }
    StopNotice.read().then((st) {
      if (mounted && _phase == VpnPhase.off) setState(() => _state = st);
    });
  }

  @override
  Widget build(BuildContext context) {
    final st = _state;
    final stop = st?.stop;
    if (st == null || stop == null || !st.stoppedUnexpectedly) {
      return const SizedBox.shrink();
    }
    final s = S.of(context);
    final other = stop == ServiceStop.gaveUp || stop == ServiceStop.coreHung;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: GlassCard(
        key: const ValueKey('stop-notice'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.stopTitle,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 2),
            Text(
              s.stopReason(stop),
              style: const TextStyle(color: Palette.textSoft, fontSize: 13),
            ),
            if (other)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: widget.onChangeServer,
                  child: Text(s.stopChangeServer),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final phase = vpnPhase(ArshiaScope.of(context).core);
    final accent = AccentScope.of(context);
    final protected = phase == VpnPhase.connected;
    return Row(
      children: [
        const ArshiaLogo(size: 34),
        const SizedBox(width: 10),
        const Expanded(
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: Wordmark(),
          ),
        ),
        StatusPill(
          label: protected ? s.protected : s.unprotected,
          color: protected
              ? accent.bright
              : Palette.danger.withValues(alpha: 0.9),
          icon: GlyphIcon(
            Glyph.shield,
            size: 17,
            color: protected
                ? accent.bright
                : Palette.danger.withValues(alpha: 0.9),
          ),
        ),
      ],
    );
  }
}

class _OrbitBlock extends StatelessWidget {
  const _OrbitBlock({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    final phase = vpnPhase(app.core);
    final mode = switch (phase) {
      VpnPhase.connected => OrbitMode.connected,
      VpnPhase.connecting || VpnPhase.noNetwork => OrbitMode.connecting,
      VpnPhase.off => OrbitMode.off,
    };
    final ready = app.core.connected && !app.core.switchingProxy;
    return OrbitConnect(
      size: size,
      mode: mode,
      label: switch (phase) {
        VpnPhase.off => s.connect,
        VpnPhase.connected => s.disconnect,
        _ => s.cancel,
      },
      onPressed: !ready
          ? null
          : phase == VpnPhase.off
          ? () => unawaited(app.connect(context))
          : () => unawaited(app.disconnect(context)),
    );
  }
}

class _StatusBlock extends StatelessWidget {
  const _StatusBlock();

  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    final l = AppLocalizations.of(context);
    final accent = AccentScope.of(context);
    final status = app.core.status;
    final phase = vpnPhase(app.core);
    final failure =
        status != null && !status.proxyOn && status.connectFailure.isNotEmpty
        ? failureCodeText(l, status.connectFailure)
        : null;
    final (text, color) = switch (phase) {
      VpnPhase.connected => (s.connected, accent.accent),
      VpnPhase.connecting => (
        status?.warpStarting == true
            ? s.engineWarpStarting
            : status != null && status.warpActive && !status.warpReady
            ? s.engineWarpSearching
            : status?.proxyOn == true &&
                  status?.state.phase == Phase.running &&
                  !status!.connectPending
            ? s.verifying
            : s.connecting,
        Palette.amber,
      ),
      VpnPhase.noNetwork => (s.noNetwork, Palette.amber),
      VpnPhase.off => (
        app.core.connected ? s.disconnected : s.startingEngine,
        Palette.textMuted,
      ),
    };
    final start = app.history.current?.start;
    final elapsed = phase == VpnPhase.connected && start != null
        ? DateTime.now().difference(start)
        : Duration.zero;
    return Column(
      children: [
        Text(
          text,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: color,
            fontSize: 18,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 2),
        _Clock(
          elapsed: elapsed,
          running: phase == VpnPhase.connected,
          start: start,
        ),
        if (enginePath(status) != EnginePath.none) ...[
          const SizedBox(height: 6),
          EngineChip(status: status),
        ],
        if (failure != null) ...[
          const SizedBox(height: 6),
          Text(
            failure,
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Palette.danger, fontSize: 13),
          ),
        ],
      ],
    );
  }
}

/// Which engine carries the traffic now, from the core's status: Mozilla
/// directly, or Mozilla through the WARP backup (orange, with Cloudflare's
/// cloud). Shown while the VPN is on; never a guess.
class EngineChip extends StatelessWidget {
  const EngineChip({super.key, required this.status});
  final CoreStatus? status;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final path = enginePath(status);
    final viaWarp =
        path == EnginePath.mozillaViaWarp || path == EnginePath.warpStarting;
    final label = switch (path) {
      EnginePath.mozillaViaWarp => s.engineViaWarp,
      EnginePath.warpStarting => s.engineWarpStarting,
      _ => s.engineMozillaDirect,
    };
    final color = viaWarp ? warpOrange : Palette.textSoft;
    return Semantics(
      label: '${s.engine}: $label',
      excludeSemantics: true,
      child: Container(
        key: const ValueKey('engine-chip'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(40),
          border: Border.all(color: color.withValues(alpha: 0.40)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (viaWarp)
              const CloudflareLogo(height: 12)
            else
              Icon(Icons.memory_rounded, size: 14, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                '${s.engine}: $label',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: color, fontSize: 12.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The session's time, ticking once a second only while connected.
class _Clock extends StatefulWidget {
  const _Clock({required this.elapsed, required this.running, this.start});
  final Duration elapsed;
  final bool running;
  final DateTime? start;

  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  Timer? _t;

  bool _shown = true;

  @override
  void initState() {
    super.initState();
    AppVisibility.notifier.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shown = TickerMode.valuesOf(context).enabled;
    _sync();
  }

  @override
  void didUpdateWidget(_Clock old) {
    super.didUpdateWidget(old);
    _sync();
  }

  /// Ticks only while running, on screen and with the app in front: a
  /// hidden tab or a pocketed phone needs no clock each second.
  void _sync() {
    if (!mounted) return;
    final tick = widget.running && _shown && AppVisibility.notifier.value;
    if (tick && _t == null) {
      _t = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    } else if (!tick) {
      _t?.cancel();
      _t = null;
    }
  }

  @override
  void dispose() {
    AppVisibility.notifier.removeListener(_sync);
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final d = widget.running && widget.start != null
        ? DateTime.now().difference(widget.start!)
        : widget.elapsed;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Text(
        clockText(s, d.isNegative ? Duration.zero : d),
        style: TextStyle(
          fontSize: MediaQuery.sizeOf(context).height < 700 ? 30 : 34,
          fontWeight: FontWeight.w400,
          letterSpacing: s.fa ? 0 : 1,
          color: widget.running ? Palette.text : Palette.textMuted,
          fontFeatures: [if (!s.fa) const FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _ServerCard extends StatelessWidget {
  const _ServerCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    final l = AppLocalizations.of(context);
    final accent = AccentScope.of(context);
    final status = app.core.status;
    final place = currentPlace(status);
    final phase = vpnPhase(app.core);
    final rec = isRecommendedPlace(place.code);
    final title = rec
        ? s.recommended
        : place.city.isNotEmpty
        ? '${place.city.split(',').first} · ${place.code.toUpperCase()}'
        : countryName(l, place.code, place.name);
    final ping = phase == VpnPhase.connected ? app.stats.delayMs : 0;
    // The same bands as the figure's colour (pingColor).
    final quality = ping < 150
        ? s.qualityGood
        : ping < 400
        ? s.qualityFair
        : s.qualitySlow;
    return Semantics(
      button: true,
      label: [
        '${s.serverLabel}: $title',
        if (ping > 0) '${s.n(ping)} ${s.ms}, $quality',
      ].join(', '),
      excludeSemantics: true,
      child: GlassCard(
        onTap: onTap,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            FlagDisk(code: place.code, size: 40),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (app.prefs.smart || rec)
                    Text(
                      app.prefs.smart ? s.smartTitle : s.chooseLocation,
                      style: const TextStyle(
                        color: Palette.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                ],
              ),
            ),
            if (ping > 0)
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${s.n(ping)} ${s.ms}',
                    style: TextStyle(
                      color: pingColor(ping, accent.bright),
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    quality,
                    style: TextStyle(
                      color: pingColor(ping, accent.bright),
                      fontSize: 11.5,
                    ),
                  ),
                ],
              )
            else
              Icon(Icons.chevron_right_rounded, color: Palette.textMuted),
          ],
        ),
      ),
    );
  }
}

class _TrafficCard extends StatelessWidget {
  const _TrafficCard();

  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    final stats = app.stats;
    final status = app.core.status;
    final connected = vpnPhase(app.core) == VpnPhase.connected;
    final exit = status?.exit;
    final ip = connected && exit != null
        ? (exit.ipv4.isNotEmpty ? exit.ipv4 : exit.ipv6)
        : '';
    Widget tile(String label, int rate, List<double> series, Color color) {
      final parts = rateParts(s, rate);
      return Expanded(
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          decoration: BoxDecoration(
            color: const Color(0x14FFFFFF),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Palette.hairline),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(color: Palette.textSoft, fontSize: 13.5),
              ),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: parts.value,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            TextSpan(
                              text: ' ${parts.unit}',
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: Palette.textMuted,
                              ),
                            ),
                          ],
                        ),
                        textDirection: TextDirection.ltr,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 48,
                    child: Sparkline(values: series, color: color, height: 22),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return GlassCard(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
      child: Column(
        children: [
          Row(
            children: [
              tile(
                s.download,
                stats.downRate,
                stats.series(down: true),
                Palette.download,
              ),
              const SizedBox(width: 8),
              tile(
                s.upload,
                stats.upRate,
                stats.series(down: false),
                Palette.upload,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '${s.publicIp}  ',
                style: const TextStyle(color: Palette.textMuted, fontSize: 14),
              ),
              Flexible(
                child: Text(
                  ip.isNotEmpty ? ip : s.notVerified,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textDirection: ip.isNotEmpty ? TextDirection.ltr : null,
                  style: TextStyle(
                    color: ip.isNotEmpty ? Palette.text : Palette.textMuted,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// No account yet: the one thing to do first.
class _AccountNotice extends StatelessWidget {
  const _AccountNotice();

  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    final status = app.core.status;
    if (status == null || status.totalAccounts > 0) {
      return const SizedBox.shrink();
    }
    final s = S.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: GlassCard(
        highlight: true,
        onTap: () => app.openAccounts(context),
        child: Row(
          children: [
            GlyphIcon(Glyph.globe, color: AccentScope.of(context).bright),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.signInTitle,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    s.signInBody,
                    style: const TextStyle(
                      color: Palette.textSoft,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Palette.textMuted),
          ],
        ),
      ),
    );
  }
}

class _Favorites extends StatelessWidget {
  const _Favorites({required this.onOpenServers});
  final VoidCallback onOpenServers;

  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    final l = AppLocalizations.of(context);
    final codes = app.prefs.favorites.isNotEmpty
        ? app.prefs.favorites
        : app.prefs.recents;
    final current = currentPlace(app.core.status).code.toUpperCase();
    return Row(
      children: [
        Text(
          app.prefs.favorites.isNotEmpty || codes.isEmpty
              ? s.favorites
              : s.recents,
          style: const TextStyle(color: Palette.textSoft, fontSize: 15),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: SizedBox(
            height: 58,
            child: codes.isEmpty
                ? Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: onOpenServers,
                      child: Text(s.noFavorites, maxLines: 2),
                    ),
                  )
                : ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: codes.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, i) => Tooltip(
                      message: countryName(l, codes[i]),
                      child: InkResponse(
                        radius: 32,
                        onTap: () async {
                          tapFeedback(app.prefs.haptics);
                          try {
                            await app.catalog.choose(codes[i]);
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context)
                                  .showSnackBar(SnackBar(content: Text('$e')));
                            }
                          }
                        },
                        child: FlagDisk(
                          code: codes[i],
                          size: 54,
                          ring: codes[i] == current,
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}
