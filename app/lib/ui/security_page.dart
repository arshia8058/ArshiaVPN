import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../engine/android_core.dart';
import '../engine/engine_path.dart';
import '../engine/models.dart';
import '../engine/updates.dart' show updateProxy;
import '../l10n/app_localizations.dart';
import '../monitor/session_history.dart';
import '../security/leak_test.dart';
import '../security/protection.dart';
import '../security/security_report.dart';
import 'app.dart';
import 'components.dart';
import 'logs_page.dart';
import 'split_tunnel_page.dart';
import 'strings.dart';
import 'format.dart' show formatAgo;
import 'theme.dart';
import 'visible_polling.dart';
import 'widgets.dart'
    show CloudflareLogo, countryName, failureCodeText, warpOrange;

/// The Security Center: what is verified, what holds by configuration,
/// and what Android does not tell.
class SecurityPage extends StatefulWidget {
  const SecurityPage({super.key});

  @override
  State<SecurityPage> createState() => _SecurityPageState();
}

class _SecurityPageState extends State<SecurityPage>
    with VisiblePolling<SecurityPage> {
  ProtectionInfo _info = const ProtectionInfo();

  /// Off in widget tests, which have no network: the test runs only when
  /// asked there.
  static final bool _autoLeakTest = !Platform.environment.containsKey(
    'FLUTTER_TEST',
  );

  /// Android's state is read every few seconds while this tab is shown and
  /// the app is in front (VisiblePolling), and once when built hidden.
  @override
  Duration get pollEvery => const Duration(seconds: 4);

  bool _readOnce = false;

  @override
  void poll() => unawaited(_read());

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_readOnce) {
      _readOnce = true;
      if (!polling) unawaited(_read());
    }
  }

  Future<void> _read() async {
    final info = await Protection.info();
    if (!mounted) return;
    setState(() => _info = info);
    _maybeAutoTest();
  }

  /// Runs the leak test once per connection while the page is shown.
  void _maybeAutoTest() {
    if (!_autoLeakTest || !polling) return;
    final app = ArshiaScope.of(context);
    final key = connectionKey(app.core.status);
    if (!coreReportsConnected(app.core) || app.leaks.running) return;
    if (app.leaks.lastKey == key) return;
    unawaited(_runLeakTest());
  }

  Future<void> _runLeakTest() {
    final app = ArshiaScope.of(context);
    final status = app.core.status;
    return app.leaks.run(
      proxy: updateProxy(status),
      key: connectionKey(status),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    return ShownListenableBuilder(
      listenable: Listenable.merge([
        app.core,
        app.leaks,
        AndroidCore.appRoutingMode,
        AndroidCore.selectedAppsCount,
      ]),
      builder: (context, _) {
        final connected = coreReportsConnected(app.core);
        final key = connectionKey(app.core.status);
        final leak = app.leaks.resultFor(key);
        final checks = securityChecks(
          status: app.core.status,
          connected: connected,
          info: _info,
          leak: leak,
          splitApps: AndroidCore.appRoutingMode.value == 'selected'
              ? AndroidCore.selectedAppsCount.value
              : 0,
        );
        final score = protectionScore(checks);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            TabTitle(s.securityCenter, inList: true),
            _ScoreCard(score: score, checks: checks),
            const SizedBox(height: 8),
            _LeakTestCard(
              leak: leak,
              older: leak == null ? app.leaks.last : null,
              running: app.leaks.running,
              canRun: connected && updateProxy(app.core.status) != null,
              onRun: _runLeakTest,
            ),
            const SizedBox(height: 8),
            _EngineCard(status: app.core.status),
            for (final c in checks)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: _CheckCard(
                  check: c,
                  leak: leak,
                  status: app.core.status,
                  onChanged: _read,
                ),
              ),
            SectionLabel(s.splitTunneling),
            CardList(
              children: [
                NavRow(
                  title: s.splitTunneling,
                  leading: const GlyphIcon(Glyph.servers, size: 22),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ArshiaScope(
                        state: app,
                        child: const SplitTunnelPage(),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            SectionLabel(s.diagnostics),
            const _Diagnostics(),
          ],
        );
      },
    );
  }
}

/// What a leak test belongs to: the running proxy and the network it
/// runs on. Null while nothing runs.
String? connectionKey(CoreStatus? s) => s == null || !s.proxyOn
    ? null
    : '${s.proxy?.startedAt}|${s.networkChangedAt}|${s.selection}';

String levelText(S s, CheckLevel l) => switch (l) {
  CheckLevel.verified => s.verified,
  CheckLevel.configured => s.configured,
  CheckLevel.warning => s.attention,
  CheckLevel.off => s.off,
  CheckLevel.unavailable => s.unavailable,
  CheckLevel.notTested => s.notTested,
};

Color levelColor(BuildContext context, CheckLevel l) => switch (l) {
  CheckLevel.verified => AccentScope.of(context).bright,
  CheckLevel.configured => AccentScope.of(context).accent,
  CheckLevel.warning => Palette.amber,
  CheckLevel.off => Palette.textMuted,
  CheckLevel.unavailable || CheckLevel.notTested => Palette.textSoft,
};

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({required this.score, required this.checks});
  final int score;
  final List<SecurityCheck> checks;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final accent = AccentScope.of(context);
    final verified = checks.where((c) => c.level == CheckLevel.verified).length;
    final warn = checks.where((c) => c.level == CheckLevel.warning).length;
    final unknown = checks
        .where(
          (c) =>
              c.level == CheckLevel.unavailable ||
              c.level == CheckLevel.notTested,
        )
        .length;
    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Semantics(
            label: '${s.protectionLevel} ${s.n(score)}%',
            child: SizedBox.square(
              dimension: 92,
              child: CustomPaint(
                painter: _RingPainter(
                  score / 100,
                  score >= 70 ? accent.bright : Palette.amber,
                ),
                child: Center(
                  child: GlyphIcon(
                    Glyph.shield,
                    size: 34,
                    color: score >= 70 ? accent.bright : Palette.textSoft,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.protectionLevel,
                  style: const TextStyle(
                    color: Palette.textMuted,
                    fontSize: 13,
                  ),
                ),
                Text(
                  '${s.n(score)}%',
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    StatusPill(
                      label: '${s.n(verified)} ${s.verified}',
                      color: accent.bright,
                    ),
                    if (warn > 0)
                      StatusPill(
                        label: '${s.n(warn)} ${s.attention}',
                        color: Palette.amber,
                      ),
                    if (unknown > 0)
                      StatusPill(
                        label: s.nUnknown(unknown),
                        color: Palette.textSoft,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color);
  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(5);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = Palette.steel,
    );
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * value.clamp(0, 1),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value || old.color != color;
}

/// The leak test: when it ran, and the button to run it again.
class _LeakTestCard extends StatelessWidget {
  const _LeakTestCard({
    required this.leak,
    required this.older,
    required this.running,
    required this.canRun,
    required this.onRun,
  });

  /// The test of this connection; [older] one of an earlier connection.
  final LeakResult? leak;
  final LeakResult? older;
  final bool running, canRun;
  final Future<void> Function() onRun;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final l = AppLocalizations.of(context);
    final when = leak == null
        ? (older == null ? s.noLeakTestYet : s.leakTestOld)
        : s.lastLeakTest(s.n(formatAgo(l, leak!.at)));
    return GlassCard(
      key: const ValueKey('security-leak-test'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const GlyphIcon(Glyph.shield, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  s.leakTest,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (running)
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            running ? s.leakTesting : (canRun ? when : s.leakTestNeedsVpn),
            style: const TextStyle(color: Palette.textSoft, fontSize: 13.5),
          ),
          const SizedBox(height: 10),
          Semantics(
            button: true,
            label: s.runLeakTest,
            child: OutlinedButton(
              onPressed: running || !canRun ? null : () => unawaited(onRun()),
              child: Text(running ? s.leakTesting : s.runLeakTest),
            ),
          ),
          _Details(
            lines: [
              if (leak != null)
                (s.testTook, '${s.n(leak!.took.inMilliseconds)} ${s.ms}'),
            ],
            note: s.leakTestServices,
          ),
        ],
      ),
    );
  }
}

class _CheckCard extends StatelessWidget {
  const _CheckCard({
    required this.check,
    required this.onChanged,
    this.leak,
    this.status,
  });
  final SecurityCheck check;
  final LeakResult? leak;
  final CoreStatus? status;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final l = AppLocalizations.of(context);
    final c = check;
    final (title, glyph) = switch (c.id) {
      CheckId.tunnel => (s.tunnel, Glyph.shield),
      CheckId.killSwitch => (s.killSwitch, Glyph.bolt),
      CheckId.dns => (s.dns, Glyph.servers),
      CheckId.ipv6 => (s.ipv6, Glyph.globe),
      CheckId.publicIp => (s.publicIpTitle, Glyph.globe),
      CheckId.location => (s.exitLocation, Glyph.map),
      CheckId.splitTunnel => (s.splitTunnelTitle, Glyph.servers),
    };
    String country(String code) =>
        code.isEmpty ? '' : ' (${countryName(l, code)})';
    final body = switch ((c.id, c.detail)) {
      (CheckId.tunnel, 'connected') => s.tunnelOn,
      (CheckId.tunnel, 'connecting') => s.tunnelConnecting,
      (CheckId.tunnel, _) => s.tunnelOff,
      (CheckId.killSwitch, 'lockdown') => s.ksLockdown,
      (CheckId.killSwitch, 'always_on_only') => s.ksAlwaysOnly,
      (CheckId.killSwitch, 'not_set') => s.ksNotSet,
      (CheckId.killSwitch, 'old_android') => s.ksOldAndroid,
      (CheckId.killSwitch, _) => s.ksVpnOff,
      (CheckId.dns, 'not_tested') => s.dnsNotTested,
      (CheckId.dns, 'service_failed') => s.dnsServiceFailed,
      (CheckId.dns, 'no_leak') => s.dnsNoLeak,
      (CheckId.dns, 'leak') => s.dnsLeak,
      (CheckId.dns, 'no_baseline') => s.dnsNoBaseline,
      (CheckId.dns, 'proxy_mode') => s.dnsProxyMode,
      (CheckId.dns, _) => s.tunnelOff,
      (CheckId.ipv6, 'routed_not_tested') => s.ipv6RoutedNotTested,
      (CheckId.ipv6, 'via_tunnel') => s.ipv6ViaTunnel,
      (CheckId.ipv6, 'leak') => s.ipv6Leak,
      (CheckId.ipv6, 'held_back') => s.ipv6HeldBack,
      (CheckId.ipv6, 'none') => s.ipv6None,
      (CheckId.ipv6, 'proxy_mode') => s.ipv6ProxyMode,
      (CheckId.ipv6, 'not_routed') => s.ipv6NotRouted,
      (CheckId.ipv6, _) => s.tunnelOff,
      (CheckId.publicIp, 'not_verified') => s.publicIpNotVerified,
      (CheckId.publicIp, 'leak') => s.publicIpLeak,
      (CheckId.publicIp, final code) when c.level == CheckLevel.verified =>
        s.publicIpSeen(country(code)),
      (CheckId.publicIp, _) => s.tunnelOff,
      (CheckId.location, 'mismatch') => s.exitMismatch(countryName(l, c.extra)),
      (CheckId.location, 'match') =>
        '${s.exitMatch} · ${countryName(l, c.extra)}',
      (CheckId.location, 'not_verified') => s.publicIpNotVerified,
      (CheckId.location, _) => s.tunnelOff,
      (CheckId.splitTunnel, 'apps') => s.splitSomeApps(
        int.tryParse(c.extra) ?? 0,
      ),
      (CheckId.splitTunnel, _) => s.splitAllApps,
    };
    final details = _detailsFor(s, c);
    final color = levelColor(context, c.level);
    return GlassCard(
      child: Semantics(
        container: true,
        label: '$title: ${levelText(s, c.level)}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                GlyphIcon(glyph, size: 22, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                StatusPill(label: levelText(s, c.level), color: color),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              body,
              style: const TextStyle(color: Palette.textSoft, fontSize: 13.5),
            ),
            if (details.isNotEmpty) _Details(lines: details),
            if (c.id == CheckId.killSwitch) ...[
              const SizedBox(height: 10),
              Text(
                s.ksHowTo,
                style: const TextStyle(
                  color: Palette.textMuted,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  await Protection.openVpnSettings();
                  await onChanged();
                },
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: Text(s.openVpnSettings),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// The figures behind a check, for the expandable details. The phone's
  /// own address is shown masked.
  List<(String, String)> _detailsFor(S s, SecurityCheck c) {
    final r = leak;
    String or(String? v) => v == null || v.isEmpty ? s.noAnswer : v;
    return switch (c.id) {
      CheckId.tunnel when c.extra.isNotEmpty => [
        (s.transport, c.extra.toUpperCase()),
      ],
      CheckId.dns => [
        if (status?.dns.isNotEmpty ?? false) (s.engineResolver, status!.dns),
        if (r != null && r.resolvers.isNotEmpty)
          (s.resolversSeen, c.extra)
        else if (r != null && r.dnsError.isNotEmpty)
          (s.resolversSeen, r.dnsError),
        if (r != null && r.directOrg.isNotEmpty)
          (s.yourOwnConnection, r.directOrg),
      ],
      CheckId.ipv6 => [
        if (r != null) ...[
          (s.seenThroughTunnel, or(r.tunnelIpv6)),
          (s.yourOwnConnection, or(maskIp(r.directIpv6))),
        ],
        if (status?.exit?.ipv6.isNotEmpty ?? false)
          (s.engineExitCheck, status!.exit!.ipv6),
      ],
      CheckId.publicIp => [
        if (r != null) ...[
          (s.seenThroughTunnel, or(r.tunnelIpv4)),
          (s.yourOwnConnection, or(maskIp(r.directIpv4))),
        ],
        if (status?.exit?.ipv4.isNotEmpty ?? false)
          (s.engineExitCheck, status!.exit!.ipv4)
        else if (c.extra.isNotEmpty && r == null)
          (s.engineExitCheck, c.extra),
      ],
      _ => const [],
    };
  }
}

/// "Technical details", folded until tapped.
class _Details extends StatefulWidget {
  const _Details({required this.lines, this.note = ''});
  final List<(String, String)> lines;
  final String note;

  @override
  State<_Details> createState() => _DetailsState();
}

class _DetailsState extends State<_Details> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    if (widget.lines.isEmpty && widget.note.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 4),
        Semantics(
          button: true,
          expanded: _open,
          child: InkWell(
            onTap: () => setState(() => _open = !_open),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    s.technicalDetails,
                    style: const TextStyle(
                      color: Palette.textMuted,
                      fontSize: 12.5,
                    ),
                  ),
                  Icon(
                    _open
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                    color: Palette.textMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_open) ...[
          for (final (k, v) in widget.lines)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(
                      k,
                      style: const TextStyle(
                        color: Palette.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: Text(
                      v,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        color: Palette.text,
                        fontSize: 12.5,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (widget.note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                widget.note,
                style: const TextStyle(color: Palette.textMuted, fontSize: 12),
              ),
            ),
        ],
      ],
    );
  }
}

class _Diagnostics extends StatelessWidget {
  const _Diagnostics();

  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    final l = AppLocalizations.of(context);
    final accent = AccentScope.of(context);
    final test = app.core.lastTest;
    final on = app.core.status?.proxyOn ?? false;
    Widget stage(String label, int ms) => Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(color: Palette.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 2),
          Text('${s.n(ms)} ${s.ms}', style: const TextStyle(fontSize: 14.5)),
        ],
      ),
    );
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (test != null) ...[
            Row(
              children: [
                Icon(
                  test.ok
                      ? Icons.check_circle_rounded
                      : Icons.error_outline_rounded,
                  color: test.ok ? accent.bright : Palette.danger,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(test.ok ? s.testPassed : s.testFailed)),
              ],
            ),
            if (test.ok) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  stage(s.tunnelSetup, test.tunnelMs),
                  stage(s.tlsSetup, test.tlsMs),
                  stage(s.response, test.responseMs),
                  stage(s.total, test.totalMs),
                ],
              ),
            ] else if (test.errorCode.isNotEmpty || test.error.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                test.errorCode.isNotEmpty
                    ? failureCodeText(l, test.errorCode)
                    : test.error,
                style: const TextStyle(color: Palette.textSoft, fontSize: 13),
              ),
            ],
            const SizedBox(height: 12),
          ],
          FilledButton(
            onPressed: !on || app.core.testing
                ? null
                : () => unawaited(app.core.runTest().catchError((Object _) {})),
            child: Text(app.core.testing ? s.testing : s.runTest),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: Text(s.engineLogs)),
                  body: SafeArea(
                    top: false,
                    child: LogsPage(core: app.core, connections: false),
                  ),
                ),
              ),
            ),
            child: Text(s.engineLogs),
          ),
        ],
      ),
    );
  }
}

/// Which engine carries the traffic now: Mozilla directly, or Mozilla
/// through the WARP backup. Information, not a check: it does not count
/// in the score, since either way the traffic leaves through Mozilla.
class _EngineCard extends StatelessWidget {
  const _EngineCard({required this.status});
  final CoreStatus? status;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final path = enginePath(status);
    final viaWarp =
        path == EnginePath.mozillaViaWarp || path == EnginePath.warpStarting;
    final (value, explain) = switch (path) {
      EnginePath.none => (s.engineMozilla, s.engineExplainOff),
      EnginePath.mozilla => (s.engineMozillaDirect, s.engineExplainDirect),
      EnginePath.warpStarting => (s.engineWarpStarting, s.engineExplainWarp),
      EnginePath.mozillaViaWarp => (s.engineViaWarp, s.engineExplainWarp),
    };
    final color = viaWarp ? warpOrange : Palette.textSoft;
    return GlassCard(
      key: const ValueKey('security-engine'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          SizedBox(
            width: 28,
            child: viaWarp
                ? const CloudflareLogo(height: 16)
                : Icon(Icons.memory_rounded, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${s.engine}: $value',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: viaWarp ? warpOrange : null,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  explain,
                  style: const TextStyle(
                    color: Palette.textMuted,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
