import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The phone's network as Android reports it.
class NetworkInfo {
  const NetworkInfo({
    this.type = 'unknown',
    this.ssid = '',
    this.ssidKnown = false,
    this.validated = false,
  });

  factory NetworkInfo.fromMap(Map<Object?, Object?> m) => NetworkInfo(
    type: '${m['type'] ?? 'unknown'}',
    ssid: '${m['ssid'] ?? ''}',
    ssidKnown: m['ssid_known'] == true,
    validated: m['validated'] == true,
  );

  /// wifi, cellular, ethernet, other, none, unknown.
  final String type;

  /// The Wi-Fi network's name, when Android lets the app read it (location
  /// permission, location on).
  final String ssid;
  final bool ssidKnown;

  /// Android checked that this network reaches the internet.
  final bool validated;
}

/// What Android says about the VPN's protection. Values Android does not
/// tell (older versions, or the VPN not running) are null, never guessed.
class ProtectionInfo {
  const ProtectionInfo({
    this.sdk = 0,
    this.vpnPermission = false,
    this.serviceOn = false,
    this.tunnelUp = false,
    this.mode = 'vpn',
    this.alwaysOn,
    this.lockdown,
    this.ipv6Routed = false,
    this.dnsServer = '',
    this.locationPermission = false,
    this.network = const NetworkInfo(),
  });

  factory ProtectionInfo.fromMap(Map<Object?, Object?> m) => ProtectionInfo(
    sdk: (m['sdk'] as num?)?.toInt() ?? 0,
    vpnPermission: m['vpn_permission'] == true,
    serviceOn: m['service_on'] == true,
    tunnelUp: m['tunnel_up'] == true,
    mode: '${m['mode'] ?? 'vpn'}',
    alwaysOn: m['always_on'] as bool?,
    lockdown: m['lockdown'] as bool?,
    ipv6Routed: m['ipv6_routed'] == true,
    dnsServer: '${m['dns_server'] ?? ''}',
    locationPermission: m['location_permission'] == true,
    network: m['network'] is Map
        ? NetworkInfo.fromMap(m['network']! as Map<Object?, Object?>)
        : const NetworkInfo(),
  );

  final int sdk;
  final bool vpnPermission;
  final bool serviceOn;

  /// The VPN interface and its tunnel to the engine run.
  final bool tunnelUp;

  /// vpn (every app) or proxy (only apps set up for the local proxy).
  final String mode;

  /// Android 10+, read by the running VPN service: Always-on VPN is set for
  /// this app, and "Block connections without VPN" is on.
  final bool? alwaysOn;
  final bool? lockdown;

  /// The VPN takes the whole IPv6 range (::/0), so no IPv6 leaves beside it.
  final bool ipv6Routed;

  /// The DNS server the VPN gives apps; the tunnel answers it.
  final String dnsServer;
  final bool locationPermission;
  final NetworkInfo network;
}

/// The Android side of protection and automation (CoreService.kt,
/// MainActivity.kt), over the app's channel. Off Android every call
/// answers the defaults.
class Protection {
  static const _channel = MethodChannel('app/android');

  /// For tests: answers instead of the platform.
  @visibleForTesting
  static ProtectionInfo? fake;

  static Future<ProtectionInfo> info() async {
    if (fake != null) return fake!;
    try {
      final m = await _channel.invokeMapMethod<Object?, Object?>(
        'protectionInfo',
      );
      return m == null ? const ProtectionInfo() : ProtectionInfo.fromMap(m);
    } on MissingPluginException {
      return const ProtectionInfo();
    } on PlatformException {
      return const ProtectionInfo();
    }
  }

  /// Opens Android's VPN settings, where Always-on VPN and "Block
  /// connections without VPN" are set. Apps cannot set them.
  static Future<bool> openVpnSettings() => _bool('openVpnSettings');

  /// Asks for the location permission Android requires to read the Wi-Fi
  /// network's name; true when granted.
  static Future<bool> requestLocation() => _bool('requestLocation');

  /// Hands the automation choices to the service and its network watcher.
  static Future<void> setAutomation({
    required bool untrustedWifi,
    required bool mobileData,
    required bool reconnect,
    required List<String> trusted,
  }) async {
    try {
      await _channel.invokeMethod<void>('setAutomation', {
        'untrusted_wifi': untrustedWifi,
        'mobile_data': mobileData,
        'reconnect': reconnect,
        'trusted': trusted,
      });
    } on MissingPluginException {
      // Not Android.
    } on PlatformException {
      // An older service: nothing to set.
    }
  }

  static Future<bool> _bool(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
