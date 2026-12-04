import '../engine/core_controller.dart';
import '../engine/models.dart';
import '../monitor/session_history.dart';
import '../storage/prefs.dart';

/// The connect failures that say something about the location: its server
/// refused or could not be reached. The network being down, the quota, the
/// sign-in, the account, the region and the user's own proxy are not the
/// location's fault and are never counted against it.
const locationFailures = {
  Failure.server,
  Failure.locationRefused,
  Failure.unreachable,
  Failure.refused,
};

/// Counts, per location, the connection attempts that were confirmed and
/// those the engine gave up for a reason of the location's: the "success
/// history" of Smart selection. An attempt is a connect the app saw start
/// (the user turned the VPN on or chose a location, or the engine reported
/// a pending connect); each is counted once. A reconnect after a network
/// change, or the app opening on a connection already up, is not counted.
class OutcomeTracker {
  OutcomeTracker(this.core, this.prefs) {
    _seenAttempts = core.connectAttempts;
    core.addListener(_onCore);
  }

  final CoreController core;
  final UserPrefs prefs;
  int _seenAttempts = 0;

  /// The location of the attempt under way; null when none is.
  String? _attempt;
  String _lastFailure = '';
  int _countedFrom = -1;
  DateTime? _staleProxy;
  bool _hadProxy = false;

  void _onCore() => observe(core.status, connected: coreReportsConnected(core));

  /// One look at the engine's status ([connected]: the app's strict rule).
  void observe(CoreStatus? s, {required bool connected}) {
    if (s == null) return;
    final attempts = core.connectAttempts;
    final started = attempts != _seenAttempts || s.connectPending;
    _seenAttempts = attempts;
    if (started && (_attempt == null || attempts != _countedFrom)) {
      _attempt = s.selection.length == 2 ? s.selection.toUpperCase() : '';
      _countedFrom = attempts;
      // Started while a connection was up (a new location chosen): only a
      // proxy that started again afterwards is this attempt's success.
      _staleProxy = connected ? s.proxy?.startedAt : null;
      _hadProxy = connected;
    }
    final failure = s.connectFailure;
    final attempt = _attempt;
    final newProxy =
        !_hadProxy ||
        (s.proxy?.startedAt != null && s.proxy!.startedAt != _staleProxy);
    if (attempt != null) {
      if (connected && newProxy) {
        final place = (s.proxy?.countryCode.isNotEmpty ?? false)
            ? s.proxy!.countryCode
            : attempt;
        if (place.isNotEmpty) prefs.recordOutcome(place, ok: true);
        _attempt = null;
      } else if (failure.isNotEmpty && failure != _lastFailure) {
        if (attempt.isNotEmpty && locationFailures.contains(failure)) {
          prefs.recordOutcome(attempt, ok: false);
        }
        _attempt = null;
      }
    }
    _lastFailure = failure;
  }

  void dispose() => core.removeListener(_onCore);
}
