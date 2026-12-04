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

/// A [ListenableBuilder] that does not rebuild while its subtree is not
/// shown (a tab in the IndexedStack that is not selected, a route under
/// another): a change then is noted and the builder runs once when it is
/// shown again. Tabs kept alive this way no longer rebuild on every status
/// poll.
class ShownListenableBuilder extends StatefulWidget {
  const ShownListenableBuilder({
    super.key,
    required this.listenable,
    required this.builder,
    this.child,
  });

  final Listenable listenable;
  final TransitionBuilder builder;
  final Widget? child;

  @override
  State<ShownListenableBuilder> createState() => _ShownListenableBuilderState();
}

class _ShownListenableBuilderState extends State<ShownListenableBuilder> {
  bool _dirty = false;
  bool _shown = true;

  @override
  void initState() {
    super.initState();
    widget.listenable.addListener(_changed);
  }

  @override
  void didUpdateWidget(ShownListenableBuilder old) {
    super.didUpdateWidget(old);
    if (old.listenable != widget.listenable) {
      old.listenable.removeListener(_changed);
      widget.listenable.addListener(_changed);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shown = TickerMode.valuesOf(context).enabled;
    // Becoming shown rebuilds anyway (this dependency changed).
    if (_shown) _dirty = false;
  }

  void _changed() {
    if (!mounted) return;
    if (_shown) {
      setState(() {});
    } else {
      _dirty = true;
    }
  }

  /// Whether a change waits for the subtree to be shown (for tests).
  @visibleForTesting
  bool get dirty => _dirty;

  @override
  void dispose() {
    widget.listenable.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, widget.child);
}

/// A part of a [Listenable] (the core's status, say) as its own notifier:
/// it notifies only when [select]'s value changes (records compare by
/// value), so a widget that needs a few fields does not rebuild on every
/// poll.
class Selected<L extends Listenable, T> extends ValueNotifier<T> {
  Selected(this.source, this.select) : super(select(source)) {
    source.addListener(_update);
  }

  final L source;
  final T Function(L source) select;

  void _update() => value = select(source);

  @override
  void dispose() {
    source.removeListener(_update);
    super.dispose();
  }
}
