// The in-memory core and helpers the widget tests share.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:arshia_vpn/engine/core_api.dart';
import 'package:arshia_vpn/engine/models.dart';
import 'package:arshia_vpn/engine/relay_test.dart';

Map<String, Object?> _account(
  String id,
  String status, {
  bool active = false,
}) => {
  'id': id,
  'name': '$id@example.com',
  'email': '$id@example.com',
  'enabled': true,
  'active': active,
  'status': status,
  'usage': {'limit_bytes': 50 << 30, 'remaining_bytes': 30 << 30},
  'used_percent': 40,
};

/// An in-memory core; it never opens a socket.
class FakeApi implements CoreApi {
  String mode = 'set';

  /// False for a phone: no system proxy; the proxy is turned on or off.
  bool systemProxySupported = true;
  bool on = true;

  /// Mozilla's recommended location, as its server list names it.
  bool recommended = false;

  /// Whether connection tests pass (false: no internet).
  bool online = true;

  /// False: no account added yet.
  bool hasAccounts = true;

  /// The phone reported no network (no Wi-Fi, no mobile data).
  bool noNetwork = false;

  /// The failure code of a failed connection test.
  String testErrorCode = '';

  bool connectPending = false;

  /// Why the last connect was given up (`connect_failure`).
  String connectFailure = '';

  /// The status's `upstream_proxy`: its address while it is on.
  String upstreamProxy = '';

  /// The status's `warp`: the WARP backup's engine in this build, whether
  /// the connections to Mozilla go through it, and whether its tunnel works.
  /// `on` follows network.warp_enabled in [config] (on by default).
  bool warpAvailable = true;
  bool warpActive = false;
  bool warpReady = false;
  bool warpStarting = false;
  bool get warpOn {
    final n = config['network'];
    return n is Map<String, Object?> ? n['warp_enabled'] != false : true;
  }

  /// The status's `exit_mismatch`, as the core would send it.
  Map<String, Object?>? exitMismatch;

  /// For the new screens: the status's traffic, exit, proxy and DNS, and
  /// the location list, when set.
  Map<String, Object?>? traffic;
  Map<String, Object?>? exit;
  Map<String, Object?>? proxyOverride;
  List<Map<String, Object?>>? locationsJson;
  String dns = '';

  /// Another program's system proxy in place of the core's (`by`).
  String? systemProxyTakenBy;

  /// Times the app asked for set while set.
  int retakes = 0;

  /// The TUN mode is offered (Windows), and the status's `tun`.
  bool tunSupported = false;
  Map<String, Object?>? tun;

  Map<String, Object?> get _lastTest => {
    'at': DateTime.now().toUtc().toIso8601String(),
    'ok': online,
    if (!online && testErrorCode.isNotEmpty) 'error_code': testErrorCode,
    'http_status': online ? 204 : 0,
    'tunnel_ms': 120,
    'tls_ms': 90,
    'response_ms': 70,
    'total_ms': 280,
  };

  int tests = 0;

  @override
  Future<ConnectionTest> test() async {
    tests++;
    return ConnectionTest.fromJson(_lastTest);
  }

  bool portTaken = false;
  String location = '';
  Map<String, Object?> config = {
    'routing': {'enabled': false, 'region': ''},
  };
  final accountsJson = [
    _account('alice', 'ready', active: true),
    _account('bob', 'reauth_required'),
  ];

  @override
  CoreEndpoint get endpoint =>
      CoreEndpoint(Uri.parse('http://127.0.0.1:9'), 'test');

  @override
  void close() {}

  @override
  Future<Uint8List?> flag(String code) async => null;

