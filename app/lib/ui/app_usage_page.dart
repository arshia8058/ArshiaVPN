import 'dart:async';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../engine/android_core.dart';
import '../monitor/app_usage.dart';
import 'components.dart';
import 'strings.dart';
import 'theme.dart';

/// Android's count (AppUsage.kt) through the app's channel.
class AndroidAppUsageSource implements AppUsageSource {
  const AndroidAppUsageSource();

  @override
  Future<bool> hasAccess() => AndroidCore.usageAccess();

  @override
  Future<bool> openAccessSettings() => AndroidCore.openUsageAccess();

  @override
  Future<AppUsageReport> query(DateTime start, DateTime end) async {
    final m = await AndroidCore.appUsage(start, end);
    if (m == null) {
      // The query threw on the phone (MainActivity.inBackground).
      return AppUsageReport(
        granted: true,
        entries: const [],
        start: start,
        end: end,
        failed: true,
      );
    }
    return AppUsageReport.fromMap(m, start: start, end: end);
  }

  @override
  Future<Uint8List?> icon(String package) => AndroidCore.appIcon(package);
}

/// The data each app used on the phone: today, the last 7 days or this
/// month, on Wi-Fi and mobile data, largest first, with a search. Figures
/// are Android's own, device-wide (with or without the VPN): Android has
/// no per-app count of the VPN's share. Needs the user's usage access,
/// which the page explains and opens; it notices the grant on return.
class AppUsagePage extends StatefulWidget {
  const AppUsagePage({super.key});

  /// Tests replace it.
  static AppUsageSource source = const AndroidAppUsageSource();

  static AppUsageCache? _cache;

  /// The figures read so far, kept while the app runs.
  static AppUsageCache get cache {
    final c = _cache;
    if (c != null && identical(c.source, source)) return c;
    return _cache = AppUsageCache(source);
  }

  /// Shown on Android, or with a test's source.
  static bool get available =>
      Platform.isAndroid || source is! AndroidAppUsageSource;

  @override
  State<AppUsagePage> createState() => _AppUsagePageState();
}

