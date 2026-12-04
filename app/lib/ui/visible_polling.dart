import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Whether the app is in front (resumed or inactive, not hidden or
/// paused), from Android's lifecycle. One observer for the whole app.
class AppVisibility with WidgetsBindingObserver {
  AppVisibility._() {
    WidgetsBinding.instance.addObserver(this);
    final s = WidgetsBinding.instance.lifecycleState;
    foreground.value = s == null || _shown(s);
  }

  static AppVisibility? _instance;

  /// Starts watching (once) and gives the notifier.
  static ValueNotifier<bool> get notifier =>
      (_instance ??= AppVisibility._()).foreground;

  final foreground = ValueNotifier<bool>(true);

  static bool _shown(AppLifecycleState s) =>
      s == AppLifecycleState.resumed || s == AppLifecycleState.inactive;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground.value = _shown(state);
  }
}

/// A page's periodic read that runs only while the page is shown (its
/// TickerMode is on: the selected tab, the top route) and the app is in
/// front. It reads once at once when it starts again, so nothing on screen
/// is stale when the user comes back.
mixin VisiblePolling<T extends StatefulWidget> on State<T> {
  Timer? _pollTimer;
  bool _tickerOn = true;
  bool _listening = false;

  /// How often [poll] runs while visible.
  Duration get pollEvery;

  /// The read; called at once when polling (re)starts, then every
  /// [pollEvery].
  void poll();

  /// Whether the poll runs now: the page is shown and the app in front.
  bool get polling => _pollTimer != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_listening) {
      _listening = true;
      AppVisibility.notifier.addListener(_sync);
    }
    _tickerOn = TickerMode.valuesOf(context).enabled;
    _sync();
  }

  void _sync() {
    if (!mounted) return;
    final want = _tickerOn && AppVisibility.notifier.value;
    if (want && _pollTimer == null) {
      _pollTimer = Timer.periodic(pollEvery, (_) => poll());
      poll();
    } else if (!want && _pollTimer != null) {
      _pollTimer!.cancel();
      _pollTimer = null;
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _pollTimer = null;
    if (_listening) AppVisibility.notifier.removeListener(_sync);
    super.dispose();
  }
}
