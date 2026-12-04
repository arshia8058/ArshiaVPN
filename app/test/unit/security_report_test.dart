import 'package:arshia_vpn/engine/models.dart';
import 'package:arshia_vpn/security/leak_test.dart';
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
    // Not measured yet: never a pass.
    expect(check(all, CheckId.dns).level, CheckLevel.notTested);
    expect(check(all, CheckId.ipv6).level, CheckLevel.notTested);
    expect(check(all, CheckId.publicIp).extra, '203.0.113.9');
    expect(check(all, CheckId.location).detail, 'match');
    expect(check(all, CheckId.splitTunnel).level, CheckLevel.configured);
    // 5 of 7: tunnel, kill switch, IP, place, all apps.
    expect(protectionScore(all), 71);
  });

  LeakResult leak({
    String? t4 = '203.0.113.9',
    String? t6,
    String? d4 = '5.160.1.2',
    String? d6,
    String country = 'IR',
    String org = 'AS44244 Irancell',
    List<DnsResolver> resolvers = const [
      DnsResolver(
        ip: '172.68.1.1',
        countryCode: 'DE',
        org: 'AS13335 Cloudflare',
      ),
    ],
    bool dns = true,
  }) => LeakResult(
    at: DateTime(2026, 12, 4),
    throughTunnel: true,
    tunnelIpv4: t4,
    tunnelIpv6: t6,
    directIpv4: d4,
    directIpv6: d6,
    directCountry: country,
    directOrg: org,
    exitCountry: 'DE',
    resolvers: resolvers,
    dnsTested: dns,
    dnsError: dns ? '' : 'service_unreachable',
  );

  List<SecurityCheck> withLeak(LeakResult r, {int split = 0}) => securityChecks(
    status: status(exit: {'ipv4': '203.0.113.9', 'country_code': 'DE'}),
    connected: true,
    info: vpnUp,
    leak: r,
    splitApps: split,
  );

  test('a clean leak test verifies DNS, IPv6 and the IP', () {
    final all = withLeak(leak(t6: '2001:db8::9', d6: '2a01:5ec0::1'));
    expect(check(all, CheckId.dns).level, CheckLevel.verified);
    expect(check(all, CheckId.ipv6).detail, 'via_tunnel');
    expect(check(all, CheckId.ipv6).level, CheckLevel.verified);
    expect(check(all, CheckId.publicIp).level, CheckLevel.verified);
    expect(protectionScore(all), 100);
  });

  test('a resolver of the own network is a DNS leak', () {
    final all = withLeak(
      leak(
        resolvers: const [
          DnsResolver(ip: '5.160.9.9', countryCode: 'IR', org: 'AS44244 x'),
        ],
      ),
    );
    expect(check(all, CheckId.dns).level, CheckLevel.warning);
    expect(check(all, CheckId.dns).detail, 'leak');
  });

  test('the own IPv6 through the tunnel is a leak; none is held back', () {
    expect(
      check(withLeak(leak(t6: '2a01::1', d6: '2a01::1')), CheckId.ipv6).detail,
      'leak',
    );
    expect(
      check(withLeak(leak(d6: '2a01::1')), CheckId.ipv6).detail,
      'held_back',
    );
    expect(check(withLeak(leak()), CheckId.ipv6).detail, 'none');
  });

  test('the own IPv4 through the tunnel is a leak', () {
    final all = withLeak(leak(t4: '5.160.1.2'));
    expect(check(all, CheckId.publicIp).detail, 'leak');
    expect(check(all, CheckId.publicIp).level, CheckLevel.warning);
  });

  test('a DNS service that did not answer is not tested, never a pass', () {
    final all = withLeak(leak(dns: false, resolvers: const []));
    expect(check(all, CheckId.dns).level, CheckLevel.notTested);
    expect(check(all, CheckId.dns).detail, 'service_failed');
  });

  test('without a baseline the DNS result is not counted', () {
    final all = withLeak(
      leak(
        country: '',
        org: '',
        resolvers: const [DnsResolver(ip: '9.9.9.9', countryCode: 'US')],
      ),
    );
    expect(check(all, CheckId.dns).level, CheckLevel.notTested);
    expect(check(all, CheckId.dns).detail, 'no_baseline');
  });

  test('apps left out by split tunneling are flagged', () {
    final all = withLeak(leak(), split: 3);
    expect(check(all, CheckId.splitTunnel).level, CheckLevel.warning);
    expect(check(all, CheckId.splitTunnel).extra, '3');
  });

  test('unknown results earn nothing', () {
    final score = protectionScore(const [
      SecurityCheck(CheckId.tunnel, CheckLevel.verified),
      SecurityCheck(CheckId.killSwitch, CheckLevel.unavailable),
      SecurityCheck(CheckId.dns, CheckLevel.notTested),
      SecurityCheck(CheckId.ipv6, CheckLevel.off),
    ]);
    expect(score, 25);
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
