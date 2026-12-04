import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Fetches [url] and gives its body; [proxy] (the VPN's own local proxy as
/// updateProxy gives it: "host:port", or "user:pass@host:port" with the
/// core's per-session login while the VPN runs) sends it through the
/// tunnel, null sends it straight out.
/// It throws on any failure (no answer, an HTTP error, a timeout).
typedef LeakFetch = Future<String> Function(
  Uri url, {
  String? proxy,
  required Duration timeout,
});

/// A DNS resolver the leak-test service saw asking for our test names.
class DnsResolver {
  const DnsResolver({
    required this.ip,
    this.countryCode = '',
    this.countryName = '',
    this.org = '',
  });

  final String ip;

  /// ISO code, upper case; '' when the service did not say.
  final String countryCode;
  final String countryName;

  /// The network (ASN and name) it belongs to.
  final String org;
}

/// What one leak test measured. Every value is what a real request
/// answered; a value that could not be measured is null (never guessed).
class LeakResult {
  const LeakResult({
    required this.at,
    required this.throughTunnel,
    this.tunnelIpv4,
    this.tunnelIpv6,
    this.directIpv4,
    this.directIpv6,
    this.directCountry = '',
    this.directOrg = '',
    this.exitCountry = '',
    this.resolvers = const [],
    this.dnsTested = false,
    this.dnsError = '',
    this.took = Duration.zero,
  });

  /// When the test finished.
  final DateTime at;

  /// The requests went through the VPN's proxy. False when it had no proxy
  /// to use: then nothing "through the tunnel" was measured.
  final bool throughTunnel;

  /// The public addresses sites see through the tunnel.
  final String? tunnelIpv4, tunnelIpv6;

  /// The phone's own addresses, outside the VPN (this app is left out of
  /// its own VPN): the ones a leak would show.
  final String? directIpv4, directIpv6;

  /// The country (ISO, upper case) and network of [directIpv4], when the
  /// lookup service answered.
  final String directCountry, directOrg;

  /// The country of the tunnel's exit, as the DNS test service saw it.
  final String exitCountry;

  /// The resolvers that looked up the test's names through the tunnel.
  final List<DnsResolver> resolvers;

  /// The DNS test ran to the end (its service answered).
  final bool dnsTested;

  /// Why it did not, in a few technical words.
  final String dnsError;
  final Duration took;

  /// A resolver of the user's own network answered a name sent through the
  /// tunnel: the same network (organisation) as the direct address, or its
  /// country when that is not the exit's. Null when it cannot be told.
  bool? get dnsLeak {
    if (!dnsTested || resolvers.isEmpty) return null;
    final org = _asn(directOrg);
    if (org.isNotEmpty && resolvers.any((r) => _asn(r.org) == org)) {
      return true;
    }
    final home = directCountry.toUpperCase();
    final exit = exitCountry.toUpperCase();
    if (home.isNotEmpty) {
      if (home == exit) {
        // The exit is in the user's own country: the country says nothing,
        // only the network (checked above) does.
        return org.isEmpty ? null : false;
      }
      return resolvers.any((r) => r.countryCode.toUpperCase() == home);
    }
    // No baseline: only a clean answer can be told, every resolver in the
    // exit's country.
    if (exit.isNotEmpty &&
        resolvers.every((r) => r.countryCode.toUpperCase() == exit)) {
      return false;
    }
    return null;
  }

  /// The tunnel showed the phone's own address.
  bool get ipv4Leak =>
      tunnelIpv4 != null && directIpv4 != null && tunnelIpv4 == directIpv4;
  bool get ipv6Leak =>
      tunnelIpv6 != null && directIpv6 != null && tunnelIpv6 == directIpv6;
}

/// "AS44244 Irancell" -> "AS44244"; the name when there is no number.
String _asn(String org) {
  final t = org.trim();
  if (t.isEmpty) return '';
  final m = RegExp(r'^AS\d+', caseSensitive: false).firstMatch(t);
  return (m?.group(0) ?? t).toUpperCase();
}

/// An address with its end hidden, for anything written down (logs,
/// details the user may screenshot): 5.160.x.x, 2a01:5ec0:…
String maskIp(String? ip) {
  if (ip == null || ip.isEmpty) return '';
  if (ip.contains(':')) {
    final parts = ip.split(':');
    return '${parts.take(2).join(':')}:…';
  }
  final parts = ip.split('.');
  if (parts.length != 4) return '…';
  return '${parts[0]}.${parts[1]}.x.x';
}

/// Real leak tests, from the app. This app is left out of its own VPN, so
/// "through the tunnel" means through the VPN's local proxy, the same
/// Mozilla exit the apps' traffic leaves by; "direct" is the phone's own
/// connection, the baseline a leak would show.
class LeakTester {
  LeakTester({LeakFetch? fetch, DateTime Function()? now})
    : _fetch = fetch ?? httpFetch,
      _now = now ?? DateTime.now;

  final LeakFetch _fetch;
  final DateTime Function() _now;

  static final ipv4Url = Uri.parse('https://api.ipify.org?format=json');
  static final ipv6Url = Uri.parse('https://api6.ipify.org?format=json');
  static final directInfoUrl = Uri.parse('https://ipinfo.io/json');
  static final dnsIdUrl = Uri.parse('https://bash.ws/id');
  static Uri dnsResultUrl(String id) =>
      Uri.parse('https://bash.ws/dnsleak/test/$id?json');
  static Uri dnsProbeUrl(int n, String id) =>
      Uri.parse('https://$n.$id.bash.ws/');

  /// Runs every test; [proxy] is the VPN's local proxy from updateProxy
  /// ("host:port" or "user:pass@host:port", the session login), null
  /// when there is none (the tunnel's figures then stay unmeasured).
  Future<LeakResult> run({
    required String? proxy,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final started = _now();
    final tunnel4 = proxy == null
        ? Future<String?>.value()
        : _ip(ipv4Url, proxy, timeout);
    final tunnel6 = proxy == null
        ? Future<String?>.value()
        : _ip(ipv6Url, proxy, timeout);
    final direct = _directInfo(timeout);
    final direct6 = _ip(ipv6Url, null, timeout);
    final dns = proxy == null
        ? Future.value(const _Dns(error: 'no_proxy'))
        : _dns(proxy, timeout);
    final d = await direct;
    final r = await dns;
    return LeakResult(
      at: _now(),
      throughTunnel: proxy != null,
      tunnelIpv4: await tunnel4,
      tunnelIpv6: await tunnel6,
      directIpv4: d.$1,
      directCountry: d.$2,
      directOrg: d.$3,
      directIpv6: await direct6,
      exitCountry: r.exitCountry,
      resolvers: r.resolvers,
      dnsTested: r.error.isEmpty,
      dnsError: r.error,
      took: _now().difference(started),
    );
  }

  Future<String?> _ip(Uri url, String? proxy, Duration timeout) async {
    try {
      final body = await _fetch(url, proxy: proxy, timeout: timeout);
      final j = jsonDecode(body);
      final ip = j is Map ? '${j['ip'] ?? ''}'.trim() : '';
      return _looksLikeIp(ip) ? ip : null;
    } catch (_) {
      return null;
    }
  }

  /// The phone's own address, country and network; the address alone
  /// when only ipify answers.
  Future<(String?, String, String)> _directInfo(Duration timeout) async {
    try {
      final j = jsonDecode(await _fetch(directInfoUrl, timeout: timeout));
      if (j is Map) {
        final ip = '${j['ip'] ?? ''}'.trim();
        if (_looksLikeIp(ip) && !ip.contains(':')) {
          return (
            ip,
            '${j['country'] ?? ''}'.trim().toUpperCase(),
            '${j['org'] ?? ''}'.trim(),
          );
        }
      }
    } catch (_) {}
    return (await _ip(ipv4Url, null, timeout), '', '');
  }

  Future<_Dns> _dns(String proxy, Duration timeout) async {
    String id;
    try {
      id = (await _fetch(dnsIdUrl, proxy: proxy, timeout: timeout)).trim();
    } catch (_) {
      return const _Dns(error: 'service_unreachable');
    }
    if (!RegExp(r'^[0-9a-zA-Z]{4,64}$').hasMatch(id)) {
      return const _Dns(error: 'bad_answer');
    }
    // Each request makes the tunnel's exit look the name up; the service
    // notes which resolvers asked. Whether the page itself answers does
    // not matter.
    await Future.wait([
      for (var n = 1; n <= 3; n++)
        _fetch(
          dnsProbeUrl(n, id),
          proxy: proxy,
          timeout: timeout,
        ).then((_) => null, onError: (Object _) => null),
    ]);
    try {
      final body = await _fetch(
        dnsResultUrl(id),
        proxy: proxy,
        timeout: timeout,
      );
      final j = jsonDecode(body);
      if (j is! List) return const _Dns(error: 'bad_answer');
      final resolvers = <DnsResolver>[];
      var exit = '';
      for (final e in j) {
        if (e is! Map) continue;
        final type = '${e['type'] ?? ''}';
        final ip = '${e['ip'] ?? ''}'.trim();
        final country = '${e['country'] ?? ''}'.trim().toUpperCase();
        if (type == 'ip') exit = country;
        if (type == 'dns' && _looksLikeIp(ip)) {
          resolvers.add(
            DnsResolver(
              ip: ip,
              countryCode: country,
              countryName: '${e['country_name'] ?? ''}',
              org: '${e['asn'] ?? e['org'] ?? ''}',
            ),
          );
        }
      }
      if (resolvers.isEmpty) return _Dns(error: 'no_resolvers', exit: exit);
      return _Dns(resolvers: resolvers, exit: exit);
    } catch (_) {
      return const _Dns(error: 'service_unreachable');
    }
  }

  static bool _looksLikeIp(String s) =>
      s.isNotEmpty && InternetAddress.tryParse(s) != null;

  /// The real fetch: dart:io's client, through [proxy] when given and
  /// straight out otherwise. Small answers only.
  static Future<String> httpFetch(
    Uri url, {
    String? proxy,
    required Duration timeout,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = timeout
      ..idleTimeout = const Duration(seconds: 2)
      ..findProxy = (_) => proxy == null ? 'DIRECT' : 'PROXY $proxy';
    try {
      final req = await client.getUrl(url).timeout(timeout);
      req.headers.set(HttpHeaders.acceptHeader, 'application/json, */*');
      final res = await req.close().timeout(timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        await res.drain<void>().catchError((_) {});
        throw HttpException('HTTP ${res.statusCode}', uri: url);
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in res.timeout(timeout)) {
        if (bytes.length + chunk.length > 64 * 1024) {
          throw const FormatException('answer too large');
        }
        bytes.add(chunk);
      }
      return utf8.decode(bytes.takeBytes(), allowMalformed: true);
    } finally {
      client.close(force: true);
    }
  }
}

class _Dns {
  const _Dns({this.resolvers = const [], this.error = '', String exit = ''})
    : exitCountry = exit;
  final List<DnsResolver> resolvers;
  final String error;
  final String exitCountry;
}
