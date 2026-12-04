import 'package:arshia_vpn/engine/models.dart';
import 'package:arshia_vpn/engine/updates.dart';
import 'package:arshia_vpn/security/leak_test.dart';
import 'package:flutter_test/flutter_test.dart';

CoreStatus _running(Map<String, Object?> proxy) => CoreStatus.fromJson({
  'state': {'phase': 'running'},
  'proxy': {'listen': '127.0.0.1:10810', ...proxy},
});

void main() {
  test('the leak test goes through the proxy with the session login', () async {
    // The Security page runs the leak test with updateProxy(status), the
    // same as the updater: with the core's per-session login (security M1).
    final proxy = updateProxy(
      _running({
        'login_required': true,
        'session_username': 'u1a2',
        'session_password': 'p3b4',
      }),
    );
    expect(proxy, 'u1a2:p3b4@127.0.0.1:10810');
    final seen = <String?>{};
    Future<String> fetch(
      Uri url, {
      String? proxy,
      required Duration timeout,
    }) async {
      seen.add(proxy);
      throw Exception('offline');
    }

    await LeakTester(fetch: fetch).run(proxy: proxy);
    // null is the direct request the tunnel's answers are compared with.
    expect(seen, {'u1a2:p3b4@127.0.0.1:10810', null});
  });

  test('no login needed: host and port only', () {
    expect(updateProxy(_running({})), '127.0.0.1:10810');
  });
}
