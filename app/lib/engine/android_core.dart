import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../app_settings.dart';
import 'core_api.dart';

/// An app installed on the phone.
@immutable
class InstalledApp {
  const InstalledApp(this.package, this.label, {this.launcher = true});

  final String package;
  final String label;

  /// It has a launcher icon; the others are mostly the system's.
  final bool launcher;
}

/// Which apps use the VPN (CoreService.kt), in v2rayN's words: bypass the
/// selected apps ([bypass]), or proxy only the selected apps ([only]).
class AppRouting {
  AppRouting({
    required this.onlyChosen,
    required this.bypass,
    required this.only,
    required this.suggested,
    Set<String>? declined,
    Set<String>? missing,
  }) : declined = declined ?? {},
       missing = missing ?? {};

  /// Proxy selected apps; otherwise bypass them.
  bool onlyChosen;

  /// Bypass selected apps: these connect directly.
  final Set<String> bypass;

  /// Proxy selected apps: only these use the VPN.
  final Set<String> only;

  /// The routing region's apps (from the core), suggested for bypassing:
  /// the installed ones are checked by themselves (CoreService.suggest),
  /// unless the user unchecked them ([declined]).
  final Set<String> suggested;

  /// The suggested apps the user unchecked: never checked again by
  /// themselves, only by the user or "Suggested apps".
  final Set<String> declined;

  /// Chosen but not on the phone (uninstalled since): kept in the sets
  /// for a reinstall, but not counted or shown.
  final Set<String> missing;

  Set<String> get _chosen => onlyChosen ? only : bypass;

  /// The number of chosen apps that are on the phone.
  int get chosenCount => _chosen.difference(missing).length;

  /// How many apps on the phone connect directly, around the VPN.
  int get bypassCount => bypass.difference(missing).length;

  List<String> get chosenPackages => _chosen.toList()..sort();

  /// Whether [package] is checked in the current mode.
  bool checked(String package) => _chosen.contains(package);

  void toggle(String package, bool on) {
    on ? _chosen.add(package) : _chosen.remove(package);
    if (!onlyChosen && suggested.contains(package)) {
      on ? declined.remove(package) : declined.add(package);
    }
  }

  void importPackages(Set<String> packages, {required bool merge}) {
    if (!merge) {
      for (final package in _chosen.difference(packages)) {
        toggle(package, false);
      }
    }
    for (final package in packages) {
      toggle(package, true);
    }
  }

  /// Checks the suggested apps that are installed, also those unchecked
  /// before; returns how many were not checked yet.
  int checkSuggested(Iterable<String> installed) {
    final mine = installed.where(suggested.contains).toSet();
    declined.removeAll(mine);
    final add = mine..removeAll(bypass);
    bypass.addAll(add);
    return add.length;
  }

  /// A key that changes with the choice, to know whether to apply it.
  String get key => [
    onlyChosen,
    ...[bypass, only].map((s) => (s.toList()..sort()).join(',')),
  ].join('|');
}

/// Why the VPN service last went off (CoreService.kt, STOP_*), as Android's
/// side knows it: kept until the next start, so Home can say it after the
/// retries are spent, instead of a reason that a retry cleared.
enum ServiceStop {
  /// The user turned it off (the app, the tile, the widget, the notification).
  user,

  /// Android ended the service while it was on.
  system,

  /// Another VPN took over, or the user ended it in Android's settings.
  revoked,

  /// Android refused the foreground service (a background start, Android 12+).
  fgsRefused,

  /// The core did not start.
  startFailed,

  /// The VPN permission is missing (revoked since).
  noPermission,

  /// The VPN interface could not be set up.
  tunnelFailed,

  /// The VPN's tunnel ended by itself.
  tunnelEnded,

  /// The core stopped by itself.
  coreStopped,

  /// The core stopped answering and restarting it did not help.
  coreHung,

  /// The core gave the connect up, and reconnecting is off.
  connectFailed,

  /// The retries were spent: another server may work.
  gaveUp,

  /// A reason this version does not know.
  other;

