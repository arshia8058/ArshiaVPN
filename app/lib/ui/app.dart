import 'dart:async';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_settings.dart';
import '../engine/android_core.dart';
import '../engine/core_controller.dart';
import '../l10n/app_localizations.dart';
import '../monitor/session_history.dart';
import '../monitor/stats_monitor.dart';
import '../security/leak_monitor.dart';
import '../servers/server_catalog.dart';
import '../storage/prefs.dart';
import 'accounts_page.dart';
import 'components.dart';
import 'home_page.dart';
import 'security_page.dart';
import 'servers_page.dart';
import 'settings_tab.dart';
import 'stats_page.dart';
import 'strings.dart';
import 'theme.dart';
import 'visible_polling.dart';

/// Everything the screens share: the engine, the app's preferences and the
/// monitors. One per app run.
class ArshiaState {
  ArshiaState({
    required this.core,
    required this.settings,
    required this.prefs,
    ConnectionHistory? history,
    StatsMonitor? stats,
    ServerCatalog? catalog,
    LeakMonitor? leaks,
  }) : leaks = leaks ?? LeakMonitor(),
       history =
           history ?? ConnectionHistory.instance ?? ConnectionHistory.memory(),
       stats = stats ?? (StatsMonitor()..attach(core)),
       catalog = catalog ?? ServerCatalog(core, prefs);

  final CoreController core;
  final AppSettings settings;
  final UserPrefs prefs;
  final ConnectionHistory history;
  final StatsMonitor stats;
  final ServerCatalog catalog;

  /// The Security Center's leak tests.
  final LeakMonitor leaks;

  /// What the Servers tab shows of the core's status: it changes when the
  /// place, the accounts or the connection to the core change, not on
  /// every poll.
  late final Selected<CoreController, (bool, int, String, String, String)>
  placeView = _keep(
    core,
    (c) => (
      c.connected,
      c.status?.totalAccounts ?? -1,
      c.status?.selection ?? '',
      c.status?.proxy?.countryCode ?? '',
      c.status?.selectionName ?? '',
    ),
  );

  /// What the accounts page shows of the core: its accounts (read every
  /// few polls), the ones busy, and the connection to the core.
  late final Selected<CoreController, (Object?, String, bool)> accountsView =
      _keep(core, (c) => (c.accounts, c.busyAccounts.join(','), c.connected));

  /// The look of the app (the accent): the root rebuilds on it, not on
  /// every saved preference (a favorite, a connection outcome).
  late final Selected<UserPrefs, Accent> accentView = _keep(
    prefs,
    (p) => p.accent,
  );

  final _views = <ChangeNotifier>[];

  Selected<L, T> _keep<L extends Listenable, T>(
    L source,
    T Function(L source) select,
  ) {
    final v = Selected<L, T>(source, select);
    _views.add(v);
    return v;
  }

  /// Ends the views made so far.
  void disposeViews() {
    for (final v in _views) {
      v.dispose();
    }
    _views.clear();
  }

  /// Turns the VPN on; asks for an account first when there is none.
  Future<void> connect(BuildContext context) async {
    tapFeedback(prefs.haptics);
    final s = core.status;
    if (s != null && s.totalAccounts == 0) {
      openAccounts(context);
      return;
    }
    try {
      await core.setOn(true);
    } on VpnNotAllowed {
      if (context.mounted) _snack(context, S.of(context).vpnDenied);
    } catch (e) {
      if (context.mounted) _snack(context, '$e');
    }
  }

  Future<void> disconnect(BuildContext context) async {
    tapFeedback(prefs.haptics);
    history.markUserDisconnect();
    try {
      await core.setOn(false);
    } catch (e) {
      if (context.mounted) _snack(context, '$e');
    }
  }

  void openAccounts(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (context) => ListenableBuilder(
        listenable: accountsView,
        builder: (context, _) => Scaffold(
          appBar: AppBar(title: Text(S.of(context).account)),
          body: SafeArea(
            top: false,
            child: AccountsPage(core: core, settings: settings),
          ),
        ),
      ),
    ),
  );

  static void _snack(BuildContext context, String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

class ArshiaScope extends InheritedWidget {
  const ArshiaScope({super.key, required this.state, required super.child});
  final ArshiaState state;

  static ArshiaState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ArshiaScope>()!.state;

  @override
  bool updateShouldNotify(ArshiaScope old) => old.state != state;
}

/// The app: dark only, English or Persian.
class VpnApp extends StatefulWidget {
  const VpnApp({
    super.key,
    required this.core,
    required this.settings,
    this.prefs,
    this.history,
    this.initialTab = 0,
  });

  final CoreController core;
  final AppSettings settings;
  final UserPrefs? prefs;
  final ConnectionHistory? history;
  final int initialTab;

  static const localizationsDelegates = [
    AppLocalizations.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ];

  static const supportedLocales = [Locale('en'), Locale('fa')];

  /// The app's language for the system's: Persian for Persian, else English.
  static Locale localeFor(String language, List<Locale>? system) {
    if (language == 'fa' || language == 'en') return Locale(language);
    final first = system?.isNotEmpty == true ? system!.first : null;
    return Locale(first?.languageCode == 'fa' ? 'fa' : 'en');
  }

  @override
  State<VpnApp> createState() => _VpnAppState();
}

class _VpnAppState extends State<VpnApp> {
  late final ArshiaState state = ArshiaState(
    core: widget.core,
    settings: widget.settings,
    prefs: widget.prefs ?? UserPrefs(),
    history: widget.history,
  );

  @override
  void dispose() {
    state.stats.dispose();
    state.catalog.dispose();
    state.leaks.dispose();
    state.disposeViews();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.settings, state.accentView]),
    builder: (context, _) {
      final prefs = state.prefs;
      final lang = widget.settings.language;
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        onGenerateTitle: (_) => 'ArshiaVPN',
        locale: lang == 'fa' || lang == 'en' ? Locale(lang) : null,
        supportedLocales: VpnApp.supportedLocales,
        localeListResolutionCallback: (locales, _) =>
            VpnApp.localeFor(lang, locales),
        localizationsDelegates: VpnApp.localizationsDelegates,
        theme: arshiaTheme(const Locale('en'), prefs.accent),
        builder: (context, child) {
          final locale = Localizations.localeOf(context);
          return AccentScope(
            accent: accentColor(prefs.accent),
            bright: accentBright(prefs.accent),
            child: Theme(
              data: arshiaTheme(locale, prefs.accent),
              child: ArshiaScope(state: state, child: child!),
            ),
          );
        },
        home: AppShell(initialTab: widget.initialTab),
      );
    },
  );
}

