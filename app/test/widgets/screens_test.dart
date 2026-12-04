// One widget test per screen of ArshiaVPN 2, on the in-memory core.
import 'package:arshia_vpn/engine/android_core.dart';
import 'package:arshia_vpn/security/leak_monitor.dart';
import 'package:arshia_vpn/security/leak_test.dart';
import 'package:arshia_vpn/ui/app.dart';
import 'package:arshia_vpn/ui/split_tunnel_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/harness.dart';

class _Apps implements AppRoutingSource {
  bool savedEnabled = false;
  AppRouting? saved;
  @override
  Future<bool> enabled() async => false;
  @override
  Future<AppRouting> routing() async =>
      AppRouting(onlyChosen: false, bypass: {}, only: {}, suggested: {});
  @override
  Future<List<InstalledApp>> apps() async => const [
    InstalledApp('com.bank.app', 'Bank'),
    InstalledApp('org.mozilla.firefox', 'Firefox'),
  ];
  @override
  Future<Uint8List?> icon(String package) async => null;
  @override
  Future<void> save(bool enabled, AppRouting routing) async {
    savedEnabled = enabled;
    saved = routing;
  }
}

AppShellState shell(WidgetTester t) =>
    t.state<AppShellState>(find.byType(AppShell));

void main() {
  testWidgets('home: off, then connect turns the engine on', (tester) async {
    final h = Harness(demoApi(state: 'off'));
    await h.pump(tester);
    expect(find.text('Unprotected'), findsOneWidget);
    expect(find.text('Not connected'), findsOneWidget);
    expect(find.text('Not verified'), findsOneWidget);
    await tester.tap(find.text('Connect'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(h.api.on, isTrue);
    h.dispose();
  });

  testWidgets('home: connecting is never shown as connected', (tester) async {
    final h = Harness(demoApi(state: 'connecting'));
    await h.pump(tester);
    expect(find.text('Unprotected'), findsOneWidget);
    expect(find.text('Connected'), findsNothing);
    expect(find.text('Connecting…'), findsOneWidget);
    h.dispose();
  });

  testWidgets('home: connected after a passed test, with real figures', (
    tester,
  ) async {
    final h = Harness(demoApi(state: 'connected'));
    await h.pump(tester);
    expect(find.text('Protected'), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('185.65.134.12'), findsOneWidget);
    expect(find.text('Frankfurt · DE'), findsOneWidget);
    expect(find.text('70 ms'), findsOneWidget);
    await tester.tap(find.text('Disconnect'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    expect(h.api.on, isFalse);
    h.dispose();
  });

  testWidgets('home in Persian lays out right to left', (tester) async {
    final h = Harness(demoApi(state: 'connected'), lang: 'fa');
    await h.pump(tester);
    expect(find.text('محافظت‌شده'), findsOneWidget);
    final dir = Directionality.of(tester.element(find.text('محافظت‌شده')));
    expect(dir, TextDirection.rtl);
    h.dispose();
  });

  testWidgets('servers: list, favorite, choose, map', (tester) async {
    final h = Harness(demoApi(state: 'connected'), tab: 1);
    await h.pump(tester);
    expect(find.text('Smart selection'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Netherlands'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Netherlands').first);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pumpAndSettle();
    expect(h.api.location, 'NL');
    expect(h.prefs.recents.first, 'NL');
    await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Map'));
    await tester.pumpAndSettle();
    expect(find.text('Pinch to zoom · tap a pin'), findsOneWidget);
    h.dispose();
  });

  testWidgets('servers: Smart pings and uses the best location', (
    tester,
  ) async {
    final h = Harness(demoApi(state: 'connected'), tab: 1);
    await h.pump(tester);
    await tester.tap(find.text('Smart selection'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    expect(h.api.pings, 1);
    expect(h.api.location, 'DE');
    expect(h.prefs.smart, isTrue);
    h.dispose();
  });

  testWidgets('security: verified checks and the kill-switch guide', (
    tester,
  ) async {
    final h = Harness(demoApi(state: 'connected'), tab: 2);
    await h.pump(tester);
    expect(find.text('Security Center'), findsOneWidget);
    expect(find.text('Encrypted tunnel'), findsOneWidget);
    expect(find.text('Open Android VPN settings'), findsOneWidget);
    expect(find.text('Verified'), findsWidgets);
    h.dispose();
  });

  testWidgets('security: the leak test runs and its result counts', (
    tester,
  ) async {
    LeakMonitor.fakeTester = LeakTester(
      fetch: (url, {proxy, required timeout}) async {
        final host = url.host;
        if (host == 'api.ipify.org') {
          return proxy == null ? '{"ip":"5.160.1.2"}' : '{"ip":"203.0.113.9"}';
        }
        if (host == 'ipinfo.io') {
          return '{"ip":"5.160.1.2","country":"IR","org":"AS44244 Irancell"}';
        }
        if (host == 'bash.ws' && url.path == '/id') return 'abc123';
        if (url.path.startsWith('/dnsleak/test/')) {
          return '[{"ip":"172.68.1.1","country":"de","asn":"AS13335 CF",'
              '"type":"dns"}]';
        }
        throw Exception('no answer');
      },
    );
    addTearDown(() => LeakMonitor.fakeTester = null);
    final h = Harness(demoApi(state: 'connected'), tab: 2);
    await h.pump(tester);
    expect(find.text('No leak test for this connection yet.'), findsOneWidget);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Run leak test'));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.textContaining('Last leak test'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('No leak found'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('No leak found'), findsOneWidget);
    h.dispose();
  });

  testWidgets('statistics: live figures and history', (tester) async {
    final h = Harness(demoApi(state: 'connected'), tab: 3);
    await h.pump(tester);
    expect(find.text('Live traffic'), findsOneWidget);
    expect(find.textContaining('412 MB'), findsWidgets);
    expect(find.text('100%'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('See all'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('See all'));
    await tester.pumpAndSettle();
    expect(find.text('Connection history'), findsOneWidget);
    expect(find.textContaining('You disconnected'), findsOneWidget);
    h.dispose();
  });

  testWidgets('settings: accent, language and split tunneling', (tester) async {
    final apps = _Apps();
    SplitTunnelPage.source = apps;
    addTearDown(() => SplitTunnelPage.source = const AndroidAppRoutingSource());
    final h = Harness(demoApi(state: 'connected'), tab: 4);
    await h.pump(tester);
    final aqua = find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == 'aqua',
    );
    // The swatches sit below the fold of a lazy ListView: scroll them in.
    await tester.scrollUntilVisible(
      aqua,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(aqua);
    await tester.pumpAndSettle();
    expect(h.prefs.accent.name, 'aqua');
    await tester.ensureVisible(find.text('Split tunneling'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Split tunneling'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Exclude selected apps'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add apps'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bank'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('com.bank.app'), findsOneWidget);
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(apps.savedEnabled, isTrue);
    expect(apps.saved!.bypass, {'com.bank.app'});
    h.dispose();
  });

  testWidgets('automation: switches are kept', (tester) async {
    final h = Harness(demoApi(state: 'off'), tab: 4);
    await h.pump(tester);
    await tester.tap(find.text('Automation'));
    await tester.pumpAndSettle();
    expect(find.text('Current Wi-Fi: Home-5G'), findsOneWidget);
    await tester.tap(find.text('Connect on mobile data'));
    await tester.pumpAndSettle();
    expect(h.prefs.autoConnectMobileData, isTrue);
    await tester.tap(find.text('Trust current Wi-Fi'));
    await tester.pumpAndSettle();
    expect(h.prefs.trustedSsids, ['Home-5G']);
    h.dispose();
  });

  testWidgets('home names the engine: Mozilla directly', (tester) async {
    final h = Harness(demoApi(state: 'connected'));
    await h.pump(tester);
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Engine: Mozilla · direct'), findsOneWidget);
    h.dispose();
  });

  testWidgets('home names the engine: Mozilla via the WARP backup', (
    tester,
  ) async {
    final h = Harness(demoApi(state: 'warp'));
    await h.pump(tester);
    expect(find.text('Connected'), findsOneWidget);
    expect(find.text('Engine: Mozilla · via WARP backup'), findsOneWidget);
    expect(h.history.current?.viaWarp, isTrue);
    h.dispose();
  });

  testWidgets('a WARP backup without its tunnel is never shown connected', (
    tester,
  ) async {
    final h = Harness(demoApi(state: 'warp_lost'));
    await h.pump(tester);
    expect(find.text('Connected'), findsNothing);
    expect(find.text('Protected'), findsNothing);
    expect(
      find.text('WARP backup lost its tunnel; finding another…'),
      findsOneWidget,
    );
    h.dispose();
  });

  testWidgets('home says when it is trying the WARP backup', (tester) async {
    final h = Harness(demoApi(state: 'warp_starting'));
    await h.pump(tester);
    expect(find.text('Connected'), findsNothing);
    expect(find.text('Trying the WARP backup…'), findsOneWidget);
    h.dispose();
  });

  testWidgets('security shows the engine in use', (tester) async {
    final h = Harness(demoApi(state: 'warp'), tab: 2);
    await h.pump(tester);
    expect(find.text('Engine: Mozilla · via WARP backup'), findsOneWidget);
    h.dispose();
  });

  testWidgets('settings: the WARP backup switch, on by default', (
    tester,
  ) async {
    final h = Harness(demoApi(state: 'off'), tab: 4);
    await h.pump(tester);
    final row = find.byKey(const ValueKey('warp-backup'));
    expect(row, findsOneWidget);
    expect(find.text('Backup connection (Cloudflare WARP)'), findsOneWidget);
    expect(
      tester
          .widget<SwitchListTile>(
            find.descendant(of: row, matching: find.byType(SwitchListTile)),
          )
          .value,
      isTrue,
    );
    await tester.tap(row);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle();
    final n = h.api.config['network']! as Map<String, Object?>;
    expect(n['warp_enabled'], isFalse);
    expect(n['warp_only'], isFalse);
    expect(n['warp_always'], isFalse);
    h.dispose();
  });

  testWidgets('settings: no WARP switch to turn on without the engine', (
    tester,
  ) async {
    final api = demoApi(state: 'off')..warpAvailable = false;
    final h = Harness(api, tab: 4);
    await h.pump(tester);
    final tile = tester.widget<SwitchListTile>(
      find.descendant(
        of: find.byKey(const ValueKey('warp-backup')),
        matching: find.byType(SwitchListTile),
      ),
    );
    expect(tile.value, isFalse);
    expect(tile.onChanged, isNull);
    expect(find.text('Not part of this build'), findsOneWidget);
    h.dispose();
  });

  testWidgets('every tab fits a small phone in both languages', (tester) async {
    for (final lang in ['en', 'fa']) {
      final h = Harness(demoApi(state: 'connected'), lang: lang);
      await h.pump(tester, size: const Size(640, 1136), ratio: 2);
      for (var i = 0; i < 5; i++) {
        shell(tester).select(i);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$lang tab $i');
      }
      h.dispose();
      await tester.pumpWidget(const SizedBox());
    }
  });
}
