import 'package:material_ui/material_ui.dart';

import '../engine/app_update.dart';
import '../engine/app_updater.dart';
import '../l10n/app_localizations.dart';
import 'components.dart';
import 'strings.dart';
import 'theme.dart';

/// The home page's notice of a new version: what it is, what changed, and
/// Download and install, which then shows the download's progress, the
/// check and the install. Slides in and out; × closes it until a newer
/// version is out.
class UpdateCard extends StatelessWidget {
  const UpdateCard({super.key, this.updater});

  /// The updater (the app's own when null).
  final AppUpdater? updater;

  @override
  Widget build(BuildContext context) {
    final u = updater ?? AppUpdater.instance;
    if (u == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: u,
      builder: (context, _) {
        final show = u.showCard;
        return AnimatedSize(
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, -0.08),
                  end: Offset.zero,
                ).animate(anim),
                child: child,
              ),
            ),
            child: show
                ? Padding(
                    key: ValueKey('update-${u.latest!.version}'),
                    padding: const EdgeInsets.only(top: 14),
                    child: _CardBody(u),
                  )
                : const SizedBox(key: ValueKey('none'), width: double.infinity),
          ),
        );
      },
    );
  }
}

class _CardBody extends StatelessWidget {
  const _CardBody(this.u);
  final AppUpdater u;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final accent = AccentScope.of(context);
    final r = u.latest!;
    final notes = notesFor(
      r.noteLines,
      persian: s.fa,
    ).where((l) => l.startsWith('•')).take(2).toList();
    final canClose =
        u.stage != UpdateStage.downloading &&
        u.stage != UpdateStage.verifying &&
        u.stage != UpdateStage.installing;
    return GlassCard(
      highlight: true,
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 6, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _UpdateGlyph(color: accent.bright),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      s.updateTitle,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15.5,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      s.updateVersions(r.version, u.current),
                      style: const TextStyle(
                        color: Palette.textSoft,
                        fontSize: 12.5,
                      ),
                    ),
                    _ReleaseMeta(r),
                  ],
                ),
              ),
              if (canClose)
                IconButton(
                  tooltip: s.closeNotice,
                  visualDensity: VisualDensity.compact,
                  onPressed: u.dismiss,
                  icon: const Icon(
                    Icons.close_rounded,
                    size: 20,
                    color: Palette.textMuted,
                  ),
                ),
            ],
          ),
          if (notes.isNotEmpty && u.stage == UpdateStage.available) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 10),
              child: Text(
                notes.join('\n'),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Palette.textSoft,
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 10),
            child: UpdateProgress(
              u,
              showNotesButton: true,
              onLater: canClose ? u.remindLater : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// The release's date, and a mark when it is a test version.
class _ReleaseMeta extends StatelessWidget {
  const _ReleaseMeta(this.r);
  final AppRelease r;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final at = r.publishedAt;
    if (at == null && !r.prerelease) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text(
        [
          if (at != null) s.releasedOn(at),
          if (r.prerelease) s.betaBadge,
        ].join(' · '),
        style: TextStyle(
          color: r.prerelease ? Palette.amber : Palette.textMuted,
          fontSize: 12,
        ),
      ),
    );
  }
}

/// A download arrow in a soft ring of the accent.
class _UpdateGlyph extends StatelessWidget {
  const _UpdateGlyph({required this.color});
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 38,
    height: 38,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color.withValues(alpha: 0.12),
      border: Border.all(color: color.withValues(alpha: 0.45)),
      boxShadow: [
        BoxShadow(color: color.withValues(alpha: 0.18), blurRadius: 14),
      ],
    ),
    child: Icon(Icons.system_update_alt_rounded, size: 20, color: color),
  );
}

/// What the updater is doing, with its one action: Download and install,
/// the progress with Cancel, the check, Install, the permission, or the
/// failure with Retry. The home card and Settings › Updates share it.
class UpdateProgress extends StatelessWidget {
  const UpdateProgress(
    this.u, {
    super.key,
    this.showNotesButton = false,
    this.onLater,
  });
  final AppUpdater u;
  final bool showNotesButton;

