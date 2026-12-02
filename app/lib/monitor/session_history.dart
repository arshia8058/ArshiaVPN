import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../engine/core_controller.dart';
import '../engine/engine_path.dart';
import '../engine/models.dart';

/// Why a connection ended, as far as the app can tell.
abstract final class EndReason {
  /// The user turned the VPN off (the app, the tile, the notification).
  static const user = 'user';

  /// The phone lost its network and the connection was not confirmed again.
  static const network = 'network';

  /// The engine gave up connecting (its failure code is not kept).
  static const failed = 'failed';

  /// The connection stopped being confirmed for another reason.
  static const lost = 'lost';

  /// Another location was chosen: the next connection began.
  static const switched = 'switched';

  /// The app was closed while connected; the end is when it was last seen.
  static const unknown = 'unknown';
}

/// One connection: when it started and ended, the server location it
/// used, why it ended and how many bytes went through it. Nothing about
/// what was visited is kept: no IP address, account, or destination.
class HistoryEntry {
  HistoryEntry({
    required this.start,
    this.end,
    required this.country,
    required this.countryName,
    this.city = '',
    this.transport = '',
    this.engine = '',
    this.reason = '',
    this.bytesDown = 0,
    this.bytesUp = 0,
  });

  factory HistoryEntry.fromJson(Map<String, Object?> j) => HistoryEntry(
    start: DateTime.fromMillisecondsSinceEpoch((j['start'] as num).toInt()),
    end: j['end'] is num
        ? DateTime.fromMillisecondsSinceEpoch((j['end']! as num).toInt())
        : null,
    country: j['country'] as String? ?? '',
    countryName: j['country_name'] as String? ?? '',
    city: j['city'] as String? ?? '',
    transport: j['transport'] as String? ?? '',
    engine: j['engine'] as String? ?? '',
    reason: j['reason'] as String? ?? '',
    bytesDown: (j['down'] as num?)?.toInt() ?? 0,
    bytesUp: (j['up'] as num?)?.toInt() ?? 0,
  );

  final DateTime start;
  DateTime? end;
  String country;
  String countryName;
  String city;
  String transport;

  /// What carried it (EngineUsed): Mozilla directly, or Mozilla through the
  /// WARP backup for all or part of it. Empty in entries older than 2.1.
  String engine;

  bool get viaWarp => engine == EngineUsed.mozillaViaWarp;

  /// Why it ended (EndReason), empty while it runs.
  String reason;

  /// Bytes through the VPN during the connection (the engine's counters).
  int bytesDown;
  int bytesUp;

  Duration get duration => (end ?? DateTime.now()).difference(start).abs();

  Map<String, Object?> toJson() => {
    'start': start.millisecondsSinceEpoch,
    if (end != null) 'end': end!.millisecondsSinceEpoch,
    'country': country,
    'country_name': countryName,
    if (city.isNotEmpty) 'city': city,
    if (transport.isNotEmpty) 'transport': transport,
    if (engine.isNotEmpty) 'engine': engine,
    if (reason.isNotEmpty) 'reason': reason,
    if (bytesDown > 0) 'down': bytesDown,
    if (bytesUp > 0) 'up': bytesUp,
  };
}

/// Whether the core reports a working connection, exactly as the home
/// page decides it on the phone: the proxy is on and running, and a
/// connection test since it started (and since the last network change)
/// passed. Never true on the app's own guess.
bool coreReportsConnected(CoreController core) {
  final s = core.status;
  if (s == null || !core.connected) return false;
  return s.proxyOn &&
      s.state.phase == Phase.running &&
      !s.connectPending &&
      !s.noNetwork &&
      // Through the WARP backup, only while WARP has its tunnel: a lost one
      // carries nothing until WARP finds another.
      !s.warpSearching &&
      s.confirmedBy(core.lastTest);
}

/// The local connection history, kept in the app's data folder
/// (arshia_history.json, at most [maxEntries]). It follows the core's
/// status while the app runs: a connection starts when the core first
/// reports it connected and ends when the proxy goes off, or after the
/// core has not confirmed it for [grace] (a network change re-tests the
/// connection, which is not a new one).
class ConnectionHistory extends ChangeNotifier {
  ConnectionHistory._(this._file, this.entries);

  static const maxEntries = 300;
  static const grace = Duration(seconds: 20);

  /// The history the app uses; null until [load] finished (and in tests).
  static ConnectionHistory? instance;

  final File? _file;
  final List<HistoryEntry> entries;
  HistoryEntry? _current;
  DateTime? _unconfirmedSince;
  DateTime _savedAt = DateTime.fromMillisecondsSinceEpoch(0);
  CoreController? _core;

  /// The connection in progress, newest first in [entries] too.
  HistoryEntry? get current => _current;

  /// A history in memory only, not saved (tests, or before [load]).
  factory ConnectionHistory.memory([List<HistoryEntry>? entries]) =>
      ConnectionHistory._(null, entries ?? []);

  static Future<ConnectionHistory> load(String dataDir) async {
    final file = File('$dataDir${Platform.pathSeparator}arshia_history.json');
    final entries = <HistoryEntry>[];
    try {
      if (await file.exists()) {
        final j = jsonDecode(await file.readAsString());
        if (j is Map<String, Object?> && j['entries'] is List) {
          for (final e in j['entries']! as List) {
            if (e is Map<String, Object?> && e['start'] is num) {
              entries.add(HistoryEntry.fromJson(e));
            }
          }
          // A connection the app did not see end (the app was closed):
          // it ended at the last moment the app saw it.
          final seen = j['last_seen'];
          for (final e in entries) {
            if (e.end == null && e.reason.isEmpty) e.reason = EndReason.unknown;
            e.end ??= seen is num
                ? DateTime.fromMillisecondsSinceEpoch(seen.toInt())
                : e.start;
          }
        }
      }
    } catch (_) {
      // A damaged file starts a new history.
    }
    entries.sort((a, b) => b.start.compareTo(a.start));
    return instance = ConnectionHistory._(file, entries);
  }

