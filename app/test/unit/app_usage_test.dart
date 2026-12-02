import 'dart:async';
import 'dart:typed_data';

import 'package:arshia_vpn/monitor/app_usage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_app_usage.dart';

UsageRow _app(
  String package,
  String label, {
  int uid = 10100,
  int wd = 0,
  int wu = 0,
  int md = 0,
  int mu = 0,
}) => UsageRow(
  uid: uid,
  owner: UsageOwner.app,
  package: package,
  label: label,
  wifiDown: wd,
  wifiUp: wu,
  mobileDown: md,
  mobileUp: mu,
);

void main() {
  group('usageWindow', () {
    final now = DateTime(2026, 12, 3, 14, 25);

    test('today starts at midnight', () {
      final w = usageWindow(UsageRange.today, now);
      expect(w.start, DateTime(2026, 12, 3));
      expect(w.end, now);
    });

    test('the last 7 days are today and the 6 before it', () {
      final w = usageWindow(UsageRange.week, now);
      expect(w.start, DateTime(2026, 11, 27));
    });

    test('this month starts on the 1st', () {
      expect(usageWindow(UsageRange.month, now).start, DateTime(2026, 12));
    });

    test('a week across a month and a year boundary', () {
      final w = usageWindow(UsageRange.week, DateTime(2027, 1, 2, 8));
      expect(w.start, DateTime(2026, 12, 27));
    });

    test('on the 1st, this month is today', () {
      final first = DateTime(2026, 12, 1, 9);
      expect(
        usageWindow(UsageRange.month, first).start,
        usageWindow(UsageRange.today, first).start,
      );
    });
  });

  group('aggregateUsage', () {
    test('sums Wi-Fi and mobile, down and up, per app', () {
      final list = aggregateUsage([
        _app('a.b', 'Alpha', wd: 10, wu: 2, md: 5, mu: 1),
      ]);
      final e = list.single;
      expect(e.down, 15);
      expect(e.up, 3);
      expect(e.wifi, 12);
      expect(e.mobile, 6);
      expect(e.total, 18);
    });

    test('an app on two UIDs (work profile) is one line', () {
      final list = aggregateUsage([
        _app('a.b', 'Alpha', uid: 10100, wd: 10),
        _app('a.b', 'Alpha', uid: 1010100, md: 7),
      ]);
      expect(list.single.total, 17);
    });

    test('system UIDs and removed apps are one group; tethering another', () {
      final list = aggregateUsage([
        const UsageRow(uid: 1000, owner: UsageOwner.system, wifiDown: 4),
        const UsageRow(uid: 0, owner: UsageOwner.system, wifiUp: 1),
        const UsageRow(uid: -4, owner: UsageOwner.removed, mobileDown: 2),
        const UsageRow(uid: -5, owner: UsageOwner.tethering, mobileDown: 9),
      ]);
      expect(list.map((e) => (e.owner, e.total)), [
        (UsageOwner.tethering, 9),
        (UsageOwner.system, 7),
      ]);
      expect(list.every((e) => e.package == null), isTrue);
    });

    test('rows without bytes are left out', () {
      expect(aggregateUsage([_app('a.b', 'Alpha')]), isEmpty);
    });

    test('largest first; equal totals by name', () {
      final list = aggregateUsage([
        _app('z.z', 'zeta', wd: 5),
        _app('b.b', 'Beta', wd: 5),
        _app('c.c', 'Gamma', wd: 50),
      ]);
      expect(list.map((e) => e.label), ['Gamma', 'Beta', 'zeta']);
    });

    test('an app without a name is shown by its package', () {
      final list = aggregateUsage([_app('x.y', '  ', wd: 1)]);
      expect(list.single.label, 'x.y');
    });
  });

  group('searchUsage', () {
    final list = aggregateUsage([
      _app('org.telegram.messenger', 'Telegram', wd: 3),
      _app('com.google.android.youtube', 'YouTube', wd: 9),
      _app('ir.divar', 'دیوار', wd: 2),
      const UsageRow(uid: 1000, owner: UsageOwner.system, wifiDown: 1),
      const UsageRow(uid: -5, owner: UsageOwner.tethering, wifiDown: 1),
    ]);

    test('an empty search shows all', () {
      expect(searchUsage(list, '  '), hasLength(5));
    });

    test('by name, ignoring case', () {
      expect(searchUsage(list, 'youtube').single.label, 'YouTube');
    });

    test('by package', () {
      expect(searchUsage(list, 'telegram.mess').single.label, 'Telegram');
    });

    test('Persian names, Arabic letter forms folded', () {
      expect(searchUsage(list, 'ديوار').single.package, 'ir.divar');
    });

    test('the groups by the names the UI gives them', () {
      final found = searchUsage(
        list,
        'system',
        systemName: 'System / removed apps',
        hotspotName: 'Hotspot & tethering',
      );
      expect(found.single.owner, UsageOwner.system);
      expect(
        searchUsage(list, 'hotspot', hotspotName: 'Hotspot').single.owner,
        UsageOwner.tethering,
      );
    });

    test('keeps the order', () {
      expect(searchUsage(list, 'e').map((e) => e.label).first, 'YouTube');
    });
  });

  group('AppUsageReport.fromMap', () {
    final start = DateTime(2026, 12, 3);
    final end = DateTime(2026, 12, 3, 12);

    test('reads Android\'s answer and totals it', () {
      final r = AppUsageReport.fromMap(demoUsageMap(), start: start, end: end);
      expect(r.granted, isTrue);
      expect(r.failed, isFalse);
      expect(r.entries.first.label, 'YouTube');
      expect(
        r.entries.where((e) => e.owner == UsageOwner.system),
        hasLength(1),
      );
      expect(r.total, r.down + r.up);
      expect(r.total, r.wifi + r.mobile);
      expect(r.entries.fold(0, (a, e) => a + e.total), r.total);
    });

    test('without usage access there is nothing', () {
      final r = AppUsageReport.fromMap(
        {'granted': false},
        start: start,
        end: end,
      );
      expect(r.granted, isFalse);
      expect(r.entries, isEmpty);
    });

    test('mobile data not available (Android 9 and older)', () {
      final r = AppUsageReport.fromMap(
        demoUsageMap(mobile: false),
        start: start,
        end: end,
      );
      expect(r.mobileAvailable, isFalse);
      expect(r.mobile, 0);
    });

    test('a service error is a failure, not zero usage', () {
      final r = AppUsageReport.fromMap(
        {'granted': true, 'error': 'no_service'},
        start: start,
        end: end,
      );
      expect(r.failed, isTrue);
    });

    test('bad values are ignored, never negative', () {
      final r = AppUsageReport.fromMap(
        {
          'granted': true,
          'rows': [
            {
              'uid': 10001,
              'kind': 'app',
              'package': 'a.b',
              'wifi_rx': -5,
              'wifi_tx': 'x',
              'mobile_rx': 7,
            },
            {'uid': 10002, 'kind': 'app', 'wifi_rx': 3},
            'nonsense',
          ],
        },
        start: start,
        end: end,
      );
      expect(r.entries.map((e) => (e.owner, e.total)), [
        (UsageOwner.app, 7),
        (UsageOwner.system, 3),
      ]);
    });
  });

  group('AppUsageCache', () {
    test('keeps each span; reads again only when asked', () async {
      final src = FakeAppUsage();
      final cache = AppUsageCache(src, clock: () => DateTime(2026, 12, 3, 10));
      expect(cache.cached(UsageRange.today), isNull);
      await cache.load(UsageRange.today);
      expect(cache.cached(UsageRange.today), isNotNull);
      expect(cache.cached(UsageRange.week), isNull);
      await cache.load(UsageRange.week);
      expect(src.queries, 2);
      expect(src.windows.last.$1, DateTime(2026, 11, 27));
    });

    test('two asks at once share one read', () async {
      final src = _Slow();
      final cache = AppUsageCache(src);
      final a = cache.load(UsageRange.month);
      final b = cache.load(UsageRange.month);
      expect(identical(a, b), isTrue);
      src.gate.complete();
      await Future.wait([a, b]);
      expect(src.queries, 1);
      await cache.load(UsageRange.month);
      expect(src.queries, 2);
    });

    test('a failed read is not kept, and the next ask reads again', () async {
      final src = FakeAppUsage(answer: {'granted': true, 'error': 'x'});
      final cache = AppUsageCache(src);
      expect((await cache.load(UsageRange.today)).failed, isTrue);
      expect(cache.cached(UsageRange.today), isNull);
      src.answer = demoUsageMap();
      await cache.load(UsageRange.today);
      expect(cache.cached(UsageRange.today), isNotNull);
    });

    test('a read that throws lets the next one through', () async {
      final src = _Throws();
      final cache = AppUsageCache(src);
      await expectLater(cache.load(UsageRange.today), throwsStateError);
      await expectLater(cache.load(UsageRange.today), throwsStateError);
      expect(src.queries, 2);
    });

    test('icons are read once', () async {
      final src = _Slow()..gate.complete();
      final cache = AppUsageCache(src);
      await cache.icon('a.b');
      await cache.icon('a.b');
      expect(src.icons, 1);
    });
  });
}

class _Slow extends FakeAppUsage {
  final gate = Completer<void>();
  int icons = 0;

  @override
  Future<AppUsageReport> query(DateTime start, DateTime end) async {
    await gate.future;
    return super.query(start, end);
  }

  @override
  Future<Uint8List?> icon(String package) async {
    icons++;
    return null;
  }
}

class _Throws extends FakeAppUsage {
  @override
  Future<AppUsageReport> query(DateTime start, DateTime end) async {
    queries++;
    throw StateError('no service');
  }
}