  /// "Remind me later" (the home card's), where it is offered.
  final VoidCallback? onLater;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final accent = AccentScope.of(context).accent;
    Widget line(String text, {Color color = Palette.textSoft}) =>
        Text(text, style: TextStyle(color: color, fontSize: 13, height: 1.4));
    Widget bar(double? value) => ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(
        value: value,
        minHeight: 6,
        color: accent,
        backgroundColor: Palette.steel,
      ),
    );
    Widget mainButton(String label, IconData icon, VoidCallback? onTap) =>
        FilledButton.icon(
          onPressed: onTap,
          icon: Icon(icon, size: 18),
          label: Text(label),
        );
    Widget notesButton() => TextButton(
      onPressed: () => showReleaseNotes(context, u.latest!),
      child: Text(s.whatsNew),
    );
    Widget laterButton() => TextButton(
      onPressed: onLater,
      style: TextButton.styleFrom(foregroundColor: Palette.textMuted),
      child: Text(s.remindLater),
    );
    Widget actions(List<Widget> children) => Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: children,
    );

    switch (u.stage) {
      case UpdateStage.downloading:
        final p = u.progress;
        final sizes = u.total > 0
            ? s.sizeOf(formatBytes(u.received), formatBytes(u.total))
            : formatBytes(u.received);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            bar(p),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: line(
                    p == null
                        ? '${s.downloading} $sizes'
                        : '${s.downloadingPercent((p * 100).floor())} · $sizes',
                  ),
                ),
                TextButton(onPressed: u.cancel, child: Text(s.cancel)),
              ],
            ),
            line(s.downloadKeepsGoing, color: Palette.textMuted),
          ],
        );
      case UpdateStage.verifying:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            bar(null),
            const SizedBox(height: 8),
            line(s.verifyingFile),
          ],
        );
      case UpdateStage.ready:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            line(s.readyToInstall, color: AccentScope.of(context).bright),
            const SizedBox(height: 10),
            actions([
              mainButton(s.install, Icons.install_mobile_rounded, u.install),
              if (showNotesButton) notesButton(),
              if (onLater != null) laterButton(),
            ]),
          ],
        );
      case UpdateStage.needsPermission:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              s.installPermissionTitle,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            line(s.installPermissionBody),
            const SizedBox(height: 10),
            actions([
              mainButton(
                s.openInstallSettings,
                Icons.settings_rounded,
                u.openInstallSettings,
              ),
            ]),
          ],
        );
      case UpdateStage.installing:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            line(s.installing),
            const SizedBox(height: 4),
            line(s.vpnInstallNote, color: Palette.textMuted),
          ],
        );
      case UpdateStage.failed:
        final err = u.error;
        final downloadStep = !u.failedOnCheck;
        final VoidCallback retry = u.failedOnCheck
            ? () => u.check()
            : u.downloadAndInstall;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (downloadStep)
              Text(
                s.downloadFailed,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Palette.danger,
                ),
              ),
            line(s.updateError(err?.name ?? 'install')),
            // The system would not let the app replace its files: another
            // try fails the same way, so say to install it by hand.
            if (err == UpdateError.install && u.latest != null)
              line(
                AppLocalizations.of(context).updateDenied(u.latest!.version),
              ),
            if (u.hasUpdate) ...[
              const SizedBox(height: 10),
              actions([
                mainButton(s.retry, Icons.refresh_rounded, retry),
                if (showNotesButton) notesButton(),
              ]),
            ],
          ],
        );
      case UpdateStage.cancelled:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            line(s.downloadCancelled),
            const SizedBox(height: 10),
            actions([
              mainButton(
                s.resumeDownload,
                Icons.download_rounded,
                u.downloadAndInstall,
              ),
              if (showNotesButton) notesButton(),
              if (onLater != null) laterButton(),
            ]),
          ],
        );
      case UpdateStage.available ||
          UpdateStage.idle ||
          UpdateStage.checking ||
          UpdateStage.upToDate:
        if (!u.hasUpdate) return const SizedBox.shrink();
        return actions([
          mainButton(
            s.downloadInstall,
            Icons.download_rounded,
            u.busy ? null : u.downloadAndInstall,
          ),
          if (showNotesButton) notesButton(),
          if (onLater != null) laterButton(),
        ]);
    }
  }
}

