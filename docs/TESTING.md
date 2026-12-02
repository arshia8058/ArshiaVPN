# ArshiaVPN 2.0 — Testing

What is checked automatically, and what has **not** been checked yet because it needs a real phone and a Firefox
Account. Nothing in this list is claimed as working on a device until someone has tried it there.

## Automated (local and GitHub Actions)

| Check | Command | Where it ran for 2.0.0 |
|---|---|---|
| Go core: vet + tests (29 packages) | `cd core && go vet ./... && go test ./...` | sandbox (linux/arm64) and CI (ubuntu-24.04) — pass |
| Flutter: analyzer | `cd app && flutter analyze` | sandbox and CI — no issues |
| Flutter: unit tests (`test/unit`, 28 files) | `flutter test test/unit` | CI — pass. In the sandbox one test, `update_manifest_test` "compact metadata checks publication…", fails only because the sandbox's HTTP proxy intercepts the local test server; it passes on CI |
| Flutter: widget tests (`test/widgets`) | `flutter test test/widgets` | sandbox and CI — pass, including "every tab fits a small phone in both languages" (320×568 logical, en + fa) |
| Screenshots | `ARSHIA_SHOTS=1 flutter test test/screenshots_test.dart --update-goldens` | sandbox; written to `docs/screenshots/v2/` (fake engine fixtures) |
| Kotlin/Gradle compile, NDK build of hev-socks5-tunnel, gomobile bind | `android` job | CI only (the sandbox cannot run the Android toolchain) |
| APK metadata | `aapt2 dump badging`, `apksigner verify`, androguard | CI + after local signing: package `com.arshia.vpn`, versionName 2.0.0, minSdk 26 |

The unit tests cover the logic that decides what the user sees: `CoreController` (Connected only after a passing
test), `SecurityReport` levels and score, `SmartSelector`, `StatsMonitor`, `SessionHistory`, `Prefs`, geo/world-map
projection, country names, Persian text rules, update manifest handling. The widget tests drive each screen with a
fake engine (`test/support/fake_api.dart`): connect/disconnect flow, servers list/map/favorites, split tunnel save,
automation switches, sign-in errors, small-screen overflow.

## Needs a real device (not yet verified)

- Sign-in with a real Firefox Account and quota display.
- VPN connect over H2 and H3, traffic through the tunnel, Statistics numbers against real traffic.
- Kill switch: Always-on + Block connections without VPN, and the Security Center reading it (Android 10+).
- IPv6 and DNS leak behaviour (e.g. with an external leak test).
- Automation: connect on untrusted Wi-Fi / mobile data, trusted SSID (location permission), behaviour under Android
  12+ background-start limits (expected fallback: notification), after reboot.
- Reconnect with backoff after a network loss.
- Split tunnel modes with real apps; Quick Settings tile and home-screen widget.
- Install over a phone that had 1.x: must uninstall 1.x first (new signing key).
- RTL layout on real Persian-locale devices; small and large physical screens.

Please report device results in an issue with Android version, phone model and the app's log (Settings → Logs).
