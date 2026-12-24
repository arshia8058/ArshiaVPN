import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../engine/android_core.dart';
import '../l10n/app_localizations.dart';
import 'app.dart';
import 'components.dart';
import 'split_tunnel_page.dart';
import 'strings.dart';
import 'theme.dart';

/// The modes the Home switch offers: every app through the VPN, only the
/// split-tunnel choice, or the local proxy alone.
enum QuickMode { all, selected, proxy }

/// The mode in force, from Android's settings as last read.
QuickMode currentQuickMode() => AndroidCore.mode.value == 'proxy'
    ? QuickMode.proxy
    : AndroidCore.appRoutingMode.value == 'selected'
    ? QuickMode.selected
    : QuickMode.all;

/// How a quick mode is applied, through the same Android settings the
/// Settings pages use. Tests replace it.
abstract class QuickModeTarget {
  Future<void> setMode(String mode);
  Future<void> setRoutingEnabled(bool on);
}

class AndroidQuickModeTarget implements QuickModeTarget {
  const AndroidQuickModeTarget();
  @override
  Future<void> setMode(String mode) => AndroidCore.setMode(mode);
  @override
  Future<void> setRoutingEnabled(bool on) async {
    await AndroidCore.setRoutingEnabled(on);
    AndroidCore.appRoutingMode.value = on ? 'selected' : 'all';
  }
}

/// Applies [to]: the connection mode first, then the split tunnel. Returns
/// false when "selected" has no apps chosen yet (the caller opens the list
/// instead of turning on an empty choice).
Future<bool> applyQuickMode(QuickMode to, QuickModeTarget t) async {
  switch (to) {
    case QuickMode.proxy:
      if (AndroidCore.mode.value != 'proxy') await t.setMode('proxy');
    case QuickMode.all:
      if (AndroidCore.mode.value != 'vpn') await t.setMode('vpn');
      if (AndroidCore.appRoutingMode.value == 'selected') {
        await t.setRoutingEnabled(false);
      }
    case QuickMode.selected:
      if (AndroidCore.selectedAppsCount.value == 0) return false;
      if (AndroidCore.mode.value != 'vpn') await t.setMode('vpn');
      if (AndroidCore.appRoutingMode.value != 'selected') {
        await t.setRoutingEnabled(true);
      }
  }
  return true;
}

/// A small three-way switch on Home, shown when the user turned it on in
/// Settings.
class HomeModeSwitch extends StatefulWidget {
  const HomeModeSwitch({super.key});

  /// Tests replace it.
  static QuickModeTarget target = const AndroidQuickModeTarget();

  @override
  State<HomeModeSwitch> createState() => _HomeModeSwitchState();
}

class _HomeModeSwitchState extends State<HomeModeSwitch> {
  bool _busy = false;

  Future<void> _pick(QuickMode m) async {
    if (_busy || m == currentQuickMode()) return;
    final app = ArshiaScope.of(context);
    tapFeedback(app.prefs.haptics);
    setState(() => _busy = true);
    try {
      final done = await applyQuickMode(m, HomeModeSwitch.target);
      if (!done && mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                ArshiaScope(state: app, child: const SplitTunnelPage()),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final accent = AccentScope.of(context).accent;
    return ListenableBuilder(
      listenable: Listenable.merge([
        AndroidCore.mode,
        AndroidCore.appRoutingMode,
        AndroidCore.selectedAppsCount,
        AndroidCore.bypassAppsCount,
      ]),
      builder: (context, _) {
        final now = currentQuickMode();
        Widget item(QuickMode m, String label) {
          final on = m == now;
          return Expanded(
            child: Semantics(
              button: true,
              selected: on,
              label: '${s.mode}: $label',
              excludeSemantics: true,
              child: InkWell(
                key: ValueKey('quick-mode-${m.name}'),
                borderRadius: BorderRadius.circular(10),
                onTap: _busy ? null : () => unawaited(_pick(m)),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: on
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
                      fontSize: 12.5,
                      color: on ? Palette.text : Palette.textMuted,
                      fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        final bypass = AndroidCore.bypassAppsCount.value;
        return Opacity(
          opacity: _busy ? 0.6 : 1,
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Palette.graphite,
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: Palette.hairline),
                ),
                child: Row(
                  children: [
                    item(QuickMode.all, s.quickAll),
                    item(QuickMode.selected, s.quickSelected),
                    item(QuickMode.proxy, s.quickProxy),
                  ],
                ),
              ),
              // What the split choice does, in words, while it is on.
              if (now == QuickMode.selected && bypass > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    AppLocalizations.of(context).bypassAppsCount(bypass),
                    style: const TextStyle(
                      color: Palette.textMuted,
                      fontSize: 12.5,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
