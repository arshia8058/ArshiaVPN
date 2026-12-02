import '../engine/models.dart';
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
}

enum CheckId { tunnel, killSwitch, dns, ipv6, publicIp, location }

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
/// rule: running and a connection test passed) and Android's [info].
List<SecurityCheck> securityChecks({
  required CoreStatus? status,
  required bool connected,
  required ProtectionInfo info,
}) {
  final on = status?.proxyOn ?? false;
  final vpnMode = info.mode != 'proxy';
  final checks = <SecurityCheck>[];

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
  // without VPN". Android tells a running VPN service on 10 and later.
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

  // DNS: in VPN mode apps ask the tunnel's own DNS address, which hands
  // out stand-in addresses; the name itself goes to Mozilla's proxy, which
  // resolves it there. The engine's own lookups use its resolver.
  final resolver = status?.dns ?? '';
  checks.add(
    !on || !info.tunnelUp && vpnMode
        ? SecurityCheck(CheckId.dns, CheckLevel.off, extra: resolver)
        : vpnMode
        ? SecurityCheck(
            CheckId.dns,
            CheckLevel.configured,
            detail: 'tunnel',
            extra: resolver,
          )
        : SecurityCheck(
            CheckId.dns,
            CheckLevel.warning,
            detail: 'proxy_mode',
            extra: resolver,
          ),
  );

  // IPv6: the VPN takes ::/0, so IPv6 cannot leave beside it.
  final exit6 = status?.exit?.ipv6 ?? '';
  checks.add(
    !on || !info.tunnelUp
        ? const SecurityCheck(CheckId.ipv6, CheckLevel.off)
        : info.ipv6Routed
        ? SecurityCheck(
            CheckId.ipv6,
            CheckLevel.configured,
            detail: 'routed',
            extra: exit6,
          )
        : const SecurityCheck(
            CheckId.ipv6,
            CheckLevel.warning,
            detail: 'not_routed',
          ),
  );

  // The public IP the engine's exit probe saw through the tunnel.
  final exit = status?.exit;
  final ip = exit == null
      ? ''
      : exit.ipv4.isNotEmpty
      ? exit.ipv4
      : exit.ipv6;
  checks.add(
    connected && ip.isNotEmpty
        ? SecurityCheck(
            CheckId.publicIp,
            CheckLevel.verified,
            detail: exit!.countryCode,
            extra: ip,
          )
        : on
        ? const SecurityCheck(
            CheckId.publicIp,
            CheckLevel.unavailable,
            detail: 'not_verified',
          )
        : const SecurityCheck(CheckId.publicIp, CheckLevel.off),
  );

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
  return checks;
}

/// 0..100: the share of checks that are verified or configured, for the
/// shield's ring. Checks that are only unavailable count half.
int protectionScore(List<SecurityCheck> checks) {
  if (checks.isEmpty) return 0;
  var points = 0.0;
  for (final c in checks) {
    points += switch (c.level) {
      CheckLevel.verified || CheckLevel.configured => 1,
      CheckLevel.unavailable => 0.5,
      _ => 0,
    };
  }
  return (points * 100 / checks.length).round();
}