  static ServiceStop? parse(String? code) => switch (code) {
    null || '' => null,
    'user' => user,
    'system' => system,
    'revoked' => revoked,
    'fgs_refused' => fgsRefused,
    'start_failed' => startFailed,
    'no_permission' => noPermission,
    'tunnel_failed' => tunnelFailed,
    'tunnel_ended' => tunnelEnded,
    'core_stopped' => coreStopped,
    'core_hung' => coreHung,
    'connect_failed' => connectFailed,
    'gave_up' => gaveUp,
    _ => other,
  };

  /// Not the user's doing: worth showing on Home while the VPN is off.
  bool get unexpected => this != user;
}

/// The VPN service's own state (CoreService.serviceState): whether it runs,
/// whether the core confirmed the tunnel (never assumed), why it last went
/// off, and the reconnects spent.
@immutable
class ServiceState {
  const ServiceState({
    required this.on,
    required this.connected,
    this.stop,
    this.stopDetail = '',
    this.stoppedAt,
    this.reconnectAttempt = 0,
    this.reconnectMax = 0,
    this.waitingForNetwork = false,
  });

  factory ServiceState.fromMap(Map<Object?, Object?> m) {
    int number(Object? v) => v is num ? v.toInt() : 0;
    final at = number(m['stop_at']);
    final on = m['on'] == true;
    return ServiceState(
      on: on,
      // Connected only as the core confirmed it, and only while on.
      connected: on && m['connected'] == true,
      stop: ServiceStop.parse(m['stop_reason'] as String?),
      stopDetail: (m['stop_detail'] as String?) ?? '',
      stoppedAt: at > 0 ? DateTime.fromMillisecondsSinceEpoch(at) : null,
      reconnectAttempt: number(m['reconnect_attempt']),
      reconnectMax: number(m['reconnect_max']),
      waitingForNetwork: m['waiting_for_network'] == true,
    );
  }

  final bool on;
  final bool connected;

  /// Why it last went off; null when it was started since, or never stopped.
  final ServiceStop? stop;
  final String stopDetail;
  final DateTime? stoppedAt;

  /// Reconnects tried since the connection last worked, of [reconnectMax].
  final int reconnectAttempt;
  final int reconnectMax;

  /// The connect was given up with no network; the network coming back
  /// tries again.
  final bool waitingForNetwork;

  /// Off, for a reason that was not the user's: Home may say why.
  bool get stoppedUnexpectedly => !on && (stop?.unexpected ?? false);

  /// Reconnecting now, as "2 of 8".
  bool get reconnecting => on && !connected && reconnectAttempt > 0;
}

/// The user did not allow the app to set up a VPN.
class VpnNotAllowed implements Exception {
  const VpnNotAllowed();
}

/// The core on Android: it runs in this app's process. It starts with the
/// proxy off while the UI is open, so settings and accounts work; turned
/// on, a foreground service (android/.../CoreService.kt) keeps it running
/// for other apps while the UI is closed. The UI talks to it through the
/// same HTTP API.
class AndroidCore {
  static const _channel = MethodChannel('app/android');

  /// A Quick Settings long-press returns the existing UI to Home.
  static final homeRequests = ValueNotifier<int>(0);

  /// The auto-connect notification asks the app to connect.
  static final connectRequests = ValueNotifier<int>(0);

