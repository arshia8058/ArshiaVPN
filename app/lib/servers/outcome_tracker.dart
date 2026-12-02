import '../engine/core_controller.dart';
import '../monitor/session_history.dart';
import '../storage/prefs.dart';

/// Counts, per location, the connections that were confirmed and those the
/// engine gave up: the "success history" of Smart selection. Only what the
/// engine itself reported is counted.
class OutcomeTracker {
  OutcomeTracker(this.core, this.prefs) {
    core.addListener(_onCore);
  }

  final CoreController core;
  final UserPrefs prefs;
  bool _wasConnected = false;
  String _lastFailure = '';

  void _onCore() {
    final s = core.status;
    if (s == null) return;
    final connected = coreReportsConnected(core);
    final place = (s.proxy?.countryCode.isNotEmpty ?? false)
        ? s.proxy!.countryCode
        : s.selection;
    if (connected && !_wasConnected && place.isNotEmpty) {
      prefs.recordOutcome(place, ok: true);
    }
    _wasConnected = connected;
    final failure = s.connectFailure;
    if (failure.isNotEmpty && failure != _lastFailure) {
      final chosen = s.selection;
      if (chosen.isNotEmpty && chosen.length == 2) {
        prefs.recordOutcome(chosen, ok: false);
      }
    }
    _lastFailure = failure;
  }

  void dispose() => core.removeListener(_onCore);
}
