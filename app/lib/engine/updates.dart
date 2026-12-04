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
/// VPN's own while it runs; null otherwise. While the VPN runs the proxy asks
/// for a login made for this run of the core (unless the user set their
/// own), which goes in the HttpClient.findProxy form `PROXY user:pass@host:port`
/// (letters and digits only, so it needs no escaping). With a login of the
/// user's, the updater goes directly, as before.
String? updateProxy(CoreStatus? status) {
  final proxy = status?.proxy;
  if (status?.state.phase != Phase.running || proxy == null) return null;
  final authority = CoreLocator.listenUri(proxy.listen).authority;
  if (!proxy.loginRequired) return authority;
  final user = proxy.sessionUsername;
  final password = proxy.sessionPassword;
  final safe = RegExp(r'^[A-Za-z0-9_-]+$');
  if (safe.hasMatch(user) && safe.hasMatch(password)) {
    return '$user:$password@$authority';
  }
  return null;
}
