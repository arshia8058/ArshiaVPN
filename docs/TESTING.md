# ArshiaVPN 2.3 — Testing

What is checked automatically, and what has **not** been checked yet because it needs a real phone and a Firefox
Account. Nothing in this list is claimed as working on a device until someone has tried it there.

## Automated (local and GitHub Actions)

| Check | Command | Where it ran for 2.1.0 |
|---|---|---|
| Go core: vet + tests | `cd core && go vet ./... && go test ./...` | sandbox (linux/arm64) and CI — pass |
| Go core: race detector | `go test -race ./...` | CI only (the sandbox has no C toolchain for `-race`) |
| Go core: staticcheck | `staticcheck -checks "SA*,-SA1019,-SA6002" ./...` | sandbox (staticcheck 2026.2.2) and CI — clean |
| Flutter: analyzer (strict casts/inference/raw types) | `cd app && flutter analyze` | sandbox and CI — no issues |
| Flutter: unit tests (`test/unit`) | `flutter test test/unit` | sandbox and CI — pass |
| Flutter: widget tests (`test/widgets`) | `flutter test test/widgets` | sandbox and CI — pass, incl. the WARP states and "every tab fits a small phone in both languages" |
| Screenshots | `ARSHIA_SHOTS=1 flutter test test/screenshots_test.dart --update-goldens` | sandbox; `docs/screenshots/v2/` (fake engine fixtures), incl. `home_warp_*`, `security_warp_*` |
| WARP engine download (pinned SHA-256), Kotlin/Gradle compile, NDK, gomobile | `android` job | CI only |
| APK metadata | `aapt2`, `apksigner verify`, androguard; `libaether.so` present per ABI | CI + after local signing |

The unit tests cover the logic that decides what the user sees: `CoreController` (Connected only after a passing
test), `SecurityReport` levels and score, `SmartSelector`, `StatsMonitor`, `SessionHistory`, `Prefs`, geo/world-map
projection, country names, Persian text rules, update manifest handling. The widget tests drive each screen with a
fake engine (`test/support/fake_api.dart`): connect/disconnect flow, the engine indicator (Mozilla direct / via
WARP backup / trying WARP / WARP tunnel lost), the WARP backup switch, servers list/map/favorites, split tunnel save,
automation switches, sign-in errors, small-screen overflow.

## Needs a real device (not yet verified)

- Sign-in with a real Firefox Account and quota display.
- **WARP backup:** that `libaether.so` runs from the native library folder on Android 8–15 (W^X, SELinux), registers
  with Cloudflare, connects, and that Mozilla is then reached through it on a network that blocks Mozilla (e.g. an
  Iranian mobile network); that the engine indicator switches to *via WARP backup*; that WARP stops on disconnect
  and on a network change; battery use while WARP runs.
- VPN connect over H2 and H3, traffic through the tunnel, Statistics numbers against real traffic.
- Kill switch: Always-on + Block connections without VPN, and the Security Center reading it (Android 10+).
- IPv6 and DNS leak behaviour (e.g. with an external leak test).
- Automation: connect on untrusted Wi-Fi / mobile data, trusted SSID (location permission), behaviour under Android
  12+ background-start limits (expected fallback: notification), after reboot.
- Reconnect with backoff after a network loss.
- Split tunnel modes with real apps; Quick Settings tile and home-screen widget.
- Install 2.1 over 2.0 in place (same key; checked only by certificate comparison). Over 1.x: uninstall first.
- Android 13 themed icon (monochrome layer) on a real launcher.
- RTL layout on real Persian-locale devices; small and large physical screens.

Please report device results in an issue with Android version, phone model and the app's log (Settings → Logs).