  @override
  Future<CoreStatus> status() async => CoreStatus.fromJson({
    'state': portTaken
        ? {
            'phase': 'error',
            'message': 'listen tcp 127.0.0.1:10810: bind: address in use',
            'code': 'proxy_port_in_use',
            'address': '127.0.0.1:10810',
          }
        : on
        ? {'phase': 'running', 'message': ''}
        : {'phase': 'off', 'message': 'Proxy off'},
    'system_proxy': systemProxySupported || tunSupported ? mode : 'clear',
    'system_proxy_supported': systemProxySupported,
    'selection': location,
    if (connectPending) 'connect_pending': true,
    if (connectFailure.isNotEmpty) 'connect_failure': connectFailure,
    if (exitMismatch != null) 'exit_mismatch': exitMismatch,
    if (systemProxyTakenBy != null)
      'system_proxy_taken': {'by': systemProxyTakenBy},
    if (tunSupported) 'tun_supported': true,
    if (tunSupported && tun != null) 'tun': tun,
    if (update != null) 'update': update,
    if (noNetwork) 'no_network': true,
    if (upstreamProxy.isNotEmpty) 'upstream_proxy': upstreamProxy,
    'warp': {
      'available': warpAvailable,
      'only': false,
      'on': warpAvailable && warpOn,
      'active': warpActive,
      'ready': warpReady,
      if (warpStarting) 'starting': true,
      'ways': ['sni', 'fragment', 'fragment-fine'],
      'sni_names': ['www.cloudflare.com', 'chatgpt.com'],
      'sni': 'www.cloudflare.com',
    },
    if (traffic != null) 'traffic': traffic,
    if (dns.isNotEmpty) 'dns': dns,
    if (exit != null) 'exit': exit,
    'proxy':
        proxyOverride ??
        (recommended
            ? {
                'listen': '127.0.0.1:10810',
                'country_code': 'REC',
                'country_name': 'Recomended Location',
                'city_name': 'Recomended Location',
                'selection_source': 'recommended_location',
              }
            : {
                'listen': '127.0.0.1:10810',
                'country_code': 'NL',
                'country_name': 'Netherlands',
                'city_name': 'Amsterdam',
                'transport': 'HTTP/3',
              }),
    if (recommended && exit == null)
      'exit': {'ipv4': '192.0.2.7', 'country_code': 'BE', 'city': 'Brussels'},
    'active_account': accountsJson.first,
    'last_test': _lastTest,
    if (!systemProxySupported)
      'notices': [
        {
          'kind': 'port',
          'detail': '5228',
          'count': 2,
          'hosts': ['mtalk.test'],
        },
      ],
    'accounts': hasAccounts
        ? {'total': 2, 'ready': 1, 'reauth_required': 1}
        : {'total': 0},
    'switch_threshold_percent': 90,
    'version': '9.9',
  });

  @override
  Future<AccountList> accounts() async => AccountList.fromJson({
    'accounts': hasAccounts ? accountsJson : const [],
    'switch_threshold_percent': 90,
  });

  @override
  Future<void> setSystemProxy(String mode) async {
    if (mode == 'set' && this.mode == 'set') {
      retakes++;
      systemProxyTakenBy = null;
    }
    this.mode = mode;
  }

  @override
  Future<void> setPower(bool on) async => this.on = on;

  /// The status's `update` (the Windows app's own update), and what the app
  /// asked of it.
  Map<String, Object?>? update;
  final downloads = <String>[];
  final downloadSources = <Map<String, Object?>?>[];
  final installs = <(String, List<String>)>[];

  @override
  Future<void> downloadUpdate(
    String version, {
    Map<String, Object?>? source,
  }) async {
    downloads.add(version);
    downloadSources.add(source);
    update = {
      'state': 'downloading',
      'version': version,
      'done': 30,
      'total': 100,
    };
  }

  @override
  Future<void> installUpdate(String version, int pid, List<String> args) async {
    installs.add((version, args));
    update = {'state': 'installing', 'version': version};
  }

  @override
  Future<RoutingInfo> routing() async => RoutingInfo.fromJson({
    'enabled':
        config['routing'] is Map &&
        (config['routing'] as Map)['enabled'] == true,
    'region_rules': ['geosite:ir', 'geoip:ir', 'geoip:private'],
  });

  @override
  Future<LocationList> locations() async => LocationList.fromJson({
    'locations':
        locationsJson ??
        [
          {
            'code': 'NL',
            'name': 'Netherlands',
            'city': 'Amsterdam',
            'recommended': true,
            'ping_ms': 180,
          },
          {
            'code': 'DE',
            'name': 'Germany',
            'city': 'Frankfurt',
            'ping_ms': 650,
          },
          // Marked locked in Mozilla's list; listed like any other.
          {
            'code': 'JP',
            'name': 'Japan',
            'locked': true,
            'ping_error': 'timeout',
          },
        ],
  });

  @override
  Future<void> setLocation(String country) async => location = country;

  /// The data usage was reset.
  bool usageReset = false;

  @override
  Future<DataUsage> resetUsage() async {
    usageReset = true;
    return usage();
  }

  @override
  Future<DataUsage> usage() async {
    if (usageReset) return DataUsage.fromJson({'days': []});
    String day(int ago) => DateTime.now()
        .subtract(Duration(days: ago))
        .toIso8601String()
        .substring(0, 10);
    return DataUsage.fromJson({
      'days': [
        {
          'date': day(0),
          'vpn': {'up': 2 * 1024 * 1024, 'down': 300 * 1024 * 1024},
          'direct': {'up': 1024, 'down': 5 * 1024 * 1024},
        },
        {
          'date': day(3),
          'vpn': {'up': 0, 'down': 1024 * 1024 * 1024},
          'direct': {'up': 0, 'down': 0},
        },
        // Twelve days in all: two pages.
        for (var ago = 4; ago < 14; ago++)
          {
            'date': day(ago),
            'vpn': {'up': 0, 'down': 7 * 1024},
            'direct': {'up': 0, 'down': 0},
          },
      ],
    });
  }

  /// Delay measurements asked for.
  int pings = 0;

