import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../servers/connection_profiles.dart';
import 'app.dart';
import 'components.dart';
import 'strings.dart';
import 'theme.dart';

String profileName(S s, ProfileId id) => switch (id) {
  ProfileId.browsing => s.profileBrowsing,
  ProfileId.gaming => s.profileGaming,
  ProfileId.download => s.profileDownload,
};

String _hint(S s, ProfileId id) => switch (id) {
  ProfileId.browsing => s.profileBrowsingHint,
  ProfileId.gaming => s.profileGamingHint,
  ProfileId.download => s.profileDownloadHint,
};

String _settingName(S s, ProfileSetting x) => switch (x.key) {
  'proxy.transport' => s.settingTransport,
  'proxy.ip_version' => s.settingIpVersion,
  'proxy.upstream_connections' => s.settingSessions,
  'tun.quic' => s.settingQuic,
  _ => x.key,
};

String _value(S s, Object? v) => switch (v) {
  true => s.valueOn,
  false => s.valueOff,
  final String t => t.toUpperCase(),
  null => '—',
  _ => s.n('$v'),
};

/// The three profiles, each with exactly what it changes in the engine's
/// settings, read from the engine now.
class ConnectionProfilesPage extends StatefulWidget {
  const ConnectionProfilesPage({super.key});

  @override
  State<ConnectionProfilesPage> createState() => _ConnectionProfilesPageState();
}

class _ConnectionProfilesPageState extends State<ConnectionProfilesPage> {
  Map<String, Object?>? _config;
  bool _failed = false;
  ProfileId? _applying;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_config == null && !_failed) unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final c = await ArshiaScope.of(context).core.settings();
      if (mounted) setState(() => _config = c);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _apply(ConnectionProfile p) async {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    final messenger = ScaffoldMessenger.of(context);
    tapFeedback(app.prefs.haptics);
    setState(() => _applying = p.id);
    try {
      await app.core.editSettings(p.applyTo);
      if (p.smartLocation) await app.catalog.chooseSmart();
      messenger.showSnackBar(
        SnackBar(content: Text(s.profileApplied(profileName(s, p.id)))),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) {
        setState(() => _applying = null);
        await _load();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final config = _config;
    return Scaffold(
      appBar: AppBar(title: Text(s.profiles)),
      body: SafeArea(
        top: false,
        child: config == null
            ? Center(
                child: _failed
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(s.settingsUnavailable),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: () {
                                setState(() => _failed = false);
                                unawaited(_load());
                              },
                              child: Text(s.retry),
                            ),
                          ],
                        ),
                      )
                    : Semantics(
                        label: s.loadingSettings,
                        child: const CircularProgressIndicator(),
                      ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  for (final p in connectionProfiles)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _ProfileCard(
                        profile: p,
                        config: config,
                        busy: _applying != null,
                        applying: _applying == p.id,
                        onApply: () => unawaited(_apply(p)),
                      ),
                    ),
                  Text(
                    s.profileNote,
                    style: const TextStyle(
                      color: Palette.textMuted,
                      fontSize: 12.5,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.profile,
    required this.config,
    required this.busy,
    required this.applying,
    required this.onApply,
  });

  final ConnectionProfile profile;
  final Map<String, Object?> config;
  final bool busy, applying;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final accent = AccentScope.of(context);
    final changes = profile.changes(config);
    final active = changes.isEmpty;
    final name = profileName(s, profile.id);
    return GlassCard(
      key: ValueKey('profile-${profile.id.name}'),
      highlight: active,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (active)
                StatusPill(label: s.profileActive, color: accent.bright),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _hint(s, profile.id),
            style: const TextStyle(color: Palette.textSoft, fontSize: 13),
          ),
          const SizedBox(height: 10),
          Text(
            s.profileChanges,
            style: const TextStyle(color: Palette.textMuted, fontSize: 12.5),
          ),
          for (final x in profile.settings)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _settingName(s, x),
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  Text(
                    _change(s, x, changes),
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontSize: 13,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          if (profile.smartLocation)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                s.profileSmartStep,
                style: const TextStyle(fontSize: 13),
              ),
            ),
          const SizedBox(height: 10),
          if (!active && profile.restartsFor(config))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                s.profileRestart,
                style: const TextStyle(color: Palette.amber, fontSize: 12.5),
              ),
            ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: FilledButton(
              onPressed: busy || (active && !profile.smartLocation)
                  ? null
                  : onApply,
              child: applying
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      active && !profile.smartLocation
                          ? s.profileActive
                          : s.profileApply,
                    ),
            ),
          ),
        ],
      ),
    );
  }

  /// "H3 → H2" for a change, the value alone when it is already set.
  String _change(S s, ProfileSetting x, List<ProfileChange> changes) {
    final c = changes.where((c) => c.setting.key == x.key).firstOrNull;
    if (c == null) return _value(s, x.value);
    return '${_value(s, c.before)} → ${_value(s, x.value)}';
  }
}
