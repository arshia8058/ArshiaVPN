import 'package:material_ui/material_ui.dart';

import '../core/connection_history.dart';
import '../l10n/app_localizations.dart';
import 'neon.dart';
import 'widgets.dart';

/// The local connection history: each session's start, end, duration and
/// server location, newest first. Read from [ConnectionHistory]; nothing
/// leaves the phone.
class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key, required this.history});

  final ConnectionHistory history;

  Future<void> _clear(BuildContext context) async {
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.historyClear),
        content: Text(l.historyClearConfirm),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.historyClear),
          ),
        ],
      ),
    );
    if (ok == true) await history.clear();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: history,
    builder: (context, _) {
      final l = AppLocalizations.of(context);
      final theme = Theme.of(context);
      final entries = history.entries;
      final loc = Localizations.localeOf(context).toLanguageTag();
      return ListView(
        padding: pagePadding(context),
        children: [
          Row(
            children: [
              Expanded(child: PageTitle(l.navHistory)),
              if (entries.any((e) => !identical(e, history.current)))
                IconButton(
                  tooltip: l.historyClear,
                  onPressed: () => _clear(context),
                  icon: const Icon(Icons.delete_sweep_outlined),
                ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: _Stat(
                  label: l.historySessions,
                  value: '${entries.length}',
                  icon: Icons.timeline_rounded,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Stat(
                  label: l.historyTotal,
                  value: formatClock(history.total),
                  icon: Icons.timer_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Column(
                children: [
                  Icon(
                    Icons.history_toggle_off_rounded,
                    size: 56,
                    color: Neon.green.withValues(alpha: 0.6),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    l.historyEmpty,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Neon.muted,
                    ),
                  ),
                ],
              ),
            )
          else
            for (final e in entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _EntryCard(
                  entry: e,
                  ongoing: identical(e, history.current),
                  locale: loc,
                ),
              ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.lock_outline_rounded,
                size: 16,
                color: Neon.muted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.historyPrivacyNote,
                  style: theme.textTheme.bodySmall?.copyWith(color: Neon.muted),
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.icon});

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return NeonCard(
      child: Row(
        children: [
          Icon(icon, color: Neon.green),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(color: Neon.muted),
                ),
                const SizedBox(height: 2),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    value,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: Neon.text,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({
    required this.entry,
    required this.ongoing,
    required this.locale,
  });

  final HistoryEntry entry;
  final bool ongoing;
  final String locale;

  String _time(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)}  ${two(t.hour)}:${two(t.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final name = entry.country.isEmpty
        ? '—'
        : countryName(l, entry.country, entry.countryName);
    final muted = theme.textTheme.bodySmall?.copyWith(color: Neon.muted);
    return NeonCard(
      highlight: ongoing,
      child: Row(
        children: [
          CountryFlag(
            code: entry.country.isEmpty ? 'REC' : entry.country,
            width: 38,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.city.isNotEmpty ? '$name · ${entry.city}' : name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    ongoing
                        ? '${_time(entry.start)}  →'
                        : '${_time(entry.start)}  →  ${_time(entry.end!).substring(12)}',
                    style: muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              if (ongoing)
                ConnectionTimer(
                  since: entry.start,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: Neon.green,
                    fontWeight: FontWeight.w800,
                  ),
                )
              else
                Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    formatClock(entry.duration),
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              if (ongoing)
                Text(
                  l.historyOngoing,
                  style: muted?.copyWith(color: Neon.green),
                )
              else if (entry.transport.isNotEmpty)
                Text(entry.transport.toUpperCase(), style: muted),
            ],
          ),
        ],
      ),
    );
  }
}