  static void listenForHomeRequests() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'openHome') homeRequests.value++;
      if (call.method == 'connect') connectRequests.value++;
    });
  }

  /// The intent that opened the app, such as the auto-connect notification's.
  static Future<String?> launchAction() async {
    try {
      return await _channel.invokeMethod<String>('launchAction');
    } on Exception {
      return null;
    }
  }

  /// The core's data folder inside the app's private storage.
  static Future<String> dataDir() async =>
      await _channel.invokeMethod<String>('dataDir') ?? '';

  /// Only a new installation asks Android for country codes. It does not
  /// read persistent identifiers, change the language, or modify saved routing.
  static Future<void> prepareFirstRunRouting(
    AppSettings settings, {
    String? systemCountry,
  }) async {
    if (!settings.firstRun) return;
    Map<String, String>? countries;
    try {
      countries = await _channel
          .invokeMapMethod<String, String>('routingCountries')
          .timeout(const Duration(seconds: 2));
    } on Exception {
      // No telephony, an unavailable platform service, or a failed call:
      // the system country still supplies a language-independent fallback.
    }
    settings.firstRunRegion = AppSettings.regionForCountries([
      countries?['network_country'],
      countries?['sim_country'],
      systemCountry,
    ]);
  }

  AndroidCore(this._dataDir);

  final String _dataDir;

  /// Opens a client of the core, starting the core (off) when it does not
  /// run; it throws [CoreUnavailable] until the core answers.
  Future<CoreApi> connect() async {
    if (await _channel.invokeMethod<bool>('isRunning') != true) {
      final error = await _channel.invokeMethod<String>('startCore');
      if (error != null) throw CoreUnavailable(CoreProblem.exited, error);
      throw const CoreUnavailable(CoreProblem.starting);
    }
    final listen = await _channel.invokeMethod<String>('dashboardAddress');
    if (listen == null || listen.isEmpty) {
      throw const CoreUnavailable(CoreProblem.starting);
    }
    final api = CoreApi(await CoreLocator.locate(_dataDir, listen: listen));
    try {
      await api.status();
      return api;
    } on Exception {
      api.close();
      rethrow;
    }
  }

  /// Turns the VPN on (asking the user for the VPN permission the first
  /// time) or off. It throws [VpnNotAllowed] when the user refuses.
  static Future<void> setOn(bool on) async {
    try {
      await _channel.invokeMethod<void>('setOn', {'on': on});
    } on PlatformException catch (e) {
      if (e.code == 'vpn_denied') throw const VpnNotAllowed();
      throw CoreApiException(0, e.message ?? e.code);
    }
  }

  /// The VPN service's state, with why it last went off; null when Android
  /// could not be asked.
  static Future<ServiceState?> serviceState() async {
    try {
      final m = await _channel.invokeMapMethod<Object?, Object?>(
        'serviceState',
      );
      return m == null ? null : ServiceState.fromMap(m);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Sets a running VPN's interface up again with the current settings
  /// (tun.mtu after a save, which the service also notices by itself).
  static Future<void> applyTunnelSettings() async {
    try {
      await _channel.invokeMethod<void>('applyTunnelSettings');
    } on PlatformException {
      // The VPN is off: the next connect takes the settings.
    }
  }

  /// The connection mode: 'vpn' (every app on the phone) or 'proxy' (only
  /// apps set up to use the local proxy). Read at start ([loadMode]).
  static final mode = ValueNotifier<String>('vpn');

  /// The routing sub-mode on Android: 'all' (all apps) or 'selected' (bypass/only apps).
  static final appRoutingMode = ValueNotifier<String>('all');

  /// The count of selected apps in app routing.
  static final selectedAppsCount = ValueNotifier<int>(0);

  /// How many apps connect directly, around the VPN (the bypass set,
  /// whichever way the routing is set).
  static final bypassAppsCount = ValueNotifier<int>(0);

  /// Whether per-app routing is enabled (selected apps vs all apps).
  static Future<bool> routingEnabled() async =>
      await _channel.invokeMethod<bool>('routingEnabled') ?? false;

  /// Sets whether per-app routing is enabled.
  static Future<void> setRoutingEnabled(bool on) async =>
      await _channel.invokeMethod<void>('setRoutingEnabled', {'on': on});

  static Future<void> loadMode() async {
    mode.value = await _channel.invokeMethod<String>('connectionMode') ?? 'vpn';
    showSpeed.value = await _channel.invokeMethod<bool>('showSpeed') ?? false;
    isTv = await _channel.invokeMethod<bool>('isTv') ?? false;
    try {
      final enabled = await routingEnabled();
      final r = await appRouting();
      appRoutingMode.value = enabled ? 'selected' : 'all';
      selectedAppsCount.value = r.chosenCount;
      bypassAppsCount.value = r.bypassCount;
    } catch (_) {}
  }

  /// Whether this is a TV, worked with a remote: the home page then says
  /// "press" rather than "tap". Read at start ([loadMode]).
  static bool isTv = false;

  /// Whether the notification shows the speed (CoreService.kt reads it).
  static final showSpeed = ValueNotifier<bool>(false);

  static Future<void> setShowSpeed(bool on) async {
    await _channel.invokeMethod<void>('setShowSpeed', {'on': on});
    showSpeed.value = on;
  }

  /// Keeps the mode; a running proxy switches at once. Switching to the
  /// VPN the first time turns it off and on again, so Android asks for the
  /// VPN permission; it throws [VpnNotAllowed] when the user refuses.
  static Future<void> setMode(String value) async {
    try {
      await _channel.invokeMethod<void>('setConnectionMode', {'mode': value});
      mode.value = value;
    } on PlatformException catch (e) {
      if (e.code != 'vpn_denied') rethrow;
      await setOn(false);
      await _channel.invokeMethod<void>('setConnectionMode', {'mode': value});
      mode.value = value;
      await setOn(true);
    }
  }

  /// Sends this app's WebViews through the proxy at [address]
  /// ("127.0.0.1:port"), or straight out again when it is null. Reports
  /// false when this phone's WebView cannot take a proxy; the views then
  /// connect by themselves.
  static Future<bool> setWebViewProxy(String? address) async =>
      await _channel.invokeMethod<bool>('setWebViewProxy', {
        'address': address,
      }) ??
      false;

  /// Saves [bytes] as a file where the user picks, with the system's
  /// dialog; the file's name, or null when the user backed out.
  static Future<String?> saveFile(
    String name,
    Uint8List bytes, {
    String mime = 'application/zip',
  }) => _channel.invokeMethod<String>('saveFile', {
    'name': name,
    'bytes': bytes,
    'mime': mime,
  });

  /// The bytes of a file the user picks with the system's dialog, or null
  /// when the user backed out. Read to the end: a provider's reported size
  /// can be wrong.
  static Future<Uint8List?> openFile({
    List<String> mimes = const ['application/zip', 'application/octet-stream'],
  }) => _channel.invokeMethod<Uint8List>('openFile', {'mimes': mimes});

  /// The installed apps but this one, the system's too.
  static Future<List<InstalledApp>> installedApps() async {
    final list = await _channel.invokeListMethod<Map<Object?, Object?>>(
      'installedApps',
    );
    return [
      for (final m in list ?? const <Map<Object?, Object?>>[])
        InstalledApp(
          '${m['package']}',
          '${m['label']}',
          launcher: m['launcher'] != false,
        ),
    ];
  }

  /// An app's icon as PNG.
  static Future<Uint8List?> appIcon(String package) =>
      _channel.invokeMethod<Uint8List>('appIcon', {'package': package});

  /// Whether the user allowed usage access (per-app data usage).
  static Future<bool> usageAccess() async =>
      await _channel.invokeMethod<bool>('usageAccess') ?? false;

  /// Opens Android's usage-access settings; false when there are none.
  static Future<bool> openUsageAccess() async =>
      await _channel.invokeMethod<bool>('openUsageAccess') ?? false;

  /// Android's count of each app's bytes from [start] to [end]
  /// (AppUsage.kt); null when the phone could not be asked.
  static Future<Map<Object?, Object?>?> appUsage(
    DateTime start,
    DateTime end,
  ) => _channel.invokeMapMethod<Object?, Object?>('appUsage', {
    'start': start.millisecondsSinceEpoch,
    'end': end.millisecondsSinceEpoch,
  });

  /// Which apps use the VPN.
  static Future<AppRouting> appRouting() async {
    final m =
        await _channel.invokeMapMethod<String, Object?>('appRouting') ??
        const {};
    Set<String> set(String key) => {
      for (final p in (m[key] as List<Object?>? ?? const [])) '$p',
    };
    return AppRouting(
      onlyChosen: m['mode'] == 'include',
      bypass: set('bypass'),
      only: set('only'),
      suggested: set('region'),
      declined: set('declined'),
      missing: set('missing'),
    );
  }

  /// Keeps which apps use the VPN; [apply] sets a running VPN up again.
  static Future<void> setAppRouting(AppRouting r, {required bool apply}) =>
      _channel.invokeMethod<void>('setAppRouting', {
        'mode': r.onlyChosen ? 'include' : 'exclude',
        'bypass': r.bypass.toList(),
        'only': r.only.toList(),
        'declined': r.declined.toList(),
        'apply': apply,
      });

  /// The phone's main processor type, such as arm64-v8a.
  static Future<String> abi() async =>
      await _channel.invokeMethod<String>('abi') ?? '';

  /// Opens [url] in the app that handles it (such as a tg:// link).
  static Future<bool> openUrl(String url) async =>
      await _channel.invokeMethod<bool>('openUrl', {'url': url}) ?? false;
}
