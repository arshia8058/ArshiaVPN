import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_info.dart';
import '../engine/android_core.dart';
import '../engine/core_controller.dart';
import '../engine/app_updater.dart';
import '../l10n/app_localizations.dart';
import '../storage/prefs.dart';
import 'app.dart';
import 'automation_page.dart';
import 'components.dart';
import 'connection_profiles_page.dart';
import 'reset_settings.dart';
import 'settings_page.dart';
import 'split_tunnel_page.dart';
import 'strings.dart';
import 'theme.dart';
import 'visible_polling.dart';
import 'update_ui.dart';
import 'format.dart' show maskEmail;
import 'widgets.dart' show openLink;

/// Settings: the account, the connection, automation, appearance, the
/// engine's own settings, and About.
class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    return ShownListenableBuilder(
      listenable: Listenable.merge([
        app.core,
        app.prefs,
        app.settings,
        AndroidCore.mode,
        AndroidCore.showSpeed,
        AndroidCore.appRoutingMode,
      ]),
      builder: (context, _) {
        final accounts = app.core.accounts?.accounts ?? const [];
        final active =
            accounts.where((a) => a.active).firstOrNull ?? accounts.firstOrNull;
        void push(Widget page) => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ArshiaScope(state: app, child: page),
          ),
        );
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            TabTitle(s.settings, inList: true),
            CardList(
              children: [
                NavRow(
                  leading: const GlyphIcon(Glyph.globe, size: 22),
                  title: s.account,
                  value: active == null
                      ? s.accountNone
                      : accounts.length > 1
                      ? s.accountsCount(accounts.length)
                      : active.email.isNotEmpty
                      ? maskEmail(active.email)
                      : active.name,
                  onTap: () => app.openAccounts(context),
                ),
              ],
            ),
            SectionLabel(s.connection),
            CardList(
              children: [
                NavRow(
                  title: s.mode,
                  value: AndroidCore.mode.value == 'proxy'
                      ? s.modeProxy
                      : s.modeVpn,
                  onTap: () => _pickMode(context),
                ),
                NavRow(
                  key: const ValueKey('connection-profiles'),
                  title: s.profiles,
                  onTap: () => push(const ConnectionProfilesPage()),
                ),
                NavRow(
                  title: s.splitTunneling,
                  value: AndroidCore.appRoutingMode.value == 'selected'
                      ? s.n(AndroidCore.selectedAppsCount.value)
                      : s.off,
                  onTap: () => push(const SplitTunnelPage()),
                ),
                NavRow(
                  title: s.automation,
                  onTap: () => push(const AutomationPage()),
                ),
                SwitchRow(
                  key: const ValueKey('warp-backup'),
                  title: s.warpBackup,
                  subtitle:
                      app.core.status != null && !app.core.status!.warpAvailable
                      ? s.warpNotInBuild
                      : s.warpBackupHint,
                  value: app.core.status?.warpOn ?? false,
                  onChanged: app.core.status?.warpAvailable ?? false
                      ? (v) => unawaited(_setWarpBackup(context, v))
                      : null,
                ),
                if (app.core.status?.warpAvailable ?? false)
                  NavRow(
                    title: s.warpDetails,
                    onTap: () => push(
                      _EngineSection(
                        title: s.warpDetails,
                        section: SettingsSection.warp,
                      ),
                    ),
                  ),
                SwitchRow(
                  title: s.notifications,
                  value: AndroidCore.showSpeed.value,
                  onChanged: (v) => unawaited(
                    AndroidCore.setShowSpeed(v).catchError((Object _) {}),
                  ),
                ),
              ],
            ),
            SectionLabel(s.appearance),
            CardList(
              children: [
                SwitchRow(
                  key: const ValueKey('show-mode-switch'),
                  title: s.showModeSwitch,
                  subtitle: s.showModeSwitchHint,
                  value: app.settings.showAppModeSwitch,
                  onChanged: (v) => app.settings.update(showAppModeSwitch: v),
                ),
                NavRow(
                  title: s.language,
                  value: switch (app.settings.language) {
                    'fa' => 'فارسی',
                    'en' => 'English',
                    _ => s.systemLanguage,
                  },
                  onTap: () => _pickLanguage(context),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.accent,
                          style: const TextStyle(fontSize: 15),
                        ),
                      ),
                      for (final a in Accent.values)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(start: 10),
                          child: Semantics(
                            selected: app.prefs.accent == a,
                            button: true,
                            label: a.name,
                            child: GestureDetector(
                              onTap: () {
                                tapFeedback(app.prefs.haptics);
                                app.prefs.update(accent: a);
                              },
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: accentColor(a),
                                  border: Border.all(
                                    color: app.prefs.accent == a
                                        ? Palette.text
                                        : Colors.transparent,
                                    width: 2,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                SwitchRow(
                  title: s.haptics,
                  value: app.prefs.haptics,
                  onChanged: (v) => app.prefs.update(haptics: v),
                ),
              ],
            ),
            SectionLabel(s.advanced),
            CardList(
              children: [
                NavRow(
                  title: s.advanced,
                  onTap: () => push(const AdvancedPage()),
                ),
                if (AppUpdater.instance case final u?)
                  ListenableBuilder(
                    listenable: u,
                    builder: (context, _) => NavRow(
                      title: s.updates,
                      value: u.hasUpdate
                          ? '${s.newBadge} · ${s.n(u.latest!.version)}'
                          : s.n(u.current),
                      onTap: () => push(const UpdatesPage()),
                    ),
                  ),
                NavRow(title: s.about, onTap: () => push(const AboutPage())),
              ],
            ),
          ],
        );
      },
    );
  }

  /// Turns the WARP backup on or off (network.warp_enabled). ArshiaVPN has
  /// no other WARP mode: WARP is only ever a backup way to Mozilla, so
  /// warp_always and warp_only are kept off.
  Future<void> _setWarpBackup(BuildContext context, bool on) async {
    final app = ArshiaScope.of(context);
    tapFeedback(app.prefs.haptics);
    try {
      await app.core.editSettings((config) => setWarpBackup(config, on));
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _pickLanguage(BuildContext context) async {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (code, name) in [
              ('', s.systemLanguage),
              ('en', 'English'),
              ('fa', 'فارسی'),
            ])
              ListTile(
                title: Text(name),
                trailing: app.settings.language == code
                    ? Icon(
                        Icons.check_rounded,
                        color: AccentScope.of(context).accent,
                      )
                    : null,
                onTap: () => Navigator.of(sheet).pop(code),
              ),
          ],
        ),
      ),
    );
    if (picked != null) app.settings.update(language: picked);
  }

  Future<void> _pickMode(BuildContext context) async {
    final s = S.of(context);
    final picked = await showModalBottomSheet<String>(
      context: context,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (code, name) in [
              ('vpn', s.modeVpn),
              ('proxy', s.modeProxy),
            ])
              ListTile(
                title: Text(name),
                trailing: AndroidCore.mode.value == code
                    ? Icon(
                        Icons.check_rounded,
                        color: AccentScope.of(context).accent,
                      )
                    : null,
                onTap: () => Navigator.of(sheet).pop(code),
              ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    try {
      await AndroidCore.setMode(picked);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }
}

/// Writes the WARP backup switch into the core's [config]: WARP may carry
/// the way to Mozilla when Mozilla is blocked, and nothing more.
void setWarpBackup(Map<String, Object?> config, bool on) {
  final network = config['network'];
  final n = network is Map<String, Object?> ? network : <String, Object?>{};
  n['warp_enabled'] = on;
  n['warp_always'] = false;
  n['warp_only'] = false;
  config['network'] = n;
}

/// One section of the engine's settings on a page of its own.
class _EngineSection extends StatelessWidget {
  const _EngineSection({required this.title, required this.section});
  final String title;
  final SettingsSection section;

  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    return _SettingsStatus(
      core: app.core,
      builder: (context) => Scaffold(
        appBar: AppBar(title: Text(title)),
        body: SafeArea(
          top: false,
          child: SettingsPage(
            core: app.core,
            settings: app.settings,
            section: section,
          ),
        ),
      ),
    );
  }
}