/// The release's notes, in the reader's language when they give both.
Future<void> showReleaseNotes(BuildContext context, AppRelease r) {
  final s = S.of(context);
  final lines = notesFor(r.noteLines, persian: s.fa);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Palette.graphite,
    builder: (context) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.92,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        children: [
          Text(
            '${s.whatsNew} · ${s.n(r.version)}',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          for (final l in lines.isEmpty ? [r.name] : lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                l,
                style: TextStyle(
                  color: l.startsWith('•') ? Palette.textSoft : Palette.text,
                  fontWeight: l.startsWith('•')
                      ? FontWeight.w400
                      : FontWeight.w600,
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// How long ago [t] was, in words.
String agoText(S s, DateTime? t, {DateTime? now}) {
  if (t == null) return s.never;
  final d = (now ?? DateTime.now()).difference(t);
  if (d.inMinutes < 1) return s.justNow;
  if (d.inHours < 1) return s.minutesAgo(d.inMinutes);
  if (d.inDays < 1) return s.hoursAgo(d.inHours);
  return s.daysAgo(d.inDays);
}

/// Settings › Updates: the installed and the latest version, the last
/// check, Check for updates, the new version's notes and its download, and
/// the automatic check.
class UpdatesPage extends StatelessWidget {
  const UpdatesPage({super.key, this.updater});
  final AppUpdater? updater;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final u = updater ?? AppUpdater.instance;
    return Scaffold(
      appBar: AppBar(title: Text(s.updates)),
      body: SafeArea(
        top: false,
        child: u == null
            ? const SizedBox.shrink()
            : ListenableBuilder(
                listenable: u,
                builder: (context, _) => _UpdatesList(u),
              ),
      ),
    );
  }
}

class _UpdatesList extends StatelessWidget {
  const _UpdatesList(this.u);
  final AppUpdater u;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final accent = AccentScope.of(context);
    final r = u.latest;
    Widget info(String title, String value, {Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 15))),
          Text(
            value,
            style: TextStyle(color: color ?? Palette.textMuted, fontSize: 14),
          ),
        ],
      ),
    );
    final checking = u.stage == UpdateStage.checking;
    String? status;
    Color statusColor = Palette.textSoft;
    if (checking) {
      status = s.checking;
    } else if (u.stage == UpdateStage.upToDate ||
        (u.stage == UpdateStage.idle && r != null && !u.hasUpdate)) {
      status = s.upToDate;
      statusColor = accent.bright;
    } else if (u.stage == UpdateStage.failed && !u.hasUpdate) {
      status = s.updateError(u.error?.name ?? 'server');
      statusColor = Palette.danger;
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        CardList(
          children: [
            info(s.installedVersion, s.n(u.current)),
            info(
              s.latestVersion,
              r == null ? '—' : s.n(r.version),
              color: u.hasUpdate ? accent.bright : null,
            ),
            if (r?.publishedAt != null)
              info(s.releaseDate, s.date(r!.publishedAt!)),
            info(s.lastChecked, agoText(s, u.lastCheck)),
          ],
        ),
        const SizedBox(height: 12),
        if (status != null) ...[
          GlassCard(
            child: Row(
              children: [
                if (checking)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Icon(
                    u.stage == UpdateStage.failed
                        ? Icons.error_outline_rounded
                        : Icons.verified_rounded,
                    color: statusColor,
                    size: 20,
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(status, style: TextStyle(color: statusColor)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (u.hasUpdate) ...[
          GlassCard(
            highlight: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.updateTitle,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15.5,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  s.updateVersions(r!.version, u.current),
                  style: const TextStyle(
                    color: Palette.textSoft,
                    fontSize: 12.5,
                  ),
                ),
                _ReleaseMeta(r),
                const SizedBox(height: 12),
                UpdateProgress(u),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _Notes(r),
          const SizedBox(height: 12),
        ],
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: u.busy ? null : () => u.check(),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(checking ? s.checking : s.checkForUpdates),
          ),
        ),
        const SizedBox(height: 12),
        CardList(
          children: [
            SwitchRow(
              title: s.autoCheck,
              subtitle: s.autoCheckHint,
              value: u.autoCheck,
              onChanged: u.setAutoCheck,
            ),
            SwitchRow(
              title: s.betaChannel,
              subtitle: s.betaHint,
              value: u.beta,
              onChanged: u.busy ? null : (on) => u.setBeta(on),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            s.updateSource,
            style: const TextStyle(
              color: Palette.textMuted,
              fontSize: 12.5,
              height: 1.5,
            ),
          ),
        ),
      ],
    );
  }
}

class _Notes extends StatelessWidget {
  const _Notes(this.r);
  final AppRelease r;

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final lines = notesFor(r.noteLines, persian: s.fa);
    if (lines.isEmpty) return const SizedBox.shrink();
    return GlassCard(
      onTap: () => showReleaseNotes(context, r),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s.whatsNew, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(
            lines.take(6).join('\n'),
            maxLines: 8,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Palette.textSoft,
              fontSize: 13,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            s.moreNotes,
            style: TextStyle(
              color: AccentScope.of(context).bright,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}
