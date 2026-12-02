import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../security/protection.dart';
import '../storage/prefs.dart';
import 'app.dart';
import 'components.dart';
import 'strings.dart';
import 'theme.dart';

/// Hands the automation choices to the Android service, which watches the
/// network even while the app is closed.
Future<void> pushAutomation(UserPrefs p) => Protection.setAutomation(
  untrustedWifi: p.autoConnectUntrustedWifi,
  mobileData: p.autoConnectMobileData,
  reconnect: p.autoReconnect,
  trusted: p.trustedSsids,
);

/// When ArshiaVPN connects by itself.
class AutomationPage extends StatefulWidget {
  const AutomationPage({super.key});

  @override
  State<AutomationPage> createState() => _AutomationPageState();
}

class _AutomationPageState extends State<AutomationPage> {
  ProtectionInfo _info = const ProtectionInfo();

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  Future<void> _read() async {
    final i = await Protection.info();
    if (mounted) setState(() => _info = i);
  }

  void _set(UserPrefs p, void Function() change) {
    change();
    unawaited(pushAutomation(p));
  }

  @override
  Widget build(BuildContext context) {
    final app = ArshiaScope.of(context);
    final s = S.of(context);
    final p = app.prefs;
    final net = _info.network;
    final wifiLine = net.type != 'wifi'
        ? s.noWifi
        : net.ssidKnown && net.ssid.isNotEmpty
        ? s.currentWifi(net.ssid)
        : s.unknownWifi;
    return Scaffold(
      appBar: AppBar(title: Text(s.automation)),
      body: SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: p,
          builder: (context, _) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              CardList(
                children: [
                  SwitchRow(
                    title: s.autoLaunch,
                    value: p.autoConnectOnLaunch,
                    onChanged: (v) => p.update(autoConnectOnLaunch: v),
                  ),
                  SwitchRow(
                    title: s.autoReconnect,
                    subtitle: s.autoReconnectBody,
                    value: p.autoReconnect,
                    onChanged: (v) => _set(p, () => p.update(autoReconnect: v)),
                  ),
                  SwitchRow(
                    title: s.autoMobile,
                    value: p.autoConnectMobileData,
                    onChanged: (v) =>
                        _set(p, () => p.update(autoConnectMobileData: v)),
                  ),
                  SwitchRow(
                    title: s.autoUntrusted,
                    subtitle: s.autoUntrustedBody,
                    value: p.autoConnectUntrustedWifi,
                    onChanged: (v) =>
                        _set(p, () => p.update(autoConnectUntrustedWifi: v)),
                  ),
                ],
              ),
              SectionLabel(s.trustedNetworks),
              GlassCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      wifiLine,
                      style: const TextStyle(color: Palette.textSoft),
                    ),
                    const SizedBox(height: 10),
                    if (!_info.locationPermission) ...[
                      Text(
                        s.locationWhy,
                        style: const TextStyle(
                          color: Palette.textMuted,
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: () async {
                          await Protection.requestLocation();
                          await _read();
                        },
                        child: Text(s.grantLocation),
                      ),
                    ] else if (net.type == 'wifi' &&
                        net.ssidKnown &&
                        net.ssid.isNotEmpty &&
                        !p.trustedSsids.contains(net.ssid))
                      FilledButton(
                        onPressed: () => _set(
                          p,
                          () => p.update(
                            trustedSsids: [...p.trustedSsids, net.ssid],
                          ),
                        ),
                        child: Text(s.trustCurrent),
                      ),
                  ],
                ),
              ),
              if (p.trustedSsids.isNotEmpty) ...[
                const SizedBox(height: 8),
                CardList(
                  children: [
                    for (final ssid in p.trustedSsids)
                      ListTile(
                        title: Text(ssid),
                        trailing: IconButton(
                          tooltip: s.remove,
                          icon: const Icon(Icons.close_rounded, size: 20),
                          onPressed: () => _set(
                            p,
                            () => p.update(
                              trustedSsids: [...p.trustedSsids]..remove(ssid),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              Text(
                s.automationLimits,
                style: const TextStyle(
                  color: Palette.textMuted,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