/// The engine's own settings, each group on the page the engine's app had.
class AdvancedPage extends StatelessWidget {
  const AdvancedPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    final l = AppLocalizations.of(context);
    final groups = [
      (SettingsSection.connection, l.sectionConnection),
      (SettingsSection.routing, l.sectionRouting),
      (SettingsSection.dns, l.sectionDns),
      (SettingsSection.warp, l.warp),
      (SettingsSection.relay, l.apiRelay),
      (SettingsSection.fragment, l.tlsFragment),
      (SettingsSection.upstreamProxy, l.upstreamProxy),
      (SettingsSection.usage, l.dataUsage),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(s.advanced)),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            CardList(
              children: [
                for (final (section, name) in groups)
                  NavRow(
                    title: name,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => _SettingsStatus(
                          core: app.core,
                          builder: (context) => Scaffold(
                            appBar: AppBar(title: Text(name)),
                            body: SafeArea(
                              top: false,
                              child: SettingsPage(
                                core: app.core,
                                settings: app.settings,
                                section: section,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            CardList(children: [ResetSettingsTile(core: app.core)]),
          ],
        ),
      ),
    );
  }
}

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = ArshiaScope.of(context);
    final core = app.core.status?.version ?? '';
    return Scaffold(
      appBar: AppBar(title: Text(s.about)),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            const Center(child: ArshiaLogo(size: 72)),
            const SizedBox(height: 10),
            const Center(child: Wordmark(size: 26)),
            const SizedBox(height: 4),
            Center(
              child: Text(
                '${s.version} ${s.n(appVersion)}',
                style: const TextStyle(color: Palette.textMuted),
              ),
            ),
            const SizedBox(height: 20),
            GlassCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.engine,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.engineDesc,
                    style: const TextStyle(
                      color: Palette.textSoft,
                      fontSize: 13.5,
                    ),
                  ),
                  if (core.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      'core $core',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        color: Palette.textMuted,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Text(
                    s.license,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.licenseText,
                    style: const TextStyle(
                      color: Palette.textSoft,
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            CardList(
              children: [
                NavRow(
                  title: s.sourceCode,
                  value: githubRepo,
                  onTap: () =>
                      openLink(context, 'https://github.com/$githubRepo'),
                ),
                NavRow(
                  title: s.openSourceLicenses,
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: 'ArshiaVPN',
                    applicationVersion: appVersion,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Rebuilds the engine's settings pages (a long page) only when what they
/// show of the core changes: the connection to it, its modes, WARP in the
/// build and the TUN service; not on every status poll.
class _SettingsStatus extends StatefulWidget {
  const _SettingsStatus({required this.core, required this.builder});
  final CoreController core;
  final WidgetBuilder builder;

  @override
  State<_SettingsStatus> createState() => _SettingsStatusState();
}

class _SettingsStatusState extends State<_SettingsStatus> {
  late final view = Selected(
    widget.core,
    (CoreController c) => (
      c.connected,
      c.status?.systemProxy,
      c.status?.systemProxySupported,
      c.status?.tunSupported,
      c.status?.warpAvailable,
      c.status?.tun?.installed,
      c.status?.tun?.programsSupported,
      c.status?.tun?.state,
      c.installingTun,
      c.removingTun,
      c.switchingProxy,
    ),
  );

  @override
  void dispose() {
    view.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: view,
    builder: (context, _, _) => widget.builder(context),
  );
}