  /// When set, a delay test sends what this sends, as it sends it.
  StreamController<PingEvent>? liveEvents;

  @override
  Stream<PingEvent> pingLocationsLive(
    List<String> codes, {
    bool fresh = false,
  }) async* {
    pings++;
    if (liveEvents case final live?) {
      yield* live.stream;
      return;
    }
    final list = await locations();
    yield PingEvent.fromJson({
      'type': 'start',
      'codes': [for (final l in list.locations) l.code],
    });
    for (final l in list.locations) {
      yield PingEvent.fromJson({
        'type': 'location',
        'location': {
          'code': l.code,
          'name': l.name,
          'ping_ms': l.pingMs,
          'error': l.pingError,
        },
      });
    }
    yield PingEvent.fromJson({
      'type': 'result',
      'result': {
        'locations': [
          for (final l in list.locations)
            {
              'code': l.code,
              'name': l.name,
              'city': l.city,
              'recommended': l.recommended,
              'ping_ms': l.pingMs,
              'error': l.pingError,
            },
        ],
        'pinged_at': '2026-11-25T12:00:00Z',
      },
    });
  }

  /// The proxy's connections, in the order they started; clearing keeps
  /// the open ones, as the core does.
  List<Map<String, Object?>> conns = [
    {
      'id': 1,
      'start': '2026-10-26T10:00:01Z',
      'end': '2026-10-26T10:00:01Z',
      'inbound': 'http',
      'target': 'mail.example.com:993',
      'network': 'tcp',
      'route': 'port',
    },
    {
      'id': 2,
      'start': '2026-10-26T10:00:03Z',
      'end': '2026-10-26T10:00:04Z',
      'inbound': 'socks5',
      'target': 'example.ir:443',
      'network': 'tcp',
      'route': 'direct',
    },
    {
      'id': 3,
      'start': '2026-10-26T10:00:05Z',
      'inbound': 'tun',
      'target': 'web.telegram.org:443',
      'network': 'tcp',
      'route': 'vpn',
      'transport': 'h2',
      'up': 2048,
      'down': 1048576,
    },
  ];

  @override
  Future<List<ProxyConnection>> connections() async => [
    for (final c in conns) ProxyConnection.fromJson(c),
  ];

  @override
  Future<List<ProxyConnection>> clearConnections() async {
    conns = [
      for (final c in conns)
        if (c['end'] == null) c,
    ];
    return connections();
  }

  @override
  Future<List<LogEntry>> logs(int after) async => after > 0
      ? const []
      : [
          LogEntry.fromJson({
            'id': 1,
            'level': 'INFO',
            'message': 'proxy started',
          }),
          LogEntry.fromJson({
            'id': 2,
            'level': 'WARN',
            'message': 'renewal slow',
          }),
        ];

  @override
  Future<Map<String, Object?>> settings() async =>
      jsonDecode(jsonEncode(config)) as Map<String, Object?>;

  @override
  Future<void> saveSettings(Map<String, Object?> config) async =>
      this.config = config;

  /// Times the settings were reset, and the config it went back to.
  int resets = 0;

  @override
  Future<void> resetSettings() async {
    resets++;
    config = {
      'routing': {'enabled': false, 'region': ''},
    };
  }

  @override
  Future<void> resetConnectionSettings() => resetSettings();

  String? relayTestAddress;
  Stream<RelayTestEvent> relayEvents = const Stream.empty();

  @override
  Stream<RelayTestEvent> testRelay(String url) {
    relayTestAddress = url;
    return relayEvents;
  }

  /// The programs running on the computer (GET /api/tun/programs).
  List<Map<String, Object?>> running = [];

  @override
  Future<List<RunningProgram>> runningPrograms() async => [
    for (final p in running) RunningProgram.fromJson(p),
  ];

  /// The email of the last sign-in started.
  String signInEmail = '';

  /// What a started sign-in answers; otherwise it is working, as the
  /// core's is, and the next read finds the password accepted and an email
  /// code asked for.
  Map<String, Object?>? signInOutcome;

  /// Overrides the usual email-code step when the sign-in is polled.
  Map<String, Object?>? signInProgress;

  @override
  Future<SignInState> startSignIn(String email, String password) async {
    signInEmail = email;
    return SignInState.fromJson({
      'id': 's1',
      'email': email,
      'step': SignInStep.working,
      ...?signInOutcome,
    });
  }

  @override
  Future<SignInState> signInState(String id) async => SignInState.fromJson({
    'id': id,
    'email': signInEmail,
    'step': SignInStep.needEmailCode,
    'password_accepted': true,
    ...?signInProgress,
  });

  @override
  Future<void> cancelSignIn(String id) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// No endless animations (the connected button breathes), as with
/// Windows' animation effects off.
void stillMotion(WidgetTester tester) {
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

/// A button, of any kind, showing [text]; not the same words elsewhere.
Finder button(String text) => find.ancestor(
  of: find.text(text),
  matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
);
