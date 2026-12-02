import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../engine/engine_path.dart';
import '../engine/models.dart';
import '../l10n/app_localizations.dart';
import '../monitor/session_history.dart';
import '../security/protection.dart';
import '../security/security_report.dart';
import 'app.dart';
import 'components.dart';
import 'logs_page.dart';
import 'split_tunnel_page.dart';
import 'strings.dart';
import 'theme.dart';
import 'widgets.dart'
    show CloudflareLogo, countryName, failureCodeText, warpOrange;

/// The Security Center: what is verified, what holds by configuration,
/// and what Android does not tell.
class SecurityPage extends StatefulWidget {
  const SecurityPage({super.key});

  @override
  State<SecurityPage> createState() => _SecurityPageState();
}

class _SecurityPageState extends State<SecurityPage> {
  ProtectionInfo _info = const ProtectionInfo();
  Timer? _timer;

  /// Android's state was read once: a tab built hidden has figures too.
  bool _readOnce = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Read Android's state every few seconds while this tab is shown. Once
    // here, not also in initState: didChangeDependencies follows it at
    // once, and the page asked Android twice each time it was built.
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible && _timer == null) {
      _readOnce = true;
      unawaited(_read());
      _timer = Timer.periodic(const Duration(seconds: 4), (_) => _read());
    } else if (!visible) {
      _timer?.cancel();
      _timer = null;
      if (!_readOnce) {
        _readOnce = true;
        unawaited(_read());
      }
    }
  }

  Future<void> _read() async {
    final info = await Protection.info();
    if (mounted) setState(() => _info = info);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    return ListenableBuilder(
      listenable: app.core,
      builder: (context, _) {
        final checks = securityChecks(
          status: app.core.status,
          connected: coreReportsConnected(app.core),
          info: _info,
        );
        final score = protectionScore(checks);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            TabTitle(s.securityCenter, inList: true),
            _ScoreCard(score: score, checks: checks),
            const SizedBox(height: 8),
            _EngineCard(status: app.core.status),
            for (final c in checks)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: _CheckCard(check: c, onChanged: _read),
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
            _Diagnostics(),
          ],
        );
      },
    );
  }
}

String levelText(S s, CheckLevel l) => switch (l) {
  CheckLevel.verified => s.verified,
  CheckLevel.configured => s.configured,
  CheckLevel.warning => s.attention,
  CheckLevel.off => s.off,
  CheckLevel.unavailable => s.unavailable,
};

Color levelColor(BuildContext context, CheckLevel l) => switch (l) {
  CheckLevel.verified => AccentScope.of(context).bright,
  CheckLevel.configured => AccentScope.of(context).accent,
  CheckLevel.warning => Palette.amber,
  CheckLevel.off => Palette.textMuted,
  CheckLevel.unavailable => Palette.textSoft,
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
    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          SizedBox.square(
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

class _CheckCard extends StatelessWidget {
  const _CheckCard({required this.check, required this.onChanged});
  final SecurityCheck check;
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
    };
    final body = switch ((c.id, c.detail)) {
      (CheckId.tunnel, 'connected') => s.tunnelOn,
      (CheckId.tunnel, 'connecting') => s.tunnelConnecting,
      (CheckId.tunnel, _) => s.tunnelOff,
      (CheckId.killSwitch, 'lockdown') => s.ksLockdown,
      (CheckId.killSwitch, 'always_on_only') => s.ksAlwaysOnly,
      (CheckId.killSwitch, 'not_set') => s.ksNotSet,
      (CheckId.killSwitch, 'old_android') => s.ksOldAndroid,
      (CheckId.killSwitch, _) => s.ksVpnOff,
      (CheckId.dns, 'tunnel') => s.dnsTunnel,
      (CheckId.dns, 'proxy_mode') => s.dnsProxyMode,
      (CheckId.dns, _) => s.tunnelOff,
      (CheckId.ipv6, 'routed') => s.ipv6Routed,
      (CheckId.ipv6, 'not_routed') => s.ipv6NotRouted,
      (CheckId.ipv6, _) => s.tunnelOff,
      (CheckId.publicIp, 'not_verified') => s.publicIpNotVerified,
      (CheckId.publicIp, final code) when c.level == CheckLevel.verified =>
        countryName(l, code),
      (CheckId.publicIp, _) => s.tunnelOff,
      (CheckId.location, 'mismatch') => s.exitMismatch(countryName(l, c.extra)),
      (CheckId.location, 'match') =>
        '${s.exitMatch} · ${countryName(l, c.extra)}',
      (CheckId.location, 'not_verified') => s.publicIpNotVerified,
      (CheckId.location, _) => s.tunnelOff,
    };
    final extra = switch (c.id) {
      CheckId.dns when c.extra.isNotEmpty => '${s.engineResolver}: ${c.extra}',
      CheckId.tunnel when c.extra.isNotEmpty =>
        '${s.transport}: ${c.extra.toUpperCase()}',
      CheckId.publicIp || CheckId.ipv6 => c.extra,
      _ => '',
    };
    final color = levelColor(context, c.level);
    return GlassCard(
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
          if (extra.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              extra,
              textDirection: c.id == CheckId.publicIp || c.id == CheckId.ipv6
                  ? TextDirection.ltr
                  : null,
              style: const TextStyle(
                color: Palette.text,
                fontSize: 13.5,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
          if (c.id == CheckId.killSwitch) ...[
            const SizedBox(height: 10),
            Text(
              s.ksHowTo,
              style: const TextStyle(color: Palette.textMuted, fontSize: 12.5),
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