class _AppUsagePageState extends State<AppUsagePage>
    with WidgetsBindingObserver {
  /// Usage access: null while asked.
  bool? _access;
  UsageRange _range = UsageRange.today;
  AppUsageReport? _report;
  bool _loading = false;
  bool _failed = false;
  String _query = '';

  AppUsageCache get _cache => AppUsagePage.cache;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _report = _cache.cached(_range);
    unawaited(_check(fresh: true));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Back from Settings: the user may have turned usage access on (or off).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_check());
  }

  Future<void> _check({bool fresh = false}) async {
    bool access;
    try {
      access = await _cache.source.hasAccess();
    } catch (_) {
      access = false;
    }
    if (!mounted) return;
    final changed = access != _access;
    setState(() => _access = access);
    if (!access) {
      _cache.clear();
      setState(() => _report = null);
    } else if (fresh || changed) {
      await _load(force: true);
    }
  }

  /// The figures of the chosen span: the kept ones unless [force].
  Future<void> _load({bool force = false}) async {
    final range = _range;
    final kept = _cache.cached(range);
    if (!force && kept != null) {
      setState(() {
        _report = kept;
        _failed = false;
      });
      return;
    }
    setState(() => _loading = true);
    try {
      final r = await _cache.load(range);
      if (!mounted || range != _range) return;
      setState(() {
        if (!r.granted) {
          _access = false;
          _report = null;
        } else {
          _failed = r.failed;
          _report = r.failed ? _report : r;
        }
      });
    } catch (_) {
      if (mounted && range == _range) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _choose(UsageRange r) {
    if (r == _range) return;
    setState(() {
      _range = r;
      _report = _cache.cached(r);
      _failed = false;
    });
    unawaited(_load());
  }

  Future<void> _openSettings() async {
    var opened = false;
    try {
      opened = await _cache.source.openAccessSettings();
    } catch (_) {}
    if (!opened && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(S.of(context).noUsageSettings)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.appUsage)),
      body: SafeArea(
        top: false,
        child: !AppUsagePage.available
            ? Center(child: Text(s.appUsageAndroidOnly))
            : _access == null
            ? const Center(child: CircularProgressIndicator())
            : _access == false
            ? _AccessView(onOpen: _openSettings)
            : _figures(s),
      ),
    );
  }

  Widget _figures(S s) {
    final report = _report;
    final shown = report == null
        ? const <AppUsageEntry>[]
        : searchUsage(
            report.entries,
            _query,
            systemName: s.systemApps,
            hotspotName: s.hotspot,
          );
    final max = shown.isEmpty ? 0 : shown.first.total;
    final header = <Widget>[
      _RangeChooser(value: _range, onChanged: _choose),
      const SizedBox(height: 12),
      _Summary(report: report),
      const SizedBox(height: 10),
      _Note(text: s.deviceWide),
      if (report != null && !report.mobileAvailable) ...[
        const SizedBox(height: 6),
        _Note(text: s.mobileNotCounted),
      ],
      const SizedBox(height: 12),
      TextField(
        onChanged: (v) => setState(() => _query = v),
        decoration: InputDecoration(
          hintText: s.searchApps,
          isDense: true,
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: Palette.textMuted,
          ),
        ),
      ),
      const SizedBox(height: 12),
      if (_failed)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            s.usageFailed,
            style: const TextStyle(color: Palette.amber, fontSize: 13),
          ),
        ),
    ];
    Widget? empty;
    if (report == null) {
      empty = _loading
          ? const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          : null;
    } else if (shown.isEmpty) {
      empty = GlassCard(
        child: Text(
          report.entries.isEmpty ? s.noUsage : s.noAppMatch,
          style: const TextStyle(color: Palette.textMuted),
        ),
      );
    }
    final count = header.length + (empty != null ? 1 : shown.length);
    return RefreshIndicator(
      onRefresh: () => _load(force: true),
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: count,
        itemBuilder: (context, i) {
          if (i < header.length) return header[i];
          if (empty != null) return empty;
          final at = i - header.length;
          return _UsageTile(
            entry: shown[at],
            max: max,
            first: at == 0,
            last: at == shown.length - 1,
            icon: shown[at].package == null
                ? null
                : _cache.icon(shown[at].package!),
          );
        },
      ),
    );
  }
}

/// Today, 7 days, this month: one choice, the width of the page.
class _RangeChooser extends StatelessWidget {
  const _RangeChooser({required this.value, required this.onChanged});
  final UsageRange value;
  final ValueChanged<UsageRange> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final accent = AccentScope.of(context).accent;
    Widget item(UsageRange r, String label) => Expanded(
      child: Semantics(
        selected: value == r,
        button: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onChanged(r),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            decoration: BoxDecoration(
              color: value == r
                  ? accent.withValues(alpha: 0.16)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                color: value == r ? Palette.text : Palette.textMuted,
              ),
            ),
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Palette.graphite,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Palette.hairline),
      ),
      child: Row(
        children: [
          item(UsageRange.today, s.today),
          item(UsageRange.week, s.last7),
          item(UsageRange.month, s.thisMonth),
        ],
      ),
    );
  }
}

/// The span's total, down and up, Wi-Fi and mobile data.
class _Summary extends StatelessWidget {
  const _Summary({required this.report});
  final AppUsageReport? report;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final r = report;
    String b(int Function(AppUsageReport) f) =>
        r == null ? '—' : bytesText(s, f(r));
    Widget figure(String label, String value, {Color? dot}) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (dot != null) ...[
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Palette.textMuted,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            s.total,
            style: const TextStyle(color: Palette.textMuted, fontSize: 12.5),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              b((r) => r.total),
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              figure(s.download, b((r) => r.down), dot: Palette.download),
              figure(s.upload, b((r) => r.up), dot: Palette.upload),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              figure(s.wifi, b((r) => r.wifi)),
              figure(
                s.mobileData,
                r != null && !r.mobileAvailable ? '—' : b((r) => r.mobile),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A muted line with an info mark.
class _Note extends StatelessWidget {
  const _Note({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Padding(
        padding: EdgeInsets.only(top: 1),
        child: Icon(
          Icons.info_outline_rounded,
          size: 15,
          color: Palette.textMuted,
        ),
      ),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          text,
          style: const TextStyle(color: Palette.textMuted, fontSize: 12),
        ),
      ),
    ],
  );
}

/// One app's row: icon, name, its share of the largest, Wi-Fi and mobile,
/// and the total with down and up. Rows join into one card.
class _UsageTile extends StatelessWidget {
  const _UsageTile({
    required this.entry,
    required this.max,
    required this.first,
    required this.last,
    required this.icon,
  });