  /// Follows [core] from now on.
  void attach(CoreController core) {
    _core?.removeListener(_onCore);
    _core = core..addListener(_onCore);
  }

  void _onCore() {
    final core = _core;
    if (core != null) {
      observe(core.status, connected: coreReportsConnected(core));
    }
  }

  /// Takes one status into the history.
  @visibleForTesting
  void observe(CoreStatus? s, {required bool connected, DateTime? now}) {
    final at = now ?? DateTime.now();
    _count(s);
    final proxy = s?.proxy;
    final country = proxy?.countryCode ?? s?.exit?.countryCode ?? '';
    final current = _current;
    if (connected) {
      _unconfirmedSince = null;
      if (current == null) {
        _start(s, at);
      } else if (country.isNotEmpty &&
          current.country.isNotEmpty &&
          country.toLowerCase() != current.country.toLowerCase()) {
        // Another location: one connection ends, the next begins.
        _end(at, EndReason.switched);
        _start(s, at);
      } else {
        if (current.country.isEmpty && country.isNotEmpty) {
          _describe(current, s);
          notifyListeners();
        } else if ((s?.warpActive ?? false) && !current.viaWarp) {
          // The WARP backup took over during the connection.
          current.engine = EngineUsed.mozillaViaWarp;
          notifyListeners();
        }
        _saveSoon(at);
      }
      return;
    }
    if (current == null) return;
    if (s == null || !s.proxyOn) {
      final byUser =
          _userOffAt != null && at.difference(_userOffAt!) < _userOffWindow;
      _end(
        at,
        byUser
            ? EndReason.user
            : (s?.connectFailure.isNotEmpty ?? false)
            ? EndReason.failed
            : EndReason.user,
      );
      return;
    }
    final since = _unconfirmedSince ??= at;
    if (at.difference(since) >= grace) {
      _end(since, s.noNetwork ? EndReason.network : EndReason.lost);
    }
  }

  /// The user asked to disconnect: the end that follows is theirs.
  void markUserDisconnect([DateTime? at]) => _userOffAt = at ?? DateTime.now();
  DateTime? _userOffAt;
  static const _userOffWindow = Duration(seconds: 30);

  /// The engine's byte counters at the last status, to add what went
  /// through since to the connection in progress. They start again from
  /// zero when the proxy restarts, which counts as nothing new.
  int? _lastDown, _lastUp;

  void _count(CoreStatus? s) {
    final t = s?.traffic;
    if (t == null) {
      _lastDown = _lastUp = null;
      return;
    }
    final e = _current;
    if (e != null && _lastDown != null && _lastUp != null) {
      if (t.down >= _lastDown!) e.bytesDown += t.down - _lastDown!;
      if (t.up >= _lastUp!) e.bytesUp += t.up - _lastUp!;
    }
    _lastDown = t.down;
    _lastUp = t.up;
  }

  void _start(CoreStatus? s, DateTime at) {
    final e = HistoryEntry(start: at, country: '', countryName: '');
    _describe(e, s);
    _current = e;
    entries.insert(0, e);
    if (entries.length > maxEntries) {
      entries.removeRange(maxEntries, entries.length);
    }
    notifyListeners();
    _save(at);
  }

  void _describe(HistoryEntry e, CoreStatus? s) {
    final proxy = s?.proxy;
    e
      ..country = (proxy?.countryCode.isNotEmpty ?? false)
          ? proxy!.countryCode
          : s?.exit?.countryCode ?? ''
      ..countryName = (proxy?.countryName.isNotEmpty ?? false)
          ? proxy!.countryName
          : s?.exit?.countryName ?? ''
      ..city = (proxy?.cityName.isNotEmpty ?? false)
          ? proxy!.cityName
          : s?.exit?.city ?? ''
      ..transport = proxy?.transport ?? ''
      ..engine = (s?.warpActive ?? false) || e.viaWarp
          ? EngineUsed.mozillaViaWarp
          : EngineUsed.mozilla;
  }

  void _end(DateTime at, String reason) {
    final e = _current;
    if (e == null) return;
    e.end = at.isBefore(e.start) ? e.start : at;
    e.reason = reason;
    _userOffAt = null;
    _current = null;
    _unconfirmedSince = null;
    notifyListeners();
    _save(at);
  }

  void _saveSoon(DateTime at) {
    if (at.difference(_savedAt) > const Duration(seconds: 30)) _save(at);
  }

  /// The write in progress: saves run one after another, so two never
  /// write the same temporary file at once.
  Future<void> _saving = Future.value();

  Future<void> _save(DateTime at) {
    _savedAt = at;
    if (_file == null) return Future.value();
    return _saving = _saving.then((_) => _write(at));
  }

  Future<void> _write(DateTime at) async {
    final file = _file;
    if (file == null) return;
    try {
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(
        jsonEncode({
          'version': 2,
          'last_seen': at.millisecondsSinceEpoch,
          'entries': [for (final e in entries) e.toJson()],
        }),
        flush: true,
      );
      await tmp.rename(file.path);
    } catch (_) {
      // The history is a convenience; a failed write is not an error.
    }
  }

  /// Removes every finished connection (the one in progress stays).
  Future<void> clear() async {
    entries.removeWhere((e) => !identical(e, _current));
    notifyListeners();
    await _save(DateTime.now());
  }

  /// Total time connected in [entries].
  Duration get total =>
      entries.fold(Duration.zero, (sum, e) => sum + e.duration);
}
