// The announcement card on Home, the advanced WARP settings, the WARP
// routing switches, the relay and anti-filter switches, and the full
// settings reset.
import 'package:arshia_vpn/app_settings.dart';
import 'package:arshia_vpn/engine/announcements.dart';
import 'package:arshia_vpn/engine/core_controller.dart';
import 'package:arshia_vpn/ui/app.dart';
import 'package:arshia_vpn/ui/settings_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_api.dart';
import '../support/harness.dart';

Future<CoreController> pumpSection(
  WidgetTester tester,
  FakeApi api,
  SettingsSection section,
) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final core = CoreController(
    () async => api,
    pollInterval: const Duration(hours: 1),
    turnOn: (on) async => api.on = on,
  );
  await tester.runAsync(() => core.refresh(accountsToo: true));
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      supportedLocales: VpnApp.supportedLocales,
      localizationsDelegates: VpnApp.localizationsDelegates,
      home: Scaffold(
        body: SettingsPage(
          core: core,
          settings: AppSettings()..language = 'en',
          section: section,
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return core;
}

void main() {
  tearDown(Announcements.resetForTest);

  testWidgets('an announcement shows on Home and dismisses', (tester) async {
    Announcements.fetcherForTest = () async => parseAnnouncements([
      {
        'id': 'notice',
        'enabled': true,
        'type': 'warning',
        'title': {'en': 'Service notice'},
        'message': {'en': 'A service message.'},
        'display': {'mode': 'until_acknowledged'},
        'dismissible': true,
      },
    ]);
    Announcements.start(AppSettings()..language = 'en');
    final h = Harness(demoApi(state: 'off'));
    await h.pump(tester, size: const Size(720, 1520), ratio: 2);
    expect(find.text('Service notice'), findsOneWidget);
    expect(find.text('A service message.'), findsOneWidget);
    await tester.tap(find.byTooltip('Dismiss'));
    await tester.pumpAndSettle();
    expect(find.text('Service notice'), findsNothing);
    h.dispose();
  });

  testWidgets('advanced WARP settings show and save a choice', (tester) async {
    final api = FakeApi()
      ..config = {
        'network': {'warp_enabled': true, 'warp_scan': 'balanced'},
        'routing': {'enabled': false, 'region': ''},
      };
    final core = await pumpSection(tester, api, SettingsSection.warp);
    expect(find.text('WARP settings'), findsOneWidget);
    expect(find.text('SNI'), findsOneWidget);
    expect(find.text('Endpoint'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Scan mode'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Scan mode'), findsOneWidget);
    expect(find.text('Balanced'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('MTU'), 200, scrollable: find.byType(Scrollable).first);
    expect(find.text('MTU'), findsOneWidget);
    core.dispose();
  });

  testWidgets('WARP routing switches save the services', (tester) async {
    final api = FakeApi()
      ..config = {
        'routing': {
          'enabled': true,
          'region': 'ir',
          'warp_services': ['youtube'],
          'warp_other_ports': true,
        },
      };
    final core = await pumpSection(tester, api, SettingsSection.routing);
    await tester.scrollUntilVisible(find.text('Apps through WARP'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Telegram'), findsOneWidget);
    expect(find.text('YouTube'), findsOneWidget);
    await tester.ensureVisible(find.text('Telegram'));
    await tester.pump();
    final telegram = find.ancestor(
      of: find.text('Telegram'),
      matching: find.byType(Row),
    );
    await tester.tap(
      find.descendant(of: telegram, matching: find.byType(Switch)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final routing = api.config['routing'] as Map<String, Object?>;
    expect(routing['warp_services'], ['telegram', 'youtube']);
    await tester.pump(const Duration(seconds: 3));
    core.dispose();
  });

  testWidgets('reset settings asks, then resets', (tester) async {
    final api = FakeApi()
      ..config = {
        'network': {'warp_sni': 'chatgpt.com'},
        'routing': {'enabled': true, 'region': 'ir'},
      };
    final core = await pumpSection(tester, api, SettingsSection.connection);
    await tester.scrollUntilVisible(find.text('Reset settings'), 300, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('Reset settings'));
    await tester.pumpAndSettle();
    expect(
      find.text('Are you sure you want to go back to the default settings?'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Reset'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(api.resets, 1);
    expect(find.text('Settings reset'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    core.dispose();
  });

  testWidgets(
    'relay switches: shared off by default, alternate addresses on',
    (tester) async {
      // Neither field in the config: the shared relay is off, the
      // alternate addresses are on.
      final api = FakeApi()..config = {'network': <String, Object?>{}};
      final core = await pumpSection(tester, api, SettingsSection.relay);
      expect(
        tester
            .widget<Switch>(find.byKey(const ValueKey('shared-relay')))
            .value,
        isFalse,
      );
      expect(
        find.textContaining('No shared relay is provided'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('Alternate server addresses'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final evasion = find.byKey(const ValueKey('evasion-addresses'));
      expect(tester.widget<Switch>(evasion).value, isTrue);
      await tester.ensureVisible(evasion);
      await tester.pump();
      await tester.tap(evasion);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final network = api.config['network'] as Map<String, Object?>;
      expect(network['evasion_addresses_enabled'], isFalse);
      expect(tester.widget<Switch>(evasion).value, isFalse);
      await tester.pump(const Duration(seconds: 3));
      core.dispose();
    },
  );

  testWidgets(
    'WARP backup and operator tactics are on when the fields are absent',
    (tester) async {
      final api = FakeApi()..config = {'network': <String, Object?>{}};
      final core = await pumpSection(tester, api, SettingsSection.warp);
      // warp_enabled absent: the backup shows Automatic, not Off.
      final mode = find.ancestor(
        of: find.text('WARP mode'),
        matching: find.byType(Row),
      );
      expect(
        find.descendant(of: mode, matching: find.text('Automatic')),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('Operator gateway tactics'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final tactics = find.byKey(const ValueKey('warp-operator-tactics'));
      expect(tester.widget<Switch>(tactics).value, isTrue);
      await tester.ensureVisible(tactics);
      await tester.pump();
      await tester.tap(tactics);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      final network = api.config['network'] as Map<String, Object?>;
      expect(network['warp_operator_tactics_enabled'], isFalse);
      expect(tester.widget<Switch>(tactics).value, isFalse);
      await tester.pump(const Duration(seconds: 3));
      core.dispose();
    },
  );

  testWidgets('without the WARP engine its advanced fields are off', (
    tester,
  ) async {
    final api = FakeApi()
      ..warpAvailable = false
      ..config = {'network': <String, Object?>{}};
    final core = await pumpSection(tester, api, SettingsSection.warp);
    await tester.scrollUntilVisible(
      find.text('Operator gateway tactics'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    final tactics = tester.widget<Switch>(
      find.byKey(const ValueKey('warp-operator-tactics')),
    );
    expect(tactics.onChanged, isNull);
    await tester.scrollUntilVisible(
      find.text('SNI'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    final sni = find.ancestor(
      of: find.text('SNI'),
      matching: find.byType(TextField),
    );
    expect(tester.widget<TextField>(sni).enabled, isFalse);
    core.dispose();
  });

  testWidgets('Apps through WARP: none chosen when the list is absent', (
    tester,
  ) async {
    final api = FakeApi()
      ..config = {
        'routing': {'enabled': true, 'region': 'ir'},
      };
    final core = await pumpSection(tester, api, SettingsSection.routing);
    await tester.scrollUntilVisible(
      find.text('Apps through WARP'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    for (final service in ['Telegram', 'Instagram', 'WhatsApp', 'YouTube']) {
      await tester.ensureVisible(find.text(service));
      await tester.pump();
      final row = find.ancestor(
        of: find.text(service),
        matching: find.byType(Row),
      );
      expect(
        tester
            .widget<Switch>(
              find.descendant(of: row, matching: find.byType(Switch)),
            )
            .value,
        isFalse,
        reason: service,
      );
    }
    core.dispose();
  });
}
