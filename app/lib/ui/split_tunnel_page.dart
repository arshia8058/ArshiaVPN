import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../engine/android_core.dart';
import 'app.dart';
import 'components.dart';
import 'format.dart' show foldForSearch;
import 'strings.dart';
import 'theme.dart';

/// Where the split-tunneling page reads and keeps its choice: Android's
/// VPN service (CoreService.kt) in the app, a fake in tests.
abstract class AppRoutingSource {
  Future<bool> enabled();
  Future<AppRouting> routing();
  Future<List<InstalledApp>> apps();
  Future<Uint8List?> icon(String package);
  Future<void> save(bool enabled, AppRouting routing);
}

class AndroidAppRoutingSource implements AppRoutingSource {
  const AndroidAppRoutingSource();
  @override
  Future<bool> enabled() => AndroidCore.routingEnabled();
  @override
  Future<AppRouting> routing() => AndroidCore.appRouting();
  @override
  Future<List<InstalledApp>> apps() => AndroidCore.installedApps();
  @override
  Future<Uint8List?> icon(String package) => AndroidCore.appIcon(package);
  @override
  Future<void> save(bool enabled, AppRouting routing) async {
    await AndroidCore.setAppRouting(routing, apply: false);
    await AndroidCore.setRoutingEnabled(enabled);
    // setRoutingEnabled re-applies only on a change; apply the list too.
    await AndroidCore.setAppRouting(routing, apply: true);
    AndroidCore.appRoutingMode.value = enabled ? 'selected' : 'all';
    AndroidCore.selectedAppsCount.value = routing.chosenCount;
    AndroidCore.bypassAppsCount.value = routing.bypassCount;
  }
}

enum SplitMode { off, exclude, include }

/// Per-app split tunneling: every app, all but the chosen ones, or only the
/// chosen ones. Android applies it to the VPN interface (allowed and
/// disallowed applications); the app itself always stays outside, so the
/// engine's own connections never loop.
class SplitTunnelPage extends StatefulWidget {
  const SplitTunnelPage({super.key});

  /// Tests replace it.
  static AppRoutingSource source = const AndroidAppRoutingSource();

  @override
  State<SplitTunnelPage> createState() => _SplitTunnelPageState();
}

class _SplitTunnelPageState extends State<SplitTunnelPage> {
  SplitMode _mode = SplitMode.off;
  AppRouting? _routing;
  List<InstalledApp> _apps = const [];
  bool _failed = false;
  bool _dirty = false;
  final Map<String, Future<Uint8List?>> _icons = {};

