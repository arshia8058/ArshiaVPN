import 'dart:async';

import 'package:flutter/foundation.dart';

import '../ui/format.dart' show foldForSearch;

/// The span the per-app figures cover.
enum UsageRange { today, week, month }

/// From the start of [range] to [now]: today since midnight, the last 7
/// days (today and the 6 before it), or this calendar month.
({DateTime start, DateTime end}) usageWindow(UsageRange range, DateTime now) {
  final midnight = DateTime(now.year, now.month, now.day);
  final start = switch (range) {
    UsageRange.today => midnight,
    // DateTime's day arithmetic, not 6 * 24 h, so a DST change is no hour off.
    UsageRange.week => DateTime(now.year, now.month, now.day - 6),
    UsageRange.month => DateTime(now.year, now.month),
  };
  return (start: start, end: now);
}

/// Who a row of Android's count belongs to.
enum UsageOwner {
  app,

  /// System UIDs (shared by many packages) and UIDs with no package.
  system,

  /// Apps uninstalled during the span (Android keeps their bytes).
  removed,

  /// The phone's hotspot and USB tethering.
  tethering,
}

/// One UID's bytes, as Android counts them (AppUsage.kt).
@immutable
class UsageRow {
  const UsageRow({
    required this.uid,
    required this.owner,
    this.package,
    this.label,
    this.wifiDown = 0,
    this.wifiUp = 0,
    this.mobileDown = 0,
    this.mobileUp = 0,
  });

  factory UsageRow.fromMap(Map<Object?, Object?> m) {
    int n(String k) => switch (m[k]) {
      final int v when v > 0 => v,
      _ => 0,
    };
    final package = m['package'] is String ? m['package']! as String : null;
    final owner = switch (m['kind']) {
      'app' when package != null && package.isNotEmpty => UsageOwner.app,
      'removed' => UsageOwner.removed,
      'tethering' => UsageOwner.tethering,
      _ => UsageOwner.system,
    };
    return UsageRow(
      uid: m['uid'] is int ? m['uid']! as int : 0,
      owner: owner,
      package: owner == UsageOwner.app ? package : null,
      label: m['label'] is String ? m['label']! as String : null,
      wifiDown: n('wifi_rx'),
      wifiUp: n('wifi_tx'),
      mobileDown: n('mobile_rx'),
      mobileUp: n('mobile_tx'),
    );
  }

  final int uid;
  final UsageOwner owner;
  final String? package;
  final String? label;
  final int wifiDown;
  final int wifiUp;
  final int mobileDown;
  final int mobileUp;
}

/// What one app (or one of the system groups) used in a span.
@immutable
class AppUsageEntry {
  const AppUsageEntry({
    required this.key,
    required this.owner,
    required this.label,
    this.package,
    this.wifiDown = 0,
    this.wifiUp = 0,
    this.mobileDown = 0,
    this.mobileUp = 0,
  });

  /// The package, or the group's name for the system groups.
  final String key;
  final UsageOwner owner;

  /// The app's name; empty for the system groups, which the UI names.
  final String label;
  final String? package;
  final int wifiDown;
  final int wifiUp;
  final int mobileDown;
  final int mobileUp;

  int get down => wifiDown + mobileDown;
  int get up => wifiUp + mobileUp;
  int get wifi => wifiDown + wifiUp;
  int get mobile => mobileDown + mobileUp;
  int get total => down + up;

  AppUsageEntry _plus(UsageRow r) => AppUsageEntry(
    key: key,
    owner: owner,
    label: label,
    package: package,
    wifiDown: wifiDown + r.wifiDown,
    wifiUp: wifiUp + r.wifiUp,
    mobileDown: mobileDown + r.mobileDown,
    mobileUp: mobileUp + r.mobileUp,
  );
}

/// Android's rows grouped by app: an app's UIDs (another user's copy, a
/// work profile) add up, and every system UID, removed app and tethering
/// count is one group each. Rows with no bytes are left out. Largest first;
/// equal totals by name.
List<AppUsageEntry> aggregateUsage(Iterable<UsageRow> rows) {
  final byKey = <String, AppUsageEntry>{};
  for (final r in rows) {
    final key = switch (r.owner) {
      UsageOwner.app => r.package!,
      // System and removed apps are one line ("System / removed apps").
      UsageOwner.system || UsageOwner.removed => '#system',
      UsageOwner.tethering => '#tethering',
    };
    final owner = r.owner == UsageOwner.removed ? UsageOwner.system : r.owner;
    final e =
        byKey[key] ??
        AppUsageEntry(
          key: key,
          owner: owner,
          label: owner == UsageOwner.app
              ? ((r.label?.trim().isNotEmpty ?? false) ? r.label!.trim() : key)
              : '',
          package: owner == UsageOwner.app ? key : null,
        );
    byKey[key] = e._plus(r);
  }
  final list = byKey.values.where((e) => e.total > 0).toList();
  sortUsage(list);
  return list;
}

