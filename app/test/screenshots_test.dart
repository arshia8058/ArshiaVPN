// Renders every screen in English and Persian on a small and a large phone
// into docs/screenshots/v2/. Run on purpose only (the pictures depend on
// the machine's font rendering, so CI does not compare them):
//
//   ARSHIA_SHOTS=1 flutter test test/screenshots_test.dart --update-goldens
@Tags(['screenshots'])
library;

import 'dart:io';

import 'package:arshia_vpn/ui/app.dart';
import 'package:arshia_vpn/ui/app_usage_page.dart';
import 'package:arshia_vpn/ui/split_tunnel_page.dart';
import 'package:arshia_vpn/engine/android_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_app_usage.dart';
import 'support/harness.dart';

final _on = Platform.environment['ARSHIA_SHOTS'] == '1';

class _Apps implements AppRoutingSource {
  @override
  Future<bool> enabled() async => true;
  @override
  Future<AppRouting> routing() async => AppRouting(
    onlyChosen: false,
    bypass: {'com.bank.app', 'com.maps.local'},
    only: {},
    suggested: {'com.bank.app'},
  );
  @override
  Future<List<InstalledApp>> apps() async => const [
    InstalledApp('com.bank.app', 'Bank'),
    InstalledApp('com.maps.local', 'Local Maps'),
    InstalledApp('org.mozilla.firefox', 'Firefox'),
    InstalledApp('com.chat.messenger', 'Messenger'),
  ];
  @override
  Future<Uint8List?> icon(String package) async => null;
  @override
  Future<void> save(bool enabled, AppRouting routing) async {}
}

void main() {
  setUpAll(loadFonts);
  const sizes = {
    'small': (Size(720, 1280), 2.0),
    'large': (Size(1440, 3120), 3.5),
  };
  for (final lang in ['en', 'fa']) {
    for (final entry in sizes.entries) {
      final name = entry.key;
      final (size, ratio) = entry.value;
      String out(String screen) =>
          '../../docs/screenshots/v2/${screen}_${lang}_$name.png';

      Future<Harness> open(
        WidgetTester tester,
        String state, {
        int tab = 0,
      }) async {
        final h = Harness(
          demoApi(state: state),
          lang: lang,
          tab: tab,
        );
        await h.pump(tester, size: size, ratio: ratio);
        return h;
      }

      Future<void> shot(WidgetTester tester, String screen) =>
          expectLater(find.byType(VpnApp), matchesGoldenFile(out(screen)));

      for (final state in ['off', 'connecting', 'connected', 'warp']) {
        testWidgets('home $state $lang $name', (tester) async {
          final h = await open(tester, state);
          await shot(tester, 'home_$state');
          h.dispose();
        }, skip: !_on);
      }

      testWidgets('security warp $lang $name', (tester) async {
        final h = await open(tester, 'warp', tab: 2);
        await shot(tester, 'security_warp');
        h.dispose();
      }, skip: !_on);

      testWidgets('tabs $lang $name', (tester) async {
        final h = await open(tester, 'connected', tab: 1);
        await tester.pumpAndSettle();
        await shot(tester, 'servers_list');
        await tester.tap(find.text(lang == 'fa' ? 'نقشه' : 'Map'));
        await tester.pumpAndSettle();
        await shot(tester, 'servers_map');
        await tester.tap(find.text(lang == 'fa' ? 'آلمان' : 'Germany').first);
        await tester.pumpAndSettle();
        await shot(tester, 'servers_location_sheet');
        Navigator.of(tester.element(find.byType(AppShell, skipOffstage: false)))
            .pop();
        await tester.pumpAndSettle();
        final shell = tester.state<AppShellState>(find.byType(AppShell));
        for (final (i, screen) in [
          (2, 'security'),
          (3, 'statistics'),
          (4, 'settings'),
        ]) {
          shell.select(i);
          await tester.pumpAndSettle();
          await shot(tester, screen);
        }
        h.dispose();
      }, skip: !_on);

      for (final access in [true, false]) {
        testWidgets('app usage ${access ? 'data' : 'access'} $lang $name', (
          tester,
        ) async {
          AppUsagePage.source = FakeAppUsage(access: access);
          addTearDown(
            () => AppUsagePage.source = const AndroidAppUsageSource(),
          );
          final h = await open(tester, 'connected', tab: 3);
          await tester.scrollUntilVisible(
            find.text(lang == 'fa' ? 'همه' : 'See all'),
            150,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.tap(find.byKey(const ValueKey('per-app-usage')));
          await tester.pumpAndSettle();
          await shot(tester, access ? 'app_usage' : 'app_usage_access');
          h.dispose();
        }, skip: !_on);
      }

      testWidgets('pages $lang $name', (tester) async {
        SplitTunnelPage.source = _Apps();
        addTearDown(
          () => SplitTunnelPage.source = const AndroidAppRoutingSource(),
        );
        final h = await open(tester, 'connected', tab: 4);
        final settingsText = lang == 'fa'
            ? [
                'تونل‌زنی تفکیکی',
                'خودکارسازی',
                'تنظیمات پیشرفته موتور',
                'درباره ArshiaVPN',
              ]
            : [
                'Split tunneling',
                'Automation',
                'Advanced engine settings',
                'About ArshiaVPN',
              ];
        final names = ['split_tunneling', 'automation', 'advanced', 'about'];
        for (var i = 0; i < names.length; i++) {
          await tester.scrollUntilVisible(
            find.text(settingsText[i]).last,
            120,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.ensureVisible(find.text(settingsText[i]).last);
          await tester.pumpAndSettle();
          await tester.tap(find.text(settingsText[i]).last);
          await tester.pumpAndSettle();
          await shot(tester, names[i]);
          Navigator.of(
            tester.element(find.byType(AppShell, skipOffstage: false)),
          ).pop();
          await tester.pumpAndSettle();
        }
        await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(lang == 'fa' ? 'حساب فایرفاکس' : 'Firefox Account').first,
        );
        await tester.pumpAndSettle();
        await shot(tester, 'account');
        Navigator.of(tester.element(find.byType(AppShell, skipOffstage: false)))
            .pop();
        await tester.pumpAndSettle();
        final shell = tester.state<AppShellState>(find.byType(AppShell));
        shell.select(3);
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text(lang == 'fa' ? 'همه' : 'See all'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text(lang == 'fa' ? 'همه' : 'See all'));
        await tester.pumpAndSettle();
        await shot(tester, 'history');
        h.dispose();
      }, skip: !_on);
    }
  }
}
