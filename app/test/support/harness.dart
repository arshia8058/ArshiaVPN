// Builds the app around the in-memory core for widget and screenshot tests.
import 'dart:io';

import 'package:arshia_vpn/app_settings.dart';
import 'package:arshia_vpn/engine/core_controller.dart';
import 'package:arshia_vpn/engine/models.dart';
import 'package:arshia_vpn/monitor/session_history.dart';
import 'package:arshia_vpn/security/protection.dart';
import 'package:arshia_vpn/storage/prefs.dart';
import 'package:arshia_vpn/ui/app.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_api.dart';

/// Mozilla-like locations with cities and measured delays.
final demoLocations = <Map<String, Object?>>[
  {'code': 'REC', 'name': 'Recomended Location', 'recommended': true},
  {
    'code': 'DE',
    'name': 'Germany',
    'city': 'Frankfurt',
    'ping_ms': 24,
    'cities': [
      {'code': 'fra', 'name': 'Frankfurt'},
      {'code': 'ber', 'name': 'Berlin'},
      {'code': 'dus', 'name': 'Dusseldorf'},
    ],
  },
  {
    'code': 'NL',
    'name': 'Netherlands',
    'city': 'Amsterdam',
    'ping_ms': 31,
    'cities': [
      {'code': 'ams', 'name': 'Amsterdam'},
    ],
  },
  {
    'code': 'FR',
    'name': 'France',
    'city': 'Paris',
    'ping_ms': 38,
    'cities': [
      {'code': 'par', 'name': 'Paris'},
      {'code': 'mrs', 'name': 'Marseille'},
    ],
  },
  {
    'code': 'US',
    'name': 'United States',
    'city': 'New York, NY',
    'ping_ms': 142,
    'cities': [
      {'code': 'nyc', 'name': 'New York, NY'},
      {'code': 'dal', 'name': 'Dallas, TX'},
      {'code': 'lax', 'name': 'Los Angeles, CA'},
      {'code': 'sea', 'name': 'Seattle, WA'},
      {'code': 'mia', 'name': 'Miami, FL'},
    ],
  },
  {
    'code': 'JP',
    'name': 'Japan',
    'city': 'Tokyo',
    'ping_ms': 268,
    'cities': [
      {'code': 'tyo', 'name': 'Tokyo'},
      {'code': 'osa', 'name': 'Osaka'},
    ],
  },
  {
    'code': 'SE',
    'name': 'Sweden',
    'city': 'Stockholm',
    'ping_ms': 44,
    'cities': [
      {'code': 'sto', 'name': 'Stockholm'},
      {'code': 'got', 'name': 'Gothenburg'},
    ],
  },
  {
    'code': 'PT',
    'name': 'Portugal',
    'city': 'Lisbon',
    'ping_ms': 61,
    'cities': [
      {'code': 'lis', 'name': 'Lisbon'},
    ],
  },
  {
    'code': 'AU',
    'name': 'Australia',
    'city': 'Sydney',
    'ping_error': 'timeout',
    'cities': [
      {'code': 'syd', 'name': 'Sydney'},
      {'code': 'mel', 'name': 'Melbourne'},
    ],
  },
  {
    'code': 'BR',
    'name': 'Brazil',
    'city': 'Sao Paulo',
    'ping_ms': 310,
    'cities': [
      {'code': 'sao', 'name': 'Sao Paulo'},
    ],
  },
  {
    'code': 'SG',
    'name': 'Singapore',
    'city': 'Singapore',
    'ping_ms': 190,
    'cities': [
      {'code': 'sin', 'name': 'Singapore'},
    ],
  },
];

/// A fake core in one of the app's states.
FakeApi demoApi({required String state, bool accounts = true}) {
  final api = FakeApi()
    ..systemProxySupported = false
    ..hasAccounts = accounts
    ..on = state != 'off'
    ..connectPending = state == 'connecting' || state == 'warp_starting'
    ..warpStarting = state == 'warp_starting'
    ..warpActive = state == 'warp' || state == 'warp_lost'
    ..warpReady = state == 'warp'
    ..locationsJson = demoLocations
    ..location = 'DE'
    ..dns = 'DoH https://1.1.1.1/dns-query, https://8.8.8.8/dns-query'
    ..proxyOverride = {
      'listen': '127.0.0.1:10810',
      'country_code': 'DE',
      'country_name': 'Germany',
      'city_name': 'Frankfurt',
      'transport': 'h3',
    };
  if (state == 'connected' || state == 'warp') {
    api
      ..traffic = {
        'up': 38 * 1024 * 1024,
        'down': 412 * 1024 * 1024,
        'up_rate': 540 * 1024,
        'down_rate': 2300 * 1024,
      }
      ..exit = {
        'ipv4': '185.65.134.12',
        'country_code': 'DE',
        'country_name': 'Germany',
        'city': 'Frankfurt',
      };
  }
  return api;
}

