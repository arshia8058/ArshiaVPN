// The per-app usage page: reached from Statistics, its permission, empty
// and data states, in English and Persian, on a small phone.
import 'package:arshia_vpn/monitor/app_usage.dart';
import 'package:arshia_vpn/ui/app_usage_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_app_usage.dart';
import '../support/harness.dart';

/// Opens Statistics and the per-app usage page from it.
Future<Harness> openUsage(
  WidgetTester tester, {
  String lang = 'en',
  Size size = const Size(1080, 2340),
  double ratio = 2.75,
}) async {
  final h = Harness(demoApi(state: 'connected'), lang: lang, tab: 3);
  await h.pump(tester, size: size, ratio: ratio);
  final row = find.byKey(const ValueKey('per-app-usage'));
  // Past the row, so the tab bar does not cover it.
  await tester.scrollUntilVisible(
    find.text(lang == 'fa' ? 'همه' : 'See all'),
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(row);
  await tester.pumpAndSettle();
  return h;
}

void main() {
  late FakeAppUsage usage;
  setUp(() => AppUsagePage.source = usage = FakeAppUsage());
  tearDown(() => AppUsagePage.source = const AndroidAppUsageSource());

  testWidgets('without usage access: the explanation and the way there', (
    tester,
  ) async {
    usage
      ..access = false
      ..grantOnOpen = true;
    final h = await openUsage(tester);
    expect(find.text('Per-app usage'), findsOneWidget);
    expect(find.text('Allow usage access'), findsOneWidget);
    expect(find.textContaining('never sent anywhere'), findsOneWidget);
    expect(usage.queries, 0);
    await tester.tap(find.text('Open usage access settings'));
    await tester.pumpAndSettle();
    expect(usage.opens, 1);
    // Still the explanation until the user comes back.
    expect(find.text('Allow usage access'), findsOneWidget);
    // Back from Settings with access on: the figures load by themselves.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Allow usage access'), findsNothing);
    expect(find.text('YouTube'), findsOneWidget);
    expect(usage.queries, 1);
    h.dispose();
  });

  testWidgets('with data: largest first, totals, device-wide label', (
    tester,
  ) async {
    final h = await openUsage(tester);
    expect(find.textContaining('Device-wide'), findsOneWidget);
    expect(find.text('YouTube'), findsOneWidget);
    final y = tester.getTopLeft(find.text('YouTube')).dy;
    final t = tester.getTopLeft(find.text('Telegram')).dy;
    expect(y, lessThan(t));
    // YouTube: 1180 + 22 + 310 + 6 MB.
    expect(find.textContaining('1.5 GB'), findsWidgets);
    expect(usage.queries, 1);
    expect(tester.takeException(), isNull);
    h.dispose();
  });

  testWidgets('search narrows the list; no match says so', (tester) async {
    final h = await openUsage(tester);
    await tester.enterText(find.byType(TextField), 'tele');
    await tester.pumpAndSettle();
    expect(find.text('Telegram'), findsOneWidget);
    expect(find.text('YouTube'), findsNothing);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('No app matches'), findsOneWidget);
    h.dispose();
  });

  testWidgets(
    'ranges: each read once, then kept; pull to refresh reads again',
    (tester) async {
      final h = await openUsage(tester);
      expect(usage.queries, 1);
      await tester.tap(find.text('Last 7 days'));
      await tester.pumpAndSettle();
      expect(usage.queries, 2);
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(usage.queries, 2, reason: 'today is kept');
      await tester.fling(find.text('YouTube'), const Offset(0, 500), 1000);
      await tester.pumpAndSettle();
      expect(usage.queries, 3);
      h.dispose();
    },
  );

  testWidgets('nothing used: the empty state', (tester) async {
    usage.answer = {'granted': true, 'rows': <Object>[]};
    final h = await openUsage(tester);
    expect(find.text('No data used in this period'), findsOneWidget);
    h.dispose();
  });

  testWidgets('Android 9: mobile data said to be missing, not zero', (
    tester,
  ) async {
    usage.answer = demoUsageMap(mobile: false);
    final h = await openUsage(tester);
    expect(find.textContaining('Android 9 and older'), findsOneWidget);
    h.dispose();
  });

  testWidgets('a failed read says so', (tester) async {
    usage.answer = {'granted': true, 'error': 'no_service'};
    final h = await openUsage(tester);
    expect(find.textContaining('did not give the usage figures'), findsOne);
    h.dispose();
  });

  testWidgets('access taken away in Settings: back to the explanation', (
    tester,
  ) async {
    final h = await openUsage(tester);
    expect(find.text('YouTube'), findsOneWidget);
    usage.access = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Allow usage access'), findsOneWidget);
    expect(AppUsagePage.cache.cached(UsageRange.today), isNull);
    h.dispose();
  });

  testWidgets('Persian, right to left, fits a small phone', (tester) async {
    for (final access in [false, true]) {
      usage.access = access;
      final h = await openUsage(
        tester,
        lang: 'fa',
        size: const Size(640, 1136),
        ratio: 2,
      );
      expect(tester.takeException(), isNull);
      expect(find.text('مصرف هر برنامه'), findsOneWidget);
      expect(
        Directionality.of(tester.element(find.byType(AppUsagePage))),
        TextDirection.rtl,
      );
      if (access) {
        expect(find.text('YouTube'), findsOneWidget);
        expect(find.text('۷ روز اخیر'), findsOneWidget);
      } else {
        expect(find.text('اجازه دسترسی به آمار مصرف'), findsOneWidget);
      }
      h.dispose();
      await tester.pumpWidget(const SizedBox());
    }
  });
}
