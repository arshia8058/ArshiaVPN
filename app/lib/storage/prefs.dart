import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// How a connection to a location went, counted on this phone only.
class Outcome {
  Outcome({this.ok = 0, this.failed = 0, this.lastAt});

  factory Outcome.fromJson(Map<String, Object?> j) => Outcome(
    // Wrong types (a hand-edited or damaged file) count as nothing.
    ok: j['ok'] is num ? (j['ok']! as num).toInt() : 0,
    failed: j['failed'] is num ? (j['failed']! as num).toInt() : 0,
    lastAt: j['last'] is num
        ? DateTime.fromMillisecondsSinceEpoch((j['last']! as num).toInt())
        : null,
  );

  int ok;
  int failed;
  DateTime? lastAt;

  int get total => ok + failed;

  Map<String, Object?> toJson() => {
    'ok': ok,
    'failed': failed,
    if (lastAt != null) 'last': lastAt!.millisecondsSinceEpoch,
  };
}

/// The accent colors the app offers, all within its dark look.
enum Accent { emerald, neon, jade, aqua }

/// ArshiaVPN's own preferences for the new interface: favorites, recents,
/// the accent, automation and the local success history of locations.
/// Kept as JSON in `arshia_prefs.json` in the app's data folder; the VPN's
/// settings belong to the core and the Android service.
class UserPrefs extends ChangeNotifier {
  UserPrefs({this.file});

  /// Where the preferences live; null keeps them in memory (tests).
  final File? file;

  static const maxRecents = 8;
  static const maxOutcomes = 200;

  List<String> favorites = [];
  List<String> recents = [];
  Accent accent = Accent.emerald;
  bool haptics = true;

  /// The location choice is the app's Smart selection (SmartSelector) rather
  /// than one the user picked or the core's own.
  bool smart = false;

  bool autoConnectOnLaunch = false;
  bool autoConnectUntrustedWifi = false;
  bool autoConnectMobileData = false;
  bool autoReconnect = true;

  /// Wi-Fi networks the user trusts: no auto-connect there.
  List<String> trustedSsids = [];

  /// Connection outcomes by location code (upper case).
  Map<String, Outcome> outcomes = {};

  Future<void> _tail = Future.value();

  static Future<UserPrefs> load(String dataDir) async {
    final p = UserPrefs(
      file: File('$dataDir${Platform.pathSeparator}arshia_prefs.json'),
    );
    try {
      final j = jsonDecode(await p.file!.readAsString());
      if (j is Map<String, Object?>) p._read(j);
    } on FileSystemException {
      // First start: defaults.
    } on FormatException {
      // A damaged file: defaults, rewritten on the next change.
    } catch (_) {
      // A value of the wrong type: never a start that fails every time.
      return UserPrefs(file: p.file);
    }
    return p;
  }

  void _read(Map<String, Object?> j) {
    List<String> strings(Object? v) => v is List
        ? [
            for (final s in v)
              if (s is String && s.isNotEmpty) s,
          ]
        : <String>[];
    favorites = strings(j['favorites']);
    recents = strings(j['recents']).take(maxRecents).toList();
    accent = Accent.values.asNameMap()[j['accent']] ?? Accent.emerald;
    haptics = j['haptics'] != false;
    smart = j['smart'] == true;
    autoConnectOnLaunch = j['auto_launch'] == true;
    autoConnectUntrustedWifi = j['auto_untrusted_wifi'] == true;
    autoConnectMobileData = j['auto_mobile_data'] == true;
    autoReconnect = j['auto_reconnect'] != false;
    trustedSsids = strings(j['trusted_ssids']);
    final o = j['outcomes'];
    if (o is Map<String, Object?>) {
      outcomes = {
        for (final e in o.entries)
          if (e.value is Map<String, Object?>)
            e.key.toUpperCase(): Outcome.fromJson(
              e.value! as Map<String, Object?>,
            ),
      };
    }
  }

  @visibleForTesting
  Map<String, Object?> toJson() => {
    'version': 1,
    'favorites': favorites,
    'recents': recents,
    'accent': accent.name,
    'haptics': haptics,
    'smart': smart,
    'auto_launch': autoConnectOnLaunch,
    'auto_untrusted_wifi': autoConnectUntrustedWifi,
    'auto_mobile_data': autoConnectMobileData,
    'auto_reconnect': autoReconnect,
    'trusted_ssids': trustedSsids,
    'outcomes': {for (final e in outcomes.entries) e.key: e.value.toJson()},
  };

  @visibleForTesting
  static UserPrefs fromJson(Map<String, Object?> j) => UserPrefs().._read(j);

  bool isFavorite(String code) => favorites.contains(code.toUpperCase());

  void toggleFavorite(String code) {
    final c = code.toUpperCase();
    favorites.contains(c) ? favorites.remove(c) : favorites.add(c);
    _changed();
  }

  /// Puts [code] first among the recent locations.
  void addRecent(String code) {
    final c = code.toUpperCase();
    if (c.isEmpty) return;
    recents
      ..remove(c)
      ..insert(0, c);
    if (recents.length > maxRecents) {
      recents.removeRange(maxRecents, recents.length);
    }
    _changed();
  }

  /// Counts a connection to [code] that worked ([ok]) or failed.
  void recordOutcome(String code, {required bool ok, DateTime? at}) {
    final c = code.toUpperCase();
    if (c.isEmpty) return;
    final o = outcomes.putIfAbsent(c, Outcome.new);
    ok ? o.ok++ : o.failed++;
    o.lastAt = at ?? DateTime.now();
    if (outcomes.length > maxOutcomes) {
      final oldest = outcomes.entries.toList()
        ..sort(
          (a, b) => (a.value.lastAt ?? DateTime(0)).compareTo(
            b.value.lastAt ?? DateTime(0),
          ),
        );
      outcomes.remove(oldest.first.key);
    }
    _changed();
  }

  void update({
    Accent? accent,
    bool? haptics,
    bool? smart,
    bool? autoConnectOnLaunch,
    bool? autoConnectUntrustedWifi,
    bool? autoConnectMobileData,
    bool? autoReconnect,
    List<String>? trustedSsids,
  }) {
    this.accent = accent ?? this.accent;
    this.haptics = haptics ?? this.haptics;
    this.smart = smart ?? this.smart;
    this.autoConnectOnLaunch = autoConnectOnLaunch ?? this.autoConnectOnLaunch;
    this.autoConnectUntrustedWifi =
        autoConnectUntrustedWifi ?? this.autoConnectUntrustedWifi;
    this.autoConnectMobileData =
        autoConnectMobileData ?? this.autoConnectMobileData;
    this.autoReconnect = autoReconnect ?? this.autoReconnect;
    this.trustedSsids = trustedSsids ?? this.trustedSsids;
    _changed();
  }

  void _changed() {
    notifyListeners();
    _tail = _tail.then((_) => _save());
  }

  /// Waits for the writes started so far (tests).
  Future<void> flush() => _tail;

  Future<void> _save() async {
    final f = file;
    if (f == null) return;
    try {
      await f.parent.create(recursive: true);
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(jsonEncode(toJson()), flush: true);
      await tmp.rename(f.path);
    } on FileSystemException {
      // Kept in memory until the app quits.
    }
  }
}
