import 'package:arshia_vpn/engine/models.dart';
import 'package:arshia_vpn/security/protection.dart';
import 'package:arshia_vpn/security/security_report.dart';
import 'package:flutter_test/flutter_test.dart';

CoreStatus status({
  bool on = true,
  Map<String, Object?>? exit,
  Map<String, Object?>? mismatch,
}) => CoreStatus.fromJson({
  'state': {'phase': on ? 'running' : 'off'},
  'proxy': {'country_code': 'DE', 'transport': 'h3'},
  'dns': 'DoH https://1.1.1.1/dns-query',
  'exit': ?exit,
  'exit_mismatch': ?mismatch,
});

SecurityCheck check(List<SecurityCheck> all, CheckId id) =>
    all.firstWhere((c) => c.id == id);

void main() {
  const vpnUp = ProtectionInfo(
    sdk: 34,
    serviceOn: true,
    tunnelUp: true,
    alwaysOn: true,
    lockdown: true,
    ipv6Routed: true,
  );

  test('connected and verified: tunnel, kill switch, IP and place', () {
    final all = securityChecks(
      status: status(exit: {'ipv4': '203.0.113.9', 'country_code': 'DE'}),
      connected: true,
      info: vpnUp,
    );
    expect(check(all, CheckId.tunnel).level, CheckLevel.verified);
    expect(check(all, CheckId.killSwitch).level, CheckLevel.verified);
    expect(check(all, CheckId.dns).level, CheckLevel.configured);
    expect(check(all, CheckId.ipv6).level, CheckLevel.configured);
    expect(check(all, CheckId.publicIp).extra, '203.0.113.9');
    expect(check(all, CheckId.location).detail, 'match');
    expect(protectionScore(all), 100);
  });

  test('a public IP is never shown as verified before a test passed', () {
    final all = securityChecks(
      status: status(exit: {'ipv4': '203.0.113.9', 'country_code': 'DE'}),
      connected: false,
      info: vpnUp,
    );
    expect(check(all, CheckId.tunnel).level, CheckLevel.warning);
    expect(check(all, CheckId.publicIp).level, CheckLevel.unavailable);
    expect(check(all, CheckId.publicIp).detail, 'not_verified');
  });

  test('what Android does not tell is unavailable, not guessed', () {
    final all = securityChecks(
      status: status(on: false),
      connected: false,
      info: const ProtectionInfo(sdk: 28),
    );
    expect(check(all, CheckId.killSwitch).level, CheckLevel.unavailable);
    expect(check(all, CheckId.killSwitch).detail, 'old_android');
    expect(check(all, CheckId.tunnel).level, CheckLevel.off);
  });

  test('always-on without lockdown asks for attention', () {
    final all = securityChecks(
      status: status(),
      connected: true,
      info: const ProtectionInfo(
        sdk: 34,
        tunnelUp: true,
        alwaysOn: true,
        lockdown: false,
        ipv6Routed: true,
      ),
    );
    expect(check(all, CheckId.killSwitch).detail, 'always_on_only');
    expect(check(all, CheckId.killSwitch).level, CheckLevel.warning);
  });

  test('another exit country than the chosen one is flagged', () {
    final all = securityChecks(
      status: status(
        exit: {'ipv4': '198.51.100.1', 'country_code': 'BE'},
        mismatch: {'chosen_country_code': 'DE', 'exit_country_code': 'BE'},
      ),
      connected: true,
      info: vpnUp,
    );
    expect(check(all, CheckId.location).level, CheckLevel.warning);
    expect(check(all, CheckId.location).extra, 'BE');
  });

  test('proxy mode covers only apps set up for it', () {
    final all = securityChecks(
      status: status(),
      connected: true,
      info: const ProtectionInfo(sdk: 34, mode: 'proxy'),
    );
    expect(check(all, CheckId.dns).detail, 'proxy_mode');
  });
}