/// Largest total first; equal totals by name, then by key.
void sortUsage(List<AppUsageEntry> list) => list.sort((a, b) {
  final t = b.total.compareTo(a.total);
  if (t != 0) return t;
  final l = a.label.toLowerCase().compareTo(b.label.toLowerCase());
  return l != 0 ? l : a.key.compareTo(b.key);
});

/// The entries whose name or package contains [query] (case, accents and
/// Persian/Arabic letter forms folded). [systemName] and [hotspotName] are
/// what the UI calls the two groups, so they can be found too.
List<AppUsageEntry> searchUsage(
  List<AppUsageEntry> entries,
  String query, {
  String systemName = '',
  String hotspotName = '',
}) {
  final q = foldForSearch(query.trim());
  if (q.isEmpty) return entries;
  return [
    for (final e in entries)
      if (foldForSearch(switch (e.owner) {
            UsageOwner.app => e.label,
            UsageOwner.tethering => hotspotName,
            _ => systemName,
          }).contains(q) ||
          (e.package?.toLowerCase().contains(q) ?? false))
        e,
  ];
}

/// One span's figures, as read from the phone.
@immutable
class AppUsageReport {
  const AppUsageReport({
    required this.granted,
    required this.entries,
    required this.start,
    required this.end,
    this.wifiAvailable = true,
    this.mobileAvailable = true,
    this.failed = false,
  });

  factory AppUsageReport.fromMap(
    Map<Object?, Object?> m, {
    required DateTime start,
    required DateTime end,
  }) {
    final granted = m['granted'] == true;
    final rows = [
      for (final r in (m['rows'] as List<Object?>? ?? const []))
        if (r is Map<Object?, Object?>) UsageRow.fromMap(r),
    ];
    return AppUsageReport(
      granted: granted,
      entries: aggregateUsage(rows),
      start: start,
      end: end,
      wifiAvailable: m['wifi_ok'] != false,
      mobileAvailable: m['mobile_ok'] != false,
      failed: granted && m['error'] != null,
    );
  }

  /// Usage access is allowed; without it there are no figures.
  final bool granted;
  final List<AppUsageEntry> entries;
  final DateTime start;
  final DateTime end;

  /// Android answered for Wi-Fi / mobile data. Mobile data is not
  /// available before Android 10 (it needs the phone-state permission).
  final bool wifiAvailable;
  final bool mobileAvailable;

  /// Android's statistics service did not answer.
  final bool failed;

  int get down => entries.fold(0, (a, e) => a + e.down);
  int get up => entries.fold(0, (a, e) => a + e.up);
  int get wifi => entries.fold(0, (a, e) => a + e.wifi);
  int get mobile => entries.fold(0, (a, e) => a + e.mobile);
  int get total => down + up;
}

/// Where the per-app figures come from: Android's count in the app
/// (AndroidCore), a fake in tests.
abstract class AppUsageSource {
  /// Whether the user allowed usage access.
  Future<bool> hasAccess();

  /// Opens Android's usage-access settings; false when the phone has none.
  Future<bool> openAccessSettings();

  Future<AppUsageReport> query(DateTime start, DateTime end);

  Future<Uint8List?> icon(String package);
}

/// The figures of each span, kept while the app runs: read when the page
/// opens and when the user pulls to refresh, never on a timer. Two asks for
/// the same span while one is being read share it.
class AppUsageCache {
  AppUsageCache(this.source, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final AppUsageSource source;
  final DateTime Function() _clock;
  final _done = <UsageRange, AppUsageReport>{};
  final _reading = <UsageRange, Future<AppUsageReport>>{};
  final _icons = <String, Future<Uint8List?>>{};

  /// The last figures of [range], if read.
  AppUsageReport? cached(UsageRange range) => _done[range];

  /// Reads [range] again, or joins a read already under way.
  Future<AppUsageReport> load(UsageRange range) {
    final running = _reading[range];
    if (running != null) return running;
    final w = usageWindow(range, _clock());
    late final Future<AppUsageReport> f;
    // Done, ok or not: the next ask reads again.
    void finished() {
      if (identical(_reading[range], f)) _reading.remove(range);
    }

    f = source
        .query(w.start, w.end)
        .then(
          (r) {
            finished();
            if (r.granted && !r.failed) {
              _done[range] = r;
            } else {
              _done.remove(range);
            }
            return r;
          },
          onError: (Object e, StackTrace st) {
            finished();
            Error.throwWithStackTrace(e, st);
          },
        );
    _reading[range] = f;
    return f;
  }

  /// The figures were read for another permission state: forget them.
  void clear() => _done.clear();

  /// An app's icon, read once.
  Future<Uint8List?> icon(String package) => _icons.putIfAbsent(
    package,
    () => source.icon(package).catchError((Object _) => null),
  );
}