/// The five tabs with ArshiaVPN's bottom bar.
class AppShell extends StatefulWidget {
  const AppShell({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<AppShell> createState() => AppShellState();
}

class AppShellState extends State<AppShell> {
  late int tab = widget.initialTab;

  @override
  void initState() {
    super.initState();
    AndroidCore.homeRequests.addListener(_home);
  }

  void _home() {
    Navigator.of(context).popUntil((r) => r.isFirst);
    setState(() => tab = 0);
  }

  void select(int i) {
    if (i == tab) return;
    tapFeedback(ArshiaScope.of(context).prefs.haptics);
    setState(() => tab = i);
  }

  @override
  void dispose() {
    AndroidCore.homeRequests.removeListener(_home);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final pages = <Widget>[
      HomePage(onOpenServers: () => select(1), onOpenUpdates: () => select(4)),
      const ServersPage(),
      const SecurityPage(),
      const StatsPage(),
      const SettingsTab(),
    ];
    return AnnotatedRegion(
      value: const SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        systemNavigationBarColor: Palette.black,
      ),
      child: Scaffold(
        backgroundColor: Palette.black,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(0, -0.55),
              radius: 1.25,
              colors: [Color(0xFF1B1F24), Color(0xFF0D0F12), Palette.black],
              stops: [0, 0.55, 1],
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: IndexedStack(
              index: tab,
              children: [
                for (var i = 0; i < pages.length; i++)
                  TickerMode(enabled: i == tab, child: pages[i]),
              ],
            ),
          ),
        ),
        bottomNavigationBar: _NavBar(
          index: tab,
          onSelect: select,
          items: [
            (Glyph.home, s.home),
            (Glyph.servers, s.servers),
            (Glyph.shield, s.security),
            (Glyph.stats, s.statistics),
            (Glyph.settings, s.settings),
          ],
        ),
      ),
    );
  }
}

class _NavBar extends StatelessWidget {
  const _NavBar({
    required this.index,
    required this.onSelect,
    required this.items,
  });

  final int index;
  final ValueChanged<int> onSelect;
  final List<(Glyph, String)> items;

  @override
  Widget build(BuildContext context) {
    final accent = AccentScope.of(context).accent;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF0B0D10),
        border: Border(top: BorderSide(color: Palette.hairline)),
      ),
      padding: EdgeInsets.only(bottom: bottom),
      height: 68 + bottom,
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++)
            Expanded(
              child: Semantics(
                selected: i == index,
                button: true,
                label: items[i].$2,
                child: InkResponse(
                  onTap: () => onSelect(i),
                  radius: 40,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      PositionedDirectional(
                        top: 0,
                        start: 18,
                        end: 18,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          height: 2,
                          decoration: BoxDecoration(
                            color: i == index ? accent : Colors.transparent,
                            borderRadius: BorderRadius.circular(2),
                            boxShadow: i == index
                                ? [
                                    BoxShadow(
                                      color: accent.withValues(alpha: 0.6),
                                      blurRadius: 8,
                                    ),
                                  ]
                                : null,
                          ),
                        ),
                      ),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GlyphIcon(
                            items[i].$1,
                            size: 24,
                            color: i == index ? accent : Palette.textMuted,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            items[i].$2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: i == index ? accent : Palette.textMuted,
                              fontWeight: i == index
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Whether the screen should animate now: on screen, app in front, and
/// animations not turned off.
bool motionAllowed(BuildContext context) =>
    TickerMode.valuesOf(context).enabled &&
    !MediaQuery.disableAnimationsOf(context) &&
    SchedulerBinding.instance.lifecycleState != AppLifecycleState.paused;

/// Used by tests to wait for something the app does off the frame.
@visibleForTesting
Future<void> settle() => Future<void>.delayed(Duration.zero);

// Keep `unawaited` available for pages that fire and forget.
void fireAndForget(Future<void> f) => unawaited(f);
