import 'dart:async';

import 'package:flutter/foundation.dart';

import '../engine/core_controller.dart';
import '../engine/models.dart';
import '../storage/prefs.dart';
import 'quality.dart';
import 'smart_select.dart';

/// Mozilla's locations as the core lists them, with the latest real delay
/// test. A location is a country; [Location.cities] are its cities.
class ServerCatalog extends ChangeNotifier {
  ServerCatalog(this.core, this.prefs, {QualityBook? book, this.now = _now})
    : book = book ?? QualityBook();

  final CoreController core;
  final UserPrefs prefs;
  final SmartSelector selector = const SmartSelector();

  /// The session's delay tests, by location: jitter, loss, and when each
  /// was last measured (Smart skips a new test within its TTL).
  final QualityBook book;
  final DateTime Function() now;
  static DateTime _now() => DateTime.now();

  List<Location> locations = const [];
  DateTime? pingedAt;

  /// The last measurement went through WARP.
  bool pingedThroughWarp = false;
  bool loading = false;
  String? error;

  /// The delay test is running; [pending] are the codes not measured yet.
  bool pinging = false;
  Set<String> pending = {};
  StreamSubscription<PingEvent>? _ping;
  bool _disposed = false;

  Location? byCode(String code) {
    final c = code.toUpperCase();
    for (final l in locations) {
      if (l.code.toUpperCase() == c) return l;
    }
    return null;
  }

  /// Country locations (not Mozilla's "recommended" pseudo-location).
  List<Location> get countries => [
    for (final l in locations)
      if (!l.recommended && l.code.toUpperCase() != 'REC') l,
  ];

  List<SmartScore> get ranking =>
      selector.rank(locations, prefs.outcomes, book: book, now: now());
  SmartScore? get best =>
      selector.best(locations, prefs.outcomes, book: book, now: now());

  LocationQuality quality(String code) => book.quality(code, now());

  Future<void> load() async {
    if (loading) return;
    loading = true;
    _notify();
    try {
      final list = await core.call((api) => api.locations());
      locations = list.locations;
      pingedAt = list.pingedAt;
      pingedThroughWarp = list.pingedThroughWarp;
      error = null;
    } catch (e) {
      error = '$e';
    } finally {
      loading = false;
      _notify();
    }
  }

  /// Measures the real delay of [codes] (all when empty) through Mozilla.
  /// Each answer is added to [book]; a run in which nothing answered is
  /// the network's failure and is not counted against the locations.
  Future<void> ping([List<String> codes = const []]) async {
    if (pinging) return;
    pinging = true;
    pending = {
      for (final l in (codes.isEmpty ? countries : locations))
        if (codes.isEmpty || codes.contains(l.code)) l.code,
    };
    _notify();
    final done = Completer<void>();
    _pingDone = done;
    final run = <String, int?>{};
    try {
      final api = core.api;
      if (api == null) throw StateError('core');
      _ping = api
          .pingLocationsLive(codes, fresh: true)
          .listen(
            (e) {
              if (e.type == 'location' && e.location != null) {
                _merge(e.location!);
                _note(run, e.location!);
                pending.remove(e.location!.code);
              } else if (e.type == 'result' && e.result != null) {
                for (final l in e.result!.locations) {
                  _merge(l);
                  _note(run, l);
                }
                pingedAt = e.result!.pingedAt ?? now();
                pingedThroughWarp = e.result!.pingedThroughWarp;
                pending.clear();
              }
              _notify();
            },
            onError: (Object e) {
              error = '$e';
              if (!done.isCompleted) done.complete();
            },
            onDone: () {
              if (!done.isCompleted) done.complete();
            },
          );
      await done.future;
    } catch (e) {
      error = '$e';
    } finally {
      if (run.isNotEmpty) book.addRun(run, now());
      if (identical(_pingDone, done)) _pingDone = null;
      _ping = null;
      pinging = false;
      pending = {};
      _notify();
    }
  }

  /// A fresh answer of this run; a figure carried over from an earlier
  /// test (cached) is not a new test.
  void _note(Map<String, int?> run, Location l) {
    if (l.cached || l.code.isEmpty) return;
    final code = l.code.toUpperCase();
    if (l.pingError.isNotEmpty) {
      run[code] = null;
    } else if (l.answered) {
      run[code] = l.pingMs;
    }
  }

  Completer<void>? _pingDone;

  /// Replaces the delay of the location [measured] names, keeping the
  /// list's own fields (name, cities) of that location.
  void _merge(Location measured) {
    final i = locations.indexWhere(
      (l) => l.code.toUpperCase() == measured.code.toUpperCase(),
    );
    if (i < 0) return;
    final old = locations[i];
    locations = [...locations]
      ..[i] = Location.fromJson({
        'code': old.code,
        'name': old.name,
        'city': old.city,
        'server': old.server,
        'recommended': old.recommended,
        'ping_ms': measured.pingMs,
        'ping_error': measured.pingError,
        'cached': measured.cached,
        'cities': [
          for (final c in old.cities) {'name': c},
        ],
      });
  }

  /// Stops the test under way. The waiting [ping] (and a Smart choice
  /// waiting on it) ends at once, so no button stays busy.
  Future<void> cancelPing() async {
    final sub = _ping;
    final done = _pingDone;
    _ping = null;
    if (sub != null || done != null) _cancelled = true;
    if (done != null && !done.isCompleted) done.complete();
    await sub?.cancel();
    pinging = false;
    pending = {};
    _notify();
  }

  /// The Smart choice was stopped by [cancelPing].
  bool _cancelled = false;

  /// Uses [code] ('' for Mozilla's recommended one): the core restarts the
  /// proxy there. [smart] marks the app's own Smart choice.
  Future<void> choose(String code, {bool smart = false}) async {
    await core.setLocation(code);
    prefs.update(smart: smart);
    if (code.isNotEmpty) prefs.addRecent(code);
  }

  /// Measures the locations not tested within the book's TTL (all of them
  /// when [force]), then uses the best one; null when none was reached or
  /// the test was stopped (the choice stays as it was).
  Future<SmartScore?> chooseSmart({bool force = false}) async {
    _cancelled = false;
    final codes = [for (final l in countries) l.code];
    final stale = force ? codes : book.stale(codes, now());
    if (stale.isNotEmpty || codes.isEmpty) {
      await ping(force || stale.length == codes.length ? const [] : stale);
      if (_cancelled) return null;
    }
    final pick = best;
    if (pick != null) await choose(pick.code, smart: true);
    return pick;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _ping?.cancel();
    super.dispose();
  }
}