/// Fonts for screenshots: the test renderer draws boxes without them.
Future<void> loadFonts() async {
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final f in files) {
      final bytes = File(f).readAsBytesSync();
      loader.addFont(
        Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)),
      );
    }
    await loader.load();
  }

  await family('Inter', [
    'assets/fonts/Inter/Inter-Regular.ttf',
    'assets/fonts/Inter/Inter-Medium.ttf',
    'assets/fonts/Inter/Inter-SemiBold.ttf',
    'assets/fonts/Inter/Inter-Bold.ttf',
  ]);
  await family('Vazirmatn', [
    'assets/fonts/Vazirmatn-Regular.ttf',
    'assets/fonts/Vazirmatn-Medium.ttf',
    'assets/fonts/Vazirmatn-SemiBold.ttf',
    'assets/fonts/Vazirmatn-Bold.ttf',
  ]);
  for (final dir in [
    '${Platform.environment['FLUTTER_ROOT'] ?? '/tmp/tools/flutter'}/bin/cache/artifacts/material_fonts',
  ]) {
    final icons = File('$dir/MaterialIcons-Regular.otf');
    if (icons.existsSync()) {
      await (FontLoader('MaterialIcons')..addFont(
            Future.value(
              ByteData.view(Uint8List.fromList(icons.readAsBytesSync()).buffer),
            ),
          ))
          .load();
    }
  }
}

/// A running app on [api]: its core polled once, the history and the
/// monitor fed. [minutes] is how long the session has been confirmed.
class Harness {
  Harness(
    this.api, {
    this.lang = 'en',
    this.tab = 0,
    this.minutes = 42,
    this.modeSwitch = false,
  });

  /// Settings' "Mode switch on Home".
  final bool modeSwitch;

  final FakeApi api;
  final String lang;
  final int tab;
  final int minutes;
  late final CoreController core;
  late final UserPrefs prefs;
  late final ConnectionHistory history;

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(1080, 2340),
    double ratio = 2.75,
  }) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = ratio;
    addTearDown(tester.view.reset);
    Protection.fake = ProtectionInfo(
      sdk: 34,
      vpnPermission: true,
      serviceOn: api.on,
      tunnelUp: api.on,
      alwaysOn: api.on ? true : null,
      lockdown: api.on ? true : null,
      ipv6Routed: true,
      dnsServer: '172.19.0.2',
      locationPermission: true,
      network: const NetworkInfo(
        type: 'wifi',
        ssid: 'Home-5G',
        ssidKnown: true,
        validated: true,
      ),
    );
    addTearDown(() => Protection.fake = null);
    core = CoreController(
      () async => api,
      pollInterval: const Duration(hours: 1),
      turnOn: (on) async => api.on = on,
    );
    prefs = UserPrefs()
      ..favorites = ['DE', 'FR', 'PT', 'SE', 'US']
      ..recents = ['NL', 'JP'];
    prefs.recordOutcome('DE', ok: true);
    prefs.recordOutcome('DE', ok: true);
    prefs.recordOutcome('JP', ok: false);
    final now = DateTime.now();
    history = ConnectionHistory.memory([
      HistoryEntry(
        start: now.subtract(const Duration(hours: 5)),
        end: now.subtract(const Duration(hours: 3, minutes: 12)),
        country: 'NL',
        countryName: 'Netherlands',
        city: 'Amsterdam',
        reason: EndReason.user,
        bytesDown: 820 * 1024 * 1024,
        bytesUp: 61 * 1024 * 1024,
      ),
      HistoryEntry(
        start: now.subtract(const Duration(days: 1, hours: 2)),
        end: now.subtract(const Duration(days: 1, hours: 1, minutes: 7)),
        country: 'FR',
        countryName: 'France',
        city: 'Paris',
        reason: EndReason.network,
        bytesDown: 96 * 1024 * 1024,
        bytesUp: 9 * 1024 * 1024,
      ),
    ]);
    final settings = AppSettings()
      ..language = lang
      ..showAppModeSwitch = modeSwitch;
    await tester.pumpWidget(
      VpnApp(
        core: core,
        settings: settings,
        prefs: prefs,
        history: history,
        initialTab: tab,
      ),
    );
    await tester.runAsync(() async {
      await core.refresh(accountsToo: true);
      if (api.on && !api.connectPending) {
        final s = core.status;
        history.observe(
          s,
          connected: true,
          now: now.subtract(Duration(minutes: minutes)),
        );
        history.attach(core);
        history.current!
          ..bytesDown = 412 * 1024 * 1024
          ..bytesUp = 38 * 1024 * 1024;
      }
    });
    await tester.pumpAndSettle();
    // Feed the monitor a short series of the engine's figures.
    final stats = ArshiaScope.of(tester.element(find.byType(AppShell))).stats;
    if (api.on && !api.connectPending) {
      stats.speeds.clear();
      const down = [1.2, 1.6, 1.4, 2.1, 1.8, 2.6, 2.2, 2.9, 2.4, 2.3];
      const up = [0.3, 0.4, 0.35, 0.6, 0.5, 0.55, 0.7, 0.5, 0.6, 0.53];
      for (var i = 0; i < down.length; i++) {
        stats.observe(
          CoreStatus.fromJson({
            'state': {'phase': 'running'},
            'traffic': {
              'up': 1,
              'down': 1,
              'up_rate': (up[i] * 1024 * 1024).round(),
              'down_rate': (down[i] * 1024 * 1024).round(),
            },
          }),
          core.lastTest,
          connected: true,
          now: now.subtract(Duration(seconds: 2 * (down.length - i))),
        );
      }
      stats.observe(core.status, core.lastTest, connected: true, now: now);
    }
    await tester.pumpAndSettle();
  }

  void dispose() => core.dispose();
}
