import 'dart:async';

import 'package:flutter/foundation.dart';

import '../engine/core_controller.dart';
import '../engine/models.dart';
import '../storage/prefs.dart';
import 'smart_select.dart';

/// Mozilla's locations as the core lists them, with the latest real delay
/// test. A location is a country; [Location.cities] are its cities.
class ServerCatalog extends ChangeNotifier {
  ServerCatalog(this.core, this.prefs);

  final CoreController core;
  final UserPrefs prefs;
  final SmartSelector selector = const SmartSelector();

  List<Location> locations = const [];
  DateTime? pingedAt;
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

  List<SmartScore> get ranking => selector.rank(locations, prefs.outcomes);
  SmartScore? get best => selector.best(locations, prefs.outcomes);

  Future<void> load() async {
    if (loading) return;
    loading = true;
    _notify();
    try {
      final list = await core.call((api) => api.locations());
      locations = list.locations;
      pingedAt = list.pingedAt;
      error = null;
    } catch (e) {
      error = '$e';
    } finally {
      loading = false;
      _notify();
    }
  }

  /// Measures the real delay of [codes] (all when empty) through Mozilla.
  Future<void> ping([List<String> codes = const []]) async {
    if (pinging) return;
    pinging = true;
    pending = {
      for (final l in (codes.isEmpty ? countries : locations))
        if (codes.isEmpty || codes.contains(l.code)) l.code,
    };
    _notify();
    final done = Completer<void>();
    try {
      final api = core.api;
      if (api == null) throw StateError('core');
      _ping = api
          .pingLocationsLive(codes, fresh: true)
          .listen(
            (e) {
              if (e.type == 'location' && e.location != null) {
                _merge(e.location!);
                pending.remove(e.location!.code);
              } else if (e.type == 'result' && e.result != null) {
                for (final l in e.result!.locations) {
                  _merge(l);
                }
                pingedAt = e.result!.pingedAt ?? DateTime.now();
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
      _ping = null;
      pinging = false;
      pending = {};
      _notify();
    }
  }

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

  void cancelPing() => _ping?.cancel().then((_) {
    pinging = false;
    pending = {};
    _notify();
  });

  /// Uses [code] ('' for Mozilla's recommended one): the core restarts the
  /// proxy there. [smart] marks the app's own Smart choice.
  Future<void> choose(String code, {bool smart = false}) async {
    await core.setLocation(code);
    prefs.update(smart: smart);
    if (code.isNotEmpty) prefs.addRecent(code);
  }

  /// Measures every location, then uses the best one; null when none was
  /// reached (the choice stays as it was).
  Future<SmartScore?> chooseSmart() async {
    await ping();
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
