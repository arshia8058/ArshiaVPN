import 'package:arshia_vpn/engine/android_core.dart';
import 'package:arshia_vpn/ui/home_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/harness.dart';

ServiceState _stopped(String reason) => ServiceState.fromMap({
  'on': false,
  'connected': false,
  'stop_reason': reason,
});

void main() {
  tearDown(() => StopNotice.read = AndroidCore.serviceState);

  testWidgets('home says why the VPN went off and offers another server', (
    tester,
  ) async {
    StopNotice.read = () async => _stopped('gave_up');
    final h = Harness(demoApi(state: 'off'));
    await h.pump(tester);
    await tester.pumpAndSettle();
    expect(find.text('The VPN went off'), findsOneWidget);
    expect(
      find.text(
        'It could not reconnect after several tries. Another server may work.',
      ),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('Change server'));
    await tester.tap(find.text('Change server'));
    await tester.pumpAndSettle();
    expect(find.text('Smart selection'), findsOneWidget);
    h.dispose();
  });

  testWidgets('a hung engine in Persian, with the change-server action', (
    tester,
  ) async {
    StopNotice.read = () async => _stopped('core_hung');
    final h = Harness(demoApi(state: 'off'), lang: 'fa');
    await h.pump(tester);
    await tester.pumpAndSettle();
    expect(find.text('وی‌پی‌ان خاموش شد'), findsOneWidget);
    expect(find.text('تغییر سرور'), findsOneWidget);
    h.dispose();
  });

  testWidgets('other reasons: the message only, no server action', (
    tester,
  ) async {
    StopNotice.read = () async => _stopped('revoked');
    final h = Harness(demoApi(state: 'off'));
    await h.pump(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('Another VPN took over'), findsOneWidget);
    expect(find.text('Change server'), findsNothing);
    h.dispose();
  });

  testWidgets('nothing when the user turned it off', (tester) async {
    StopNotice.read = () async => _stopped('user');
    final h = Harness(demoApi(state: 'off'));
    await h.pump(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stop-notice')), findsNothing);
    h.dispose();
  });

  testWidgets('nothing while connected', (tester) async {
    StopNotice.read = () async => _stopped('gave_up');
    final h = Harness(demoApi(state: 'connected'));
    await h.pump(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('stop-notice')), findsNothing);
    h.dispose();
  });
}
