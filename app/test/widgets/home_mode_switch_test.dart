import 'package:arshia_vpn/engine/android_core.dart';
import 'package:arshia_vpn/ui/home_mode_switch.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/harness.dart';

class _Target implements QuickModeTarget {
  final calls = <String>[];
  @override
  Future<void> setMode(String mode) async {
    calls.add('mode:$mode');
    AndroidCore.mode.value = mode;
  }

  @override
  Future<void> setRoutingEnabled(bool on) async {
    calls.add('routing:$on');
    AndroidCore.appRoutingMode.value = on ? 'selected' : 'all';
  }
}

void main() {
  setUp(() {
    AndroidCore.mode.value = 'vpn';
    AndroidCore.appRoutingMode.value = 'all';
    AndroidCore.selectedAppsCount.value = 0;
  });
  tearDown(() {
    AndroidCore.mode.value = 'vpn';
    AndroidCore.appRoutingMode.value = 'all';
    AndroidCore.selectedAppsCount.value = 0;
  });

  test('each quick mode sets only what differs', () async {
    final t = _Target();
    expect(await applyQuickMode(QuickMode.proxy, t), isTrue);
    expect(t.calls, ['mode:proxy']);
    t.calls.clear();
    // Selected with no chosen apps: nothing changes, the list opens.
    expect(await applyQuickMode(QuickMode.selected, t), isFalse);
    expect(t.calls, isEmpty);
    AndroidCore.selectedAppsCount.value = 4;
    expect(await applyQuickMode(QuickMode.selected, t), isTrue);
    expect(t.calls, ['mode:vpn', 'routing:true']);
    expect(currentQuickMode(), QuickMode.selected);
    t.calls.clear();
    expect(await applyQuickMode(QuickMode.all, t), isTrue);
    expect(t.calls, ['routing:false']);
    expect(currentQuickMode(), QuickMode.all);
  });

  testWidgets('no switch on Home unless turned on', (tester) async {
    final h = Harness(demoApi(state: 'connected'));
    await h.pump(tester);
    expect(find.byType(HomeModeSwitch), findsNothing);
    h.dispose();
  });

  testWidgets('the Home switch appears when turned on and switches', (
    tester,
  ) async {
    final t = _Target();
    HomeModeSwitch.target = t;
    addTearDown(() => HomeModeSwitch.target = const AndroidQuickModeTarget());
    final h = Harness(demoApi(state: 'connected'), modeSwitch: true);
    await h.pump(tester);
    expect(find.byType(HomeModeSwitch), findsOneWidget);
    expect(find.text('All apps'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('quick-mode-proxy')));
    await tester.pumpAndSettle();
    expect(t.calls, ['mode:proxy']);
    expect(AndroidCore.mode.value, 'proxy');
    h.dispose();
  });
}
