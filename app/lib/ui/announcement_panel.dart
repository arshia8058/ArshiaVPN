import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_settings.dart';
import '../engine/announcements.dart';
import '../l10n/app_localizations.dart';
import '../platform.dart';
import 'components.dart';
import 'theme.dart';
import 'widgets.dart' show showLink;

/// The newest announcement as a card on Home, in the app's own style:
/// one message at a time, its action (open a page, or go to Updates)
/// and, when it may be closed, a way to close it. Nothing shows while
/// there is no announcement, so Home keeps its shape.
class AnnouncementCard extends StatefulWidget {
  const AnnouncementCard({
    super.key,
    required this.settings,
    required this.onOpenUpdates,
    this.openExternal,
  });

  final AppSettings settings;

  /// Opens where updates are (the Settings tab), for a navigate action.
  final VoidCallback onOpenUpdates;

  /// Tests replace opening a page.
  final Future<bool> Function(String)? openExternal;

  @override
  State<AnnouncementCard> createState() => _AnnouncementCardState();
}

class _AnnouncementCardState extends State<AnnouncementCard> {
  bool _opening = false;

  Future<void> _act(AnnouncementStore store, Announcement item) async {
    final action = item.action;
    if (_opening || action == null) return;
    setState(() => _opening = true);
    try {
      if (action.type == 'navigate') {
        widget.onOpenUpdates();
        store.acknowledge(item);
      } else {
        final opened = await (widget.openExternal ?? openUrl)(action.url!);
        if (!mounted) return;
        if (opened) {
          store.acknowledge(item);
        } else {
          // Nothing opened it (a TV without a browser): show the address
          // and leave the message, so it can be tried again.
          await showLink(context, action.url!);
        }
      }
    } on Exception {
      if (mounted && action.url != null) await showLink(context, action.url!);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<AnnouncementStore?>(
        valueListenable: Announcements.store,
        builder: (context, store, _) => store == null
            ? const SizedBox.shrink()
            : ListenableBuilder(
                listenable: store,
                builder: (context, _) {
                  final item = store.visible.firstOrNull;
                  if (item == null) return const SizedBox.shrink();
                  // Seen on screen: a "once" message is recorded now, so
                  // the next start does not show it again.
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) store.presented(item);
                  });
                  final l = AppLocalizations.of(context);
                  final language = widget.settings.language.isEmpty
                      ? l.localeName
                      : widget.settings.language;
                  final (color, icon) = switch (item.type) {
                    'critical' => (Palette.danger, Icons.error_outline_rounded),
                    'warning' => (
                      Palette.amber,
                      Icons.warning_amber_rounded,
                    ),
                    'maintenance' => (Palette.amber, Icons.build_outlined),
                    _ => (Palette.emerald, Icons.info_outline_rounded),
                  };
                  return Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: GlassCard(
                      key: const ValueKey('announcement-card'),
                      highlight: item.type == 'critical',
                      child: Semantics(
                        container: true,
                        liveRegion: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(icon, color: color, size: 22),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    translated(item.title, language),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 15,
                                    ),
                                  ),
                                ),
                                if (item.dismissible)
                                  IconButton(
                                    tooltip: l.dismiss,
                                    onPressed: () => store.dismiss(item),
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 20,
                                      color: Palette.textMuted,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              translated(item.message, language),
                              style: const TextStyle(
                                color: Palette.textSoft,
                                fontSize: 13.5,
                                height: 1.6,
                              ),
                            ),
                            if (item.action case final action?) ...[
                              const SizedBox(height: 12),
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: FilledButton.icon(
                                  onPressed: _opening
                                      ? null
                                      : () => unawaited(_act(store, item)),
                                  icon: Icon(
                                    action.type == 'navigate'
                                        ? Icons.system_update_alt_rounded
                                        : Icons.open_in_new_rounded,
                                    size: 18,
                                  ),
                                  label: Text(
                                    translated(action.label, language),
                                  ),
                                ),
                              ),
                            ] else if (item.dismissible) ...[
                              const SizedBox(height: 8),
                              Align(
                                alignment: AlignmentDirectional.centerEnd,
                                child: TextButton(
                                  onPressed: () => store.dismiss(item),
                                  child: Text(l.close),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
      );
}
