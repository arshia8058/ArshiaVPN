import 'dart:async';

import 'package:flutter/foundation.dart';

import 'leak_test.dart';

/// Holds the last leak test and runs new ones, one at a time. A result
/// belongs to the connection it measured ([key]: the proxy's start and the
/// last network change); after the connection changes it is kept for the
/// details but no longer counts.
class LeakMonitor extends ChangeNotifier {
  LeakMonitor({LeakTester? tester})
    : _tester = tester ?? fakeTester ?? LeakTester();

  /// For tests: the tester every new monitor uses.
  @visibleForTesting
  static LeakTester? fakeTester;

  final LeakTester _tester;

  /// The latest finished test, of any connection.
  LeakResult? last;

  /// The connection [last] measured.
  String? lastKey;
  bool running = false;
  bool _disposed = false;

  /// The latest result when it measured the connection [key].
  LeakResult? resultFor(String? key) =>
      key != null && key == lastKey ? last : null;

  /// Runs the test through [proxy] for the connection [key]. A run under
  /// way is not started twice.
  Future<void> run({required String? proxy, required String? key}) async {
    if (running) return;
    running = true;
    _notify();
    try {
      final r = await _tester.run(proxy: proxy);
      last = r;
      lastKey = key;
    } catch (_) {
      // LeakTester answers nulls rather than throwing; nothing to keep.
    } finally {
      running = false;
      _notify();
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
