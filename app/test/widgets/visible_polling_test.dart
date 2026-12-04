import 'package:arshia_vpn/ui/visible_polling.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Poller extends StatefulWidget {
  const _Poller(this.count);
  final List<int> count;
  @override
  State<_Poller> createState() => _PollerState();
}

class _PollerState extends State<_Poller> with VisiblePolling<_Poller> {
  @override
  Duration get pollEvery => const Duration(seconds: 1);
  @override
  void poll() => widget.count[0]++;
  @override
  Widget build(BuildContext context) => const SizedBox();
}

void main() {
  testWidgets('a hidden builder waits, then rebuilds once when shown', (
    tester,
  ) async {
    final n = ValueNotifier(0);
    var builds = 0;
    Widget app(bool shown) => Directionality(
      textDirection: TextDirection.ltr,
      child: TickerMode(
        enabled: shown,
        child: ShownListenableBuilder(
          listenable: n,
          builder: (_, _) {
            builds++;
            return Text('${n.value}');
          },
        ),
      ),
    );
    await tester.pumpWidget(app(true));
    expect(builds, 1);
    n.value = 1;
    await tester.pump();
    expect(builds, 2);
    await tester.pumpWidget(app(false));
    final hidden = builds;
    for (var i = 2; i < 6; i++) {
      n.value = i;
      await tester.pump();
    }
    expect(builds, hidden);
    await tester.pumpWidget(app(true));
    expect(builds, hidden + 1);
    expect(find.text('5'), findsOneWidget);
  });

  testWidgets('polling stops while hidden and in the background', (
    tester,
  ) async {
    final count = [0];
    Widget app(bool shown) => TickerMode(enabled: shown, child: _Poller(count));
    await tester.pumpWidget(app(true));
    expect(count[0], 1);
    await tester.pump(const Duration(seconds: 3));
    expect(count[0], 4);
    await tester.pumpWidget(app(false));
    await tester.pump(const Duration(seconds: 5));
    expect(count[0], 4);
    await tester.pumpWidget(app(true));
    expect(count[0], 5);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump(const Duration(seconds: 5));
    expect(count[0], 5);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(count[0], 6);
    await tester.pumpWidget(const SizedBox());
  });

  test('Selected notifies only when its part changes', () {
    final src = ValueNotifier((a: 1, b: 1));
    final part = Selected(
      src,
      (ValueNotifier<({int a, int b})> s) => s.value.a,
    );
    var hits = 0;
    part.addListener(() => hits++);
    src.value = (a: 1, b: 2);
    expect(hits, 0);
    src.value = (a: 2, b: 2);
    expect(hits, 1);
    part.dispose();
  });
}
