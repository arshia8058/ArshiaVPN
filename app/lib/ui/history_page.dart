import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../monitor/session_history.dart';
import 'app.dart';
import 'components.dart';
import 'format.dart';
import 'stats_page.dart' show SessionTile;
import 'strings.dart';
import 'theme.dart';

/// "Dec 1, 18:30" (Solar Hijri in Persian).
String sessionWhen(AppLocalizations l, S s, HistoryEntry e) =>
    s.n('${formatDate(l, e.start)} ${formatTime(e.start)}');

/// Every connection kept on the phone, newest first.
class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.history),
        actions: [
          IconButton(
            tooltip: s.clearHistory,
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: app.history.entries.isEmpty
                ? null
                : () => app.history.clear(),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: app.history,
          builder: (context, _) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              Text(
                s.historyNote,
                style: const TextStyle(
                  color: Palette.textMuted,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 12),
              if (app.history.entries.isEmpty)
                GlassCard(
                  child: Text(
                    s.noHistory,
                    style: const TextStyle(color: Palette.textMuted),
                  ),
                )
              else
                CardList(
                  children: [
                    for (final e in app.history.entries) SessionTile(entry: e),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