  AppRoutingSource get _src => SplitTunnelPage.source;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final enabled = await _src.enabled();
      final routing = await _src.routing();
      final apps = [...await _src.apps()];
      apps.sort(
        (a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()),
      );
      if (!mounted) return;
      setState(() {
        _routing = routing;
        _apps = apps;
        _mode = !enabled
            ? SplitMode.off
            : routing.onlyChosen
            ? SplitMode.include
            : SplitMode.exclude;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _apply() async {
    final r = _routing;
    if (r == null) return;
    r.onlyChosen = _mode == SplitMode.include;
    await _src.save(_mode != SplitMode.off, r);
    if (!mounted) return;
    setState(() => _dirty = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(S.of(context).applied)));
  }

  Future<Uint8List?> _icon(String p) =>
      _icons.putIfAbsent(p, () => _src.icon(p).catchError((Object _) => null));

  String _label(String package) {
    for (final a in _apps) {
      if (a.package == package) return a.label;
    }
    return package;
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final app = ArshiaScope.of(context);
    final accent = AccentScope.of(context);
    final r = _routing;
    return Scaffold(
      appBar: AppBar(
        title: Text(s.splitTunneling),
        actions: [
          if (_dirty)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: FilledButton(onPressed: _apply, child: Text(s.apply)),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _failed
            ? Center(child: Text(s.splitAndroidOnly))
            : r == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  RadioGroup<SplitMode>(
                    groupValue: _mode,
                    onChanged: (v) {
                      tapFeedback(app.prefs.haptics);
                      setState(() {
                        _mode = v!;
                        _dirty = true;
                      });
                    },
                    child: CardList(
                      children: [
                        for (final (m, title, body) in [
                          (SplitMode.off, s.splitOff, null),
                          (
                            SplitMode.exclude,
                            s.splitExclude,
                            s.splitExcludeBody,
                          ),
                          (
                            SplitMode.include,
                            s.splitInclude,
                            s.splitIncludeBody,
                          ),
                        ])
                          RadioListTile<SplitMode>(
                            value: m,
                            activeColor: accent.accent,
                            title: Text(
                              title,
                              style: const TextStyle(fontSize: 15),
                            ),
                            subtitle: body == null
                                ? null
                                : Text(
                                    body,
                                    style: const TextStyle(
                                      color: Palette.textMuted,
                                      fontSize: 12.5,
                                    ),
                                  ),
                          ),
                      ],
                    ),
                  ),
                  if (_mode != SplitMode.off) ...[
                    SectionLabel(
                      s.rules,
                      trailing: TextButton.icon(
                        onPressed: _pick,
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: Text(s.addApps),
                      ),
                    ),
                    _rules(r, s),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _rules(AppRouting r, S s) {
    final chosen = (_mode == SplitMode.include ? r.only : r.bypass).toList()
      ..sort(
        (a, b) => _label(a).toLowerCase().compareTo(_label(b).toLowerCase()),
      );
    if (chosen.isEmpty) {
      return GlassCard(
        child: Text(
          s.noRules,
          style: const TextStyle(color: Palette.textMuted),
        ),
      );
    }
    return CardList(
      children: [
        for (final p in chosen)
          ListTile(
            leading: _AppIcon(future: _icon(p)),
            title: Text(
              _label(p),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              p,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: TextDirection.ltr,
              style: const TextStyle(color: Palette.textMuted, fontSize: 12),
            ),
            trailing: IconButton(
              tooltip: s.remove,
              icon: const Icon(Icons.close_rounded, size: 20),
              onPressed: () => setState(() {
                (_mode == SplitMode.include ? r.only : r.bypass).remove(p);
                if (_mode == SplitMode.exclude && r.suggested.contains(p)) {
                  r.declined.add(p);
                }
                _dirty = true;
              }),
            ),
          ),
      ],
    );
  }

  Future<void> _pick() async {
    final r = _routing!;
    final set = _mode == SplitMode.include ? r.only : r.bypass;
    final picked = await Navigator.of(context).push<Set<String>>(
      MaterialPageRoute(
        builder: (_) => _AppPicker(
          apps: _apps,
          chosen: {...set},
          suggested: _mode == SplitMode.exclude ? r.suggested : const {},
          icon: _icon,
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      for (final p in set.difference(picked).toList()) {
        set.remove(p);
        if (_mode == SplitMode.exclude && r.suggested.contains(p)) {
          r.declined.add(p);
        }
      }
      for (final p in picked) {
        set.add(p);
        r.declined.remove(p);
      }
      _dirty = true;
    });
  }
}

class _AppIcon extends StatelessWidget {
  const _AppIcon({required this.future});
  final Future<Uint8List?> future;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 36,
    child: FutureBuilder(
      future: future,
      builder: (context, snap) => snap.data == null
          ? Container(
              decoration: BoxDecoration(
                color: Palette.steel,
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Icon(
                Icons.android_rounded,
                size: 20,
                color: Palette.textMuted,
              ),
            )
          : ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: Image.memory(snap.data!),
            ),
    ),
  );
}

class _AppPicker extends StatefulWidget {
  const _AppPicker({
    required this.apps,
    required this.chosen,
    required this.suggested,
    required this.icon,
  });

  final List<InstalledApp> apps;
  final Set<String> chosen;
  final Set<String> suggested;
  final Future<Uint8List?> Function(String) icon;

  @override
  State<_AppPicker> createState() => _AppPickerState();
}

class _AppPickerState extends State<_AppPicker> {
  String _q = '';
  bool _system = false;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final accent = AccentScope.of(context).accent;
    final q = foldForSearch(_q);
    final shown = [
      for (final a in widget.apps)
        if ((_system || a.launcher || widget.chosen.contains(a.package)) &&
            (q.isEmpty ||
                foldForSearch(a.label).contains(q) ||
                a.package.toLowerCase().contains(q)))
          a,
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(s.addApps),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(widget.chosen),
            child: Text(s.done),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: TextField(
                onChanged: (v) => setState(() => _q = v),
                decoration: InputDecoration(
                  hintText: s.searchApps,
                  isDense: true,
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: Palette.textMuted,
                  ),
                ),
              ),
            ),
            SwitchRow(
              title: s.showSystem,
              value: _system,
              onChanged: (v) => setState(() => _system = v),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: shown.length,
                itemBuilder: (context, i) {
                  final a = shown[i];
                  return CheckboxListTile(
                    value: widget.chosen.contains(a.package),
                    activeColor: accent,
                    checkColor: Palette.black,
                    onChanged: (v) => setState(() {
                      v == true
                          ? widget.chosen.add(a.package)
                          : widget.chosen.remove(a.package);
                    }),
                    secondary: _AppIcon(future: widget.icon(a.package)),
                    title: Text(
                      a.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      widget.suggested.contains(a.package)
                          ? s.suggestedRegion
                          : a.package,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Palette.textMuted,
                        fontSize: 12,
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
