/// Connection profiles: named sets of the engine's real settings. Each one
/// changes only settings the Go core reads today (config.go), through the
/// same config the Settings pages save; nothing is a label alone.
///
/// Left out because the core has no setting for them yet (they need a Go
/// change): the HTTP/2 stream window, hev-socks5-tunnel's timeouts, the
/// keepalive interval, and any congestion or QoS control.
enum ProfileId { browsing, gaming, download }

/// One setting a profile sets: where it lives in config.json and its value.
class ProfileSetting {
  const ProfileSetting(this.path, this.value);
  final List<String> path;
  final Object value;

  String get key => path.join('.');
}

class ConnectionProfile {
  const ConnectionProfile(this.id, this.settings, {this.smartLocation = false});

  final ProfileId id;
  final List<ProfileSetting> settings;

  /// Also picks the location with the best Smart score (delay, its
  /// variation, failed tests and connection history).
  final bool smartLocation;

  /// Whether applying it restarts the engine (a proxy.* setting changes),
  /// which drops the open connections for a moment.
  bool restartsFor(Map<String, Object?> config) => [
    for (final c in changes(config))
      if (c.setting.path.first == 'proxy') c,
  ].isNotEmpty;

  /// What applying it would change in [config]: each setting whose value
  /// differs, with the value it has now (null when unset: the default).
  List<ProfileChange> changes(Map<String, Object?> config) => [
    for (final s in settings)
      if (_get(config, s.path) != s.value)
        ProfileChange(s, _get(config, s.path)),
  ];

  /// [config] already has every setting of this profile.
  bool matches(Map<String, Object?> config) => changes(config).isEmpty;

  /// Writes the profile's settings into [config].
  void applyTo(Map<String, Object?> config) {
    for (final s in settings) {
      _set(config, s.path, s.value);
    }
  }
}

class ProfileChange {
  const ProfileChange(this.setting, this.before);
  final ProfileSetting setting;
  final Object? before;
}

/// The engine's own defaults for the settings below (config.go Default):
/// an unset value means these.
const profileDefaults = {
  'proxy.transport': 'h2',
  'proxy.ip_version': 'auto',
  'proxy.upstream_connections': 1,
  'tun.quic': false,
};

const connectionProfiles = [
  // The engine's defaults: one HTTP/2 session, the address family the
  // engine picks, apps' QUIC refused so they use TCP at once.
  ConnectionProfile(ProfileId.browsing, [
    ProfileSetting(['proxy', 'transport'], 'h2'),
    ProfileSetting(['proxy', 'ip_version'], 'auto'),
    ProfileSetting(['proxy', 'upstream_connections'], 1),
    ProfileSetting(['tun', 'quic'], false),
  ]),
  // Low delay: games' and calls' QUIC (UDP 443) carried instead of
  // refused, IPv4 and IPv6 tried together for the quickest connect, two
  // sessions so one busy stream does not hold up another, and the
  // location with the best Smart score. The transport is left as it is:
  // HTTP/3 needs UDP, which many networks in Iran block.
  ConnectionProfile(ProfileId.gaming, [
    ProfileSetting(['proxy', 'ip_version'], 'dual'),
    ProfileSetting(['proxy', 'upstream_connections'], 2),
    ProfileSetting(['tun', 'quic'], true),
  ], smartLocation: true),
  // Throughput: four parallel HTTP/2 sessions to Mozilla spread big
  // transfers; QUIC refused so downloads use TCP through the sessions.
  ConnectionProfile(ProfileId.download, [
    ProfileSetting(['proxy', 'transport'], 'h2'),
    ProfileSetting(['proxy', 'upstream_connections'], 4),
    ProfileSetting(['tun', 'quic'], false),
  ]),
];

ConnectionProfile profileById(ProfileId id) =>
    connectionProfiles.firstWhere((p) => p.id == id);

/// The profile [config] matches, or null (the user's own mix).
ProfileId? currentProfile(Map<String, Object?> config) {
  for (final p in connectionProfiles) {
    if (p.matches(config)) return p.id;
  }
  return null;
}

Object? _get(Map<String, Object?> config, List<String> path) {
  Object? v = config;
  for (final k in path) {
    if (v is! Map) return profileDefaults[path.join('.')];
    v = v[k];
  }
  if (v == null) return profileDefaults[path.join('.')];
  // JSON numbers may come back as doubles.
  if (v is double && v == v.roundToDouble()) return v.toInt();
  return v;
}

void _set(Map<String, Object?> config, List<String> path, Object value) {
  var m = config;
  for (final k in path.take(path.length - 1)) {
    final next = m[k];
    // Always copy into a fresh Map<String, Object?>. Dart generics are
    // covariant, so a Map<String, String> (e.g. {'listen': '...'}) passes
    // `is Map<String, Object?>` yet throws when an int is written into it;
    // a Map<dynamic, dynamic> from JSON fails the check and would be
    // replaced, losing its keys. Copying keeps every key in both cases.
    final created = <String, Object?>{
      if (next is Map)
        for (final e in next.entries) e.key.toString(): e.value,
    };
    m[k] = created;
    m = created;
  }
  m[path.last] = value;
}
