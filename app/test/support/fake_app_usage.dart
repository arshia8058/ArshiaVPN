// A phone's per-app data count for tests (AppUsage.kt's answer).
import 'dart:typed_data';

import 'package:arshia_vpn/monitor/app_usage.dart';

const _mb = 1024 * 1024;

/// Android's answer for one span: a few apps, the system and the hotspot.
Map<String, Object?> demoUsageMap({bool mobile = true}) => {
  'granted': true,
  'wifi_ok': true,
  'mobile_ok': mobile,
  'rows': [
    {
      'uid': 10123,
      'kind': 'app',
      'package': 'com.google.android.youtube',
      'label': 'YouTube',
      'wifi_rx': 1180 * _mb,
      'wifi_tx': 22 * _mb,
      'mobile_rx': mobile ? 310 * _mb : 0,
      'mobile_tx': mobile ? 6 * _mb : 0,
    },
    {
      'uid': 10140,
      'kind': 'app',
      'package': 'org.telegram.messenger',
      'label': 'Telegram',
      'wifi_rx': 420 * _mb,
      'wifi_tx': 95 * _mb,
      'mobile_rx': mobile ? 120 * _mb : 0,
      'mobile_tx': mobile ? 31 * _mb : 0,
    },
    {
      'uid': 10155,
      'kind': 'app',
      'package': 'com.instagram.android',
      'label': 'Instagram',
      'wifi_rx': 260 * _mb,
      'wifi_tx': 18 * _mb,
    },
    {
      'uid': 10160,
      'kind': 'app',
      'package': 'org.mozilla.firefox',
      'label': 'Firefox',
      'wifi_rx': 96 * _mb,
      'wifi_tx': 7 * _mb,
      'mobile_rx': mobile ? 12 * _mb : 0,
      'mobile_tx': mobile ? 1 * _mb : 0,
    },
    {
      'uid': 10170,
      'kind': 'app',
      'package': 'com.arshia.vpn',
      'label': 'ArshiaVPN',
      'wifi_rx': 9 * _mb,
      'wifi_tx': 4 * _mb,
    },
    {'uid': 1000, 'kind': 'system', 'wifi_rx': 61 * _mb, 'wifi_tx': 9 * _mb},
    {'uid': -4, 'kind': 'removed', 'wifi_rx': 3 * _mb, 'wifi_tx': 1 * _mb},
    {
      'uid': -5,
      'kind': 'tethering',
      'mobile_rx': mobile ? 140 * _mb : 0,
      'mobile_tx': mobile ? 12 * _mb : 0,
    },
  ],
};

class FakeAppUsage implements AppUsageSource {
  FakeAppUsage({this.access = true, Map<String, Object?>? answer})
    : answer = answer ?? demoUsageMap();

  bool access;
  Map<String, Object?> answer;
  bool grantOnOpen = false;
  int queries = 0;
  int opens = 0;
  final windows = <(DateTime, DateTime)>[];

  @override
  Future<bool> hasAccess() async => access;

  @override
  Future<bool> openAccessSettings() async {
    opens++;
    if (grantOnOpen) access = true;
    return true;
  }

  @override
  Future<AppUsageReport> query(DateTime start, DateTime end) async {
    queries++;
    windows.add((start, end));
    if (!access) {
      return AppUsageReport(
        granted: false,
        entries: const [],
        start: start,
        end: end,
      );
    }
    return AppUsageReport.fromMap(answer, start: start, end: end);
  }

  @override
  Future<Uint8List?> icon(String package) async => null;
}
