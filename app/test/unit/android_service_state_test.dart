import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arshia_vpn/engine/android_core.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('app/android');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  group('ServiceStop.parse', () {
    test('knows every reason CoreService.kt keeps', () {
      const codes = {
        'user': ServiceStop.user,
        'system': ServiceStop.system,
        'revoked': ServiceStop.revoked,
        'fgs_refused': ServiceStop.fgsRefused,
        'start_failed': ServiceStop.startFailed,
        'no_permission': ServiceStop.noPermission,
        'tunnel_failed': ServiceStop.tunnelFailed,
        'tunnel_ended': ServiceStop.tunnelEnded,
        'core_stopped': ServiceStop.coreStopped,
        'core_hung': ServiceStop.coreHung,
        'connect_failed': ServiceStop.connectFailed,
        'gave_up': ServiceStop.gaveUp,
      };
      codes.forEach((code, stop) => expect(ServiceStop.parse(code), stop));
    });

    test('none for an empty reason, other for an unknown one', () {
      expect(ServiceStop.parse(null), isNull);
      expect(ServiceStop.parse(''), isNull);
      expect(ServiceStop.parse('something_new'), ServiceStop.other);
    });

    test('only the user stopping it is expected', () {
      expect(ServiceStop.user.unexpected, isFalse);
      expect(ServiceStop.system.unexpected, isTrue);
      expect(ServiceStop.revoked.unexpected, isTrue);
      expect(ServiceStop.gaveUp.unexpected, isTrue);
    });
  });

  group('ServiceState.fromMap', () {
    test('reads a stop the system made, kept while off', () {
      final s = ServiceState.fromMap({
        'on': false,
        'connected': false,
        'stop_reason': 'system',
        'stop_detail': '',
        'stop_at': 1700000000000,
        'reconnect_attempt': 0,
        'reconnect_max': 8,
        'waiting_for_network': false,
      });
      expect(s.on, isFalse);
      expect(s.stop, ServiceStop.system);
      expect(s.stoppedAt, DateTime.fromMillisecondsSinceEpoch(1700000000000));
      expect(s.stoppedUnexpectedly, isTrue);
      expect(s.reconnecting, isFalse);
    });

    test('the user turning it off is not unexpected', () {
      final s = ServiceState.fromMap({'on': false, 'stop_reason': 'user'});
      expect(s.stoppedUnexpectedly, isFalse);
    });

    test('never connected while off, whatever the map says', () {
      final s = ServiceState.fromMap({'on': false, 'connected': true});
      expect(s.connected, isFalse);
    });

    test('reads the retries spent while reconnecting', () {
      final s = ServiceState.fromMap({
        'on': true,
        'connected': false,
        'reconnect_attempt': 3,
        'reconnect_max': 8,
      });
      expect(s.reconnecting, isTrue);
      expect(s.reconnectAttempt, 3);
      expect(s.reconnectMax, 8);
      expect(s.stoppedUnexpectedly, isFalse);
    });

    test('a connected service is not reconnecting', () {
      final s = ServiceState.fromMap({
        'on': true,
        'connected': true,
        'reconnect_attempt': 2,
      });
      expect(s.reconnecting, isFalse);
    });

    test('tolerates missing and odd values', () {
      final s = ServiceState.fromMap({
        'stop_at': 0,
        'reconnect_attempt': 2.0,
        'waiting_for_network': 'yes',
      });
      expect(s.on, isFalse);
      expect(s.stop, isNull);
      expect(s.stoppedAt, isNull);
      expect(s.reconnectAttempt, 2);
      expect(s.waitingForNetwork, isFalse);
    });
  });

  group('AndroidCore.serviceState', () {
    test('asks the service channel', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'serviceState');
        return {
          'on': false,
          'connected': false,
          'stop_reason': 'gave_up',
          'stop_detail': '8',
          'stop_at': 1,
          'reconnect_attempt': 0,
          'reconnect_max': 8,
          'waiting_for_network': false,
        };
      });
      final s = await AndroidCore.serviceState();
      expect(s?.stop, ServiceStop.gaveUp);
      expect(s?.stopDetail, '8');
    });

    test('null when Android cannot be asked', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'error');
      });
      expect(await AndroidCore.serviceState(), isNull);
    });

    test(
      'applyTunnelSettings calls the service and tolerates an error',
      () async {
        final calls = <String>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          throw PlatformException(code: 'off');
        });
        await AndroidCore.applyTunnelSettings();
        expect(calls, ['applyTunnelSettings']);
      },
    );
  });
}
