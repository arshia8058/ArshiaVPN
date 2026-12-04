/// What the in-app updater (app_updater.dart) takes from the VPN: its local
/// proxy, so the check and the download reach GitHub on networks that block
/// it.
///
/// This file held the update system the app inherited from its engine's
/// desktop app (Updates: the core downloaded and installed a new version
/// on Windows, macOS and Linux, and on Android the Download button only
/// opened the browser). Nothing started it on Android, so nothing used it;
/// it gave way to app_updater.dart, the only update system now.
library;

import 'core_api.dart';
import 'models.dart';

/// The local proxy for GitHub requests, on networks that block GitHub: the
/// VPN's own while it runs without a proxy login; null otherwise.
String? updateProxy(CoreStatus? status) {
  final proxy = status?.proxy;
  if (status?.state.phase != Phase.running || proxy == null) return null;
  if (proxy.loginRequired) return null;
  return CoreLocator.listenUri(proxy.listen).authority;
}
