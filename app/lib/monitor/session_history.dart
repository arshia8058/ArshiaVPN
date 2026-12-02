import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'core_controller.dart';
import 'models.dart';

/// One connection: when it started and ended, and the server location it
/// used. Nothing sensitive is kept: no IP address, account, or traffic.
class HistoryEntry {
  HistoryEntry({
    required this.start,
    this.end,
    required this.country,
    required this.countryName,
    this.city = '',
    this.transport = '',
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
  );

  final DateTime start;
  DateTime? end;
  String country;
  String countryName;
  String city;
  String transport;

  Duration get duration => (end ?? DateTime.now()).difference(start).abs();

  Map<String, Object?> toJson() => {
    'start': start.millisecondsSinceEpoch,
    if (end != null) 'end': end!.millisecondsSinceEpoch,
    'country': country,
    'country_name': countryName,
    if (city.isNotEmpty) 'city': city,
    if (transport.isNotEmpty) 'transport': transport,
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
        _end(at);
        _start(s, at);
      } else {
        if (current.country.isEmpty && country.isNotEmpty) {
          _describe(current, s);
          notifyListeners();
        }
        _saveSoon(at);
      }
      return;
    }
    if (current == null) return;
    if (s == null || !s.proxyOn) {
      _end(at);
      return;
    }
    final since = _unconfirmedSince ??= at;
    if (at.difference(since) >= grace) _end(since);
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
      ..transport = proxy?.transport ?? '';
  }

  void _end(DateTime at) {
    final e = _current;
    if (e == null) return;
    e.end = at.isBefore(e.start) ? e.start : at;
    _current = null;
    _unconfirmedSince = null;
    notifyListeners();
    _save(at);
  }

  void _saveSoon(DateTime at) {
    if (at.difference(_savedAt) > const Duration(seconds: 30)) _save(at);
  }

  Future<void> _save(DateTime at) async {
    _savedAt = at;
    final file = _file;
    if (file == null) return;
    try {
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(
        jsonEncode({
          'version': 1,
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