  final AppUsageEntry entry;
  final int max;
  final bool first;
  final bool last;
  final Future<Uint8List?>? icon;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final accent = AccentScope.of(context).accent;
    final e = entry;
    final name = switch (e.owner) {
      UsageOwner.app => e.label,
      UsageOwner.tethering => s.hotspot,
      _ => s.systemApps,
    };
    const r = Radius.circular(18);
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF171A1F),
        border: Border(
          left: const BorderSide(color: Palette.hairline),
          right: const BorderSide(color: Palette.hairline),
          top: first
              ? const BorderSide(color: Palette.hairline)
              : BorderSide.none,
          bottom: const BorderSide(color: Palette.hairline),
        ),
        borderRadius: BorderRadius.vertical(
          top: first ? r : Radius.zero,
          bottom: last ? r : Radius.zero,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        children: [
          _Icon(owner: e.owner, future: icon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14.5),
                ),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: max <= 0 ? 0 : e.total / max,
                    minHeight: 3,
                    color: accent,
                    backgroundColor: Palette.steel,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '${s.wifi} ${bytesText(s, e.wifi)} · '
                  '${s.mobileShort} ${bytesText(s, e.mobile)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Palette.textMuted,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                bytesText(s, e.total),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 3),
              _Direction(down: true, text: bytesText(s, e.down)),
              _Direction(down: false, text: bytesText(s, e.up)),
            ],
          ),
        ],
      ),
    );
  }
}

/// A small arrow and a figure: down (download) or up.
class _Direction extends StatelessWidget {
  const _Direction({required this.down, required this.text});
  final bool down;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(
        down ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded,
        size: 11,
        color: down ? Palette.download : Palette.upload,
      ),
      const SizedBox(width: 2),
      Text(
        text,
        style: const TextStyle(color: Palette.textMuted, fontSize: 11),
      ),
    ],
  );
}

class _Icon extends StatelessWidget {
  const _Icon({required this.owner, required this.future});
  final UsageOwner owner;
  final Future<Uint8List?>? future;

  Widget _placeholder() => Container(
    decoration: BoxDecoration(
      color: Palette.steel,
      borderRadius: BorderRadius.circular(9),
    ),
    child: Icon(
      switch (owner) {
        UsageOwner.app => Icons.android_rounded,
        UsageOwner.tethering => Icons.wifi_tethering_rounded,
        _ => Icons.settings_suggest_rounded,
      },
      size: 20,
      color: Palette.textMuted,
    ),
  );

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: 36,
    child: future == null
        ? _placeholder()
        : FutureBuilder(
            future: future,
            builder: (context, snap) => snap.data == null
                ? _placeholder()
                : ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: Image.memory(snap.data!, gaplessPlayback: true),
                  ),
          ),
  );
}

/// No usage access yet: what it is, why, and the way to Settings.
class _AccessView extends StatelessWidget {
  const _AccessView({required this.onOpen});
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final accent = AccentScope.of(context).accent;
    Widget line(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: Palette.textSoft, fontSize: 13.5),
            ),
          ),
        ],
      ),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        GlassCard(
          highlight: true,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(Icons.data_usage_rounded, color: accent, size: 26),
              ),
              const SizedBox(height: 14),
              Text(
                s.usageAccessTitle,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                s.usageAccessBody,
                style: const TextStyle(color: Palette.textSoft, fontSize: 14),
              ),
              line(Icons.lock_outline_rounded, s.usageAccessPrivacy),
              line(Icons.touch_app_outlined, s.usageAccessSteps),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: onOpen,
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: Text(s.openUsageAccess),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Note(text: s.deviceWide),
      ],
    );
  }
}
