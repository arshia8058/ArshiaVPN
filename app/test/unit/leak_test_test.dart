import 'dart:convert';

import 'package:arshia_vpn/security/leak_test.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('runs every request on its path and reads the answers', () async {
    final seen = <String>[];
    Future<String> fetch(
      Uri url, {
      String? proxy,
      required Duration timeout,
    }) async {
      seen.add('${proxy == null ? 'direct' : 'tunnel'} ${url.host}${url.path}');
      final host = url.host;
      if (host == 'api.ipify.org') {
        return jsonEncode({'ip': proxy == null ? '5.160.1.2' : '203.0.113.9'});
      }
      if (host == 'api6.ipify.org') {
        if (proxy != null) throw Exception('no v6 at the exit');
        return jsonEncode({'ip': '2a01:5ec0::1'});
      }
      if (host == 'ipinfo.io') {
        return jsonEncode({
          'ip': '5.160.1.2',
          'country': 'IR',
          'org': 'AS44244 Irancell',
        });
      }
      if (host == 'bash.ws' && url.path == '/id') return 'abc123def456\n';
      if (host.endsWith('.abc123def456.bash.ws')) return 'ok';
      if (url.path == '/dnsleak/test/abc123def456') {
        return jsonEncode([
          {'ip': '203.0.113.9', 'country': 'de', 'type': 'ip'},
          {
            'ip': '172.68.1.1',
            'country': 'de',
            'country_name': 'Germany',
            'asn': 'AS13335 CloudFlare Inc',
            'type': 'dns',
          },
          {'ip': 'DNS is not leaking.', 'type': 'conclusion'},
        ]);
      }
      throw Exception('unexpected $url');
    }

    final r = await LeakTester(fetch: fetch).run(proxy: '127.0.0.1:8080');
    expect(r.throughTunnel, isTrue);
    expect(r.tunnelIpv4, '203.0.113.9');
    expect(r.tunnelIpv6, isNull);
    expect(r.directIpv4, '5.160.1.2');
    expect(r.directIpv6, '2a01:5ec0::1');
    expect(r.directCountry, 'IR');
    expect(r.exitCountry, 'DE');
    expect(r.resolvers.single.ip, '172.68.1.1');
    expect(r.dnsTested, isTrue);
    expect(r.dnsLeak, isFalse);
    expect(r.ipv4Leak, isFalse);
    expect(seen, contains('tunnel bash.ws/id'));
    expect(seen, contains('direct ipinfo.io/json'));
  });

  test('no proxy: nothing through the tunnel is claimed', () async {
    Future<String> fetch(Uri url, {String? proxy, required Duration timeout}) =>
        throw Exception('offline');
    final r = await LeakTester(fetch: fetch).run(proxy: null);
    expect(r.throughTunnel, isFalse);
    expect(r.tunnelIpv4, isNull);
    expect(r.dnsTested, isFalse);
    expect(r.dnsLeak, isNull);
  });

  test('a garbage answer is not taken for an address', () async {
    Future<String> fetch(
      Uri url, {
      String? proxy,
      required Duration timeout,
    }) async => url.host == 'bash.ws' ? '<html>' : '{"ip":"not an ip"}';
    final r = await LeakTester(fetch: fetch).run(proxy: '127.0.0.1:1');
    expect(r.tunnelIpv4, isNull);
    expect(r.dnsTested, isFalse);
    expect(r.dnsError, 'bad_answer');
  });

  test('the same network answering is a leak even in another country', () {
    final r = LeakResult(
      at: DateTime(2026),
      throughTunnel: true,
      directCountry: 'IR',
      directOrg: 'AS44244 Irancell',
      exitCountry: 'DE',
      dnsTested: true,
      resolvers: const [
        DnsResolver(ip: '1.2.3.4', countryCode: 'DE', org: 'AS44244 Irancell'),
      ],
    );
    expect(r.dnsLeak, isTrue);
  });

  test('addresses are masked for anything written down', () {
    expect(maskIp('5.160.1.2'), '5.160.x.x');
    expect(maskIp('2a01:5ec0:1:2::1'), '2a01:5ec0:…');
    expect(maskIp(null), '');
  });
}
