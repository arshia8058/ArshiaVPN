import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_settings.dart';
import 'app_info.dart' show appVersion;
import 'engine/android_core.dart';
import 'engine/announcements.dart';
import 'engine/app_updater.dart';
import 'engine/updates.dart' show updateProxy;
import 'engine/core_controller.dart';
import 'monitor/session_history.dart';
import 'servers/outcome_tracker.dart';
import 'storage/prefs.dart';
import 'ui/app.dart';
import 'ui/automation_page.dart' show pushAutomation;

/// ArshiaVPN on Android: the Go core runs in this app's process; a
/// foreground VPN service keeps it running while the UI is closed. The UI
/// talks to the core through its local API.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(aetherLicense);
  AndroidCore.listenForHomeRequests();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    ),
  );
  final dataDir = await AndroidCore.dataDir();
  final settings = await AppSettings.load(dataDir);
  if (settings.firstRun) settings.update(firstRun: false);
  final prefs = await UserPrefs.load(dataDir);
  final core = CoreController(
    AndroidCore(dataDir).connect,
    turnOn: AndroidCore.setOn,
  )..start();
  final history = await ConnectionHistory.load(dataDir);
  history.attach(core);
  OutcomeTracker(core, prefs);
  unawaited(pushAutomation(prefs));
  final fromNotification =
      await AndroidCore.launchAction() == 'com.arshia.vpn.CONNECT';
  if (prefs.autoConnectOnLaunch || fromNotification) _connectOnLaunch(core);
  AndroidCore.connectRequests.addListener(() => _connectOnLaunch(core));
  // The in-app update from GitHub Releases: checked a few seconds after
  // the start and when the app comes back, at most twice a day; through
  // the VPN's own proxy while it runs (networks that block GitHub).
  final updater = await AppUpdater.load(
    dataDir: dataDir,
    platform: AndroidUpdatePlatform(),
    current: appVersion,
    proxy: () => updateProxy(core.status),
  );
  AppUpdater.instance = updater;
  updater.startAutomatic();
  // Announcements from this project's own repository, through the VPN's
  // proxy while it runs, as the update check goes.
  Announcements.start(settings, proxy: () => updateProxy(core.status));
  AppLifecycleListener(
    onResume: () {
      core.resume();
      core.retryNow();
      unawaited(updater.onResume());
      unawaited(Announcements.refresh());
    },
    onShow: () {
      core.onScreen = true;
      core.resume();
    },
    // Off screen the poll stops: the notification service keeps the core
    // watched, and a pocketed phone does not need a status read every 2 s.
    onHide: () {
      core.onScreen = false;
      core.pause();
    },
  );
  runApp(
    VpnApp(core: core, settings: settings, prefs: prefs, history: history),
  );
  // The connection mode and the per-app routing are read after the first
  // frame: the routing read lists the installed apps, which is slow and
  // need not hold up the start. The screens follow the notifiers.
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => unawaited(AndroidCore.loadMode().catchError((Object _) {})),
  );
}

/// The WARP backup engine (libaether.so, run by the core) is Aether, under
/// the GNU AGPLv3; its source is at github.com/arman-org/Aether (tag
/// arman-v2.4.0-1), a build of github.com/CluvexStudio/Aether.
Stream<LicenseEntry> aetherLicense() async* {
  final text = await rootBundle.loadString(
    'assets/licenses/aether-LICENSE.txt',
  );
  yield LicenseEntryWithLineBreaks(
    const ['Aether (WARP backup engine)'],
    'Source: https://github.com/arman-org/Aether/tree/arman-v2.4.0-1 '
    '(build of https://github.com/CluvexStudio/Aether)\n\n$text',
  );
}

/// Turns the VPN on once the core first answers, when it is off and an
/// account exists. Tried once per launch.
void _connectOnLaunch(CoreController core) {
  void check() {
    final s = core.status;
    if (s == null || !core.connected) return;
    core.removeListener(check);
    if (!s.proxyOn && s.totalAccounts > 0) {
      unawaited(core.setOn(true).catchError((Object _) {}));
    }
  }

  core.addListener(check);
  check();
}
