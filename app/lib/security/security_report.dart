import '../engine/models.dart';
import 'leak_test.dart';
import 'protection.dart';

/// How sure a check is.
enum CheckLevel {
  /// Measured now: a connection test or Android itself said so.
  verified,

  /// True by how the VPN is set up (its routes, its DNS), not measured.
  configured,

  /// Something the user may want to change.
  warning,

  /// The VPN is off: nothing to check.
  off,

  /// Android or the engine does not tell; shown as such, never guessed.
  unavailable,

  /// Could be measured, but no test has measured it yet (or the test's
  /// service did not answer). Never counted as a pass.
  notTested,
}

enum CheckId { tunnel, killSwitch, dns, ipv6, publicIp, location, splitTunnel }

/// One line of the Security Center.
class SecurityCheck {
  const SecurityCheck(this.id, this.level, {this.detail = '', this.extra = ''});
  final CheckId id;
  final CheckLevel level;

  /// A machine word the screen puts in the user's language (see the
  /// security page), such as 'lockdown' or 'always_on_only'.
  final String detail;

  /// A value shown as is (an address, a resolver).
  final String extra;
}

/// The checks, from the engine's status ([connected] is the app's strict
/// rule: running and a connection test passed), Android's [info], the last
/// leak test ([leak], null before one ran for this connection) and the
/// split-tunnel setting ([splitApps] apps chosen while it is on, 0 off).
List<SecurityCheck> securityChecks({
  required CoreStatus? status,
  required bool connected,
  required ProtectionInfo info,
  LeakResult? leak,
  int splitApps = 0,
}) {
  final on = status?.proxyOn ?? false;
  final vpnMode = info.mode != 'proxy';
  final checks = <SecurityCheck>[];
  final tunnelOn = on && (info.tunnelUp || !vpnMode);
  // A leak test counts only while the tunnel it measured is up.
  final measured = connected && leak != null && leak.throughTunnel
      ? leak
      : null;

  // The tunnel.
  checks.add(switch ((connected, on)) {
    (true, _) => SecurityCheck(
      CheckId.tunnel,
      CheckLevel.verified,
      detail: 'connected',
      extra: status?.proxy?.transport ?? '',
    ),
    (false, true) => const SecurityCheck(
      CheckId.tunnel,
      CheckLevel.warning,
      detail: 'connecting',
    ),
    _ => const SecurityCheck(CheckId.tunnel, CheckLevel.off, detail: 'off'),
  });

  // The kill switch: Android's Always-on VPN with "Block connections
  // without VPN". Android tells a running VPN service on 10 and later;
  // otherwise it is unknown, never assumed.
  final alwaysOn = info.alwaysOn;
  final lockdown = info.lockdown;
  checks.add(
    alwaysOn == null || lockdown == null
        ? SecurityCheck(
            CheckId.killSwitch,
            CheckLevel.unavailable,
            detail: info.sdk > 0 && info.sdk < 29 ? 'old_android' : 'vpn_off',
          )
        : lockdown
        ? const SecurityCheck(
            CheckId.killSwitch,
            CheckLevel.verified,
            detail: 'lockdown',
          )
        : alwaysOn
        ? const SecurityCheck(
            CheckId.killSwitch,
            CheckLevel.warning,
            detail: 'always_on_only',
          )
        : const SecurityCheck(
            CheckId.killSwitch,
            CheckLevel.warning,
            detail: 'not_set',
          ),
  );

  // DNS: a real test resolves unique names through the tunnel and asks
  // the test service which resolvers looked them up.
  final resolver = status?.dns ?? '';
  checks.add(switch (()) {
    _ when !tunnelOn => SecurityCheck(
      CheckId.dns,
      CheckLevel.off,
      extra: resolver,
    ),
    _ when !vpnMode => SecurityCheck(
      CheckId.dns,
      CheckLevel.warning,
      detail: 'proxy_mode',
      extra: resolver,
    ),
    _ when measured == null => SecurityCheck(
      CheckId.dns,
      CheckLevel.notTested,
      detail: 'not_tested',
      extra: resolver,
    ),
    _ when !measured.dnsTested => SecurityCheck(
      CheckId.dns,
      CheckLevel.notTested,
      detail: 'service_failed',
      extra: measured.dnsError,
    ),
    _ => switch (measured.dnsLeak) {
      true => SecurityCheck(
        CheckId.dns,
        CheckLevel.warning,
        detail: 'leak',
        extra: _resolverText(measured.resolvers),
      ),
      false => SecurityCheck(
        CheckId.dns,
        CheckLevel.verified,
        detail: 'no_leak',
        extra: _resolverText(measured.resolvers),
      ),
      null => SecurityCheck(
        CheckId.dns,
        CheckLevel.notTested,
        detail: 'no_baseline',
        extra: _resolverText(measured.resolvers),
      ),
    },
  });

  // IPv6: what an IPv6-only address answers through the tunnel, against
  // the phone's own IPv6.
  final exit6 = status?.exit?.ipv6 ?? '';
  checks.add(switch (()) {
    _ when !tunnelOn => const SecurityCheck(CheckId.ipv6, CheckLevel.off),
    _ when !vpnMode => const SecurityCheck(
      CheckId.ipv6,
      CheckLevel.warning,
      detail: 'proxy_mode',
    ),
    _ when !info.ipv6Routed => const SecurityCheck(
      CheckId.ipv6,
      CheckLevel.warning,
      detail: 'not_routed',
    ),
    _ when measured == null => SecurityCheck(
      CheckId.ipv6,
      CheckLevel.notTested,
      detail: 'routed_not_tested',
      extra: exit6,
    ),
    _ when measured.ipv6Leak => SecurityCheck(
      CheckId.ipv6,
      CheckLevel.warning,
      detail: 'leak',
      extra: measured.tunnelIpv6!,
    ),
    _ when measured.tunnelIpv6 != null => SecurityCheck(
      CheckId.ipv6,
      CheckLevel.verified,
      detail: 'via_tunnel',
      extra: measured.tunnelIpv6!,
    ),
    // Nothing came out over IPv6 through the tunnel, and Android sends
    // all of it (::/0) into the VPN: held back there, not measured leaking.
    _ when measured.directIpv6 != null => const SecurityCheck(
      CheckId.ipv6,
      CheckLevel.configured,
      detail: 'held_back',
    ),
    _ => const SecurityCheck(CheckId.ipv6, CheckLevel.verified, detail: 'none'),
  });

  // The public IP: the leak test's own request through the tunnel, else
  // the engine's exit probe.
  final exit = status?.exit;
  final probeIp = exit == null
      ? ''
      : exit.ipv4.isNotEmpty
      ? exit.ipv4
      : exit.ipv6;
  checks.add(switch (()) {
    _ when measured != null && measured.ipv4Leak => SecurityCheck(
      CheckId.publicIp,
      CheckLevel.warning,
      detail: 'leak',
      extra: measured.tunnelIpv4!,
    ),
    _ when measured?.tunnelIpv4 != null => SecurityCheck(
      CheckId.publicIp,
      CheckLevel.verified,
      detail: exit?.countryCode ?? '',
      extra: measured!.tunnelIpv4!,
    ),
    _ when connected && probeIp.isNotEmpty => SecurityCheck(
      CheckId.publicIp,
      CheckLevel.verified,
      detail: exit!.countryCode,
      extra: probeIp,
    ),
    _ when on => const SecurityCheck(
      CheckId.publicIp,
      CheckLevel.unavailable,
      detail: 'not_verified',
    ),
    _ => const SecurityCheck(CheckId.publicIp, CheckLevel.off),
  });

  // The exit country matches the chosen location.
  final mismatch = status?.exitMismatch;
  checks.add(
    !connected
        ? const SecurityCheck(CheckId.location, CheckLevel.off)
        : mismatch != null
        ? SecurityCheck(
            CheckId.location,
            CheckLevel.warning,
            detail: 'mismatch',
            extra: mismatch.exitCountryCode,
          )
        : exit != null && exit.countryCode.isNotEmpty
        ? SecurityCheck(
            CheckId.location,
            CheckLevel.verified,
            detail: 'match',
            extra: exit.countryCode,
          )
        : const SecurityCheck(
            CheckId.location,
            CheckLevel.unavailable,
            detail: 'not_verified',
          ),
  );

  // Split tunneling: apps left outside the VPN use the phone's own
  // connection by design. Only in VPN mode (proxy mode is flagged above).
  if (vpnMode) {
    checks.add(
      splitApps > 0
          ? SecurityCheck(
              CheckId.splitTunnel,
              CheckLevel.warning,
              detail: 'apps',
              extra: '$splitApps',
            )
          : const SecurityCheck(
              CheckId.splitTunnel,
              CheckLevel.configured,
              detail: 'all_apps',
            ),
    );
  }
  return checks;
}

String _resolverText(List<DnsResolver> rs) => [
  for (final r in rs.take(4))
    [r.ip, if (r.countryCode.isNotEmpty) r.countryCode].join(' · '),
  if (rs.length > 4) '+${rs.length - 4}',
].join('\n');

/// 0..100: the share of checks that are verified, or hold by how the VPN
/// is set up. Unknown, untested, off and warning checks earn nothing: a
/// result nobody measured never counts as a pass.
int protectionScore(List<SecurityCheck> checks) {
  if (checks.isEmpty) return 0;
  var points = 0;
  for (final c in checks) {
    if (c.level == CheckLevel.verified || c.level == CheckLevel.configured) {
      points++;
    }
  }
  return (points * 100 / checks.length).round();
}
