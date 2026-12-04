# ArshiaVPN — Architecture

ArshiaVPN has exactly one VPN engine: the Mozilla/Firefox engine inherited from
[armanlife/arman-vpn-client](https://github.com/armanlife/arman-vpn-client). Since 2.1 it has an optional **backup
way to Mozilla**: Cloudflare WARP, run by the Aether engine (`libaether.so`, a separate process the core starts) when
Mozilla's servers do not answer directly. The connections to Mozilla then go core → WARP (SOCKS5 on loopback) →
Cloudflare → Mozilla's proxy; Mozilla stays the exit. No WARP-only mode and no `routing.warp` rules
(`warpExitAllowed = false` in `core/internal/service/warp.go`). There is no other protocol (no
VLESS/VMess/Reality/sing-box) and no backend of ours. The core's own package map is in
[core/doc/ARCHITECTURE.md](../core/doc/ARCHITECTURE.md); this page covers the Android app around it.

```mermaid
flowchart TB
  subgraph Flutter["Flutter app (app/lib)"]
    UI["ui/ — 5 tabs: Home (orbit), Servers (list + world map),<br/>Security Center, Statistics, Settings<br/>(History, Automation, Split tunnel, Accounts, Advanced, About)"]
    ENG["engine/ — CoreApi (local HTTP API of the core),<br/>CoreController (state machine), AndroidCore (method channels)"]
    SRV["servers/ — ServerCatalog (countries → cities),<br/>SmartSelector, OutcomeTracker, geo + world dots"]
    MON["monitor/ — StatsMonitor (speed/bytes/tests from status),<br/>SessionHistory (local JSON)"]
    SEC["security/ — SecurityReport (checks + levels),<br/>Protection (Android's answers)"]
    STO["storage/ — Prefs (favorites, automation, trusted Wi-Fi)"]
  end
  subgraph Android["Kotlin (app/android)"]
    MA["MainActivity — channels: core, protection, automation, apps"]
    CS["CoreService — VpnService, foreground notification,<br/>reconnect with exponential backoff"]
    AU["Automation — NetworkReceiver (PendingIntent network callback),<br/>BootReceiver, offer notification"]
    TS["Tun2Socks — hev-socks5-tunnel (NDK)"]
    QT["QuickTile, ConnectWidget"]
  end
  CORE["Go core — gomobile core.aar (core/mobile):<br/>SOCKS5, DoH, FxA, Guardian, H2/H3 MASQUE sessions,<br/>Traffic(), cities[]"]
  UI --> ENG & SRV & MON & SEC & STO
  ENG <-->|MethodChannel| MA
  SEC -->|MethodChannel| MA
  MA --> CS
  AU --> CS
  CS --> TS -->|SOCKS5| CORE
  ENG <-->|local API, token| CORE
  CORE -->|"FxA OAuth, Guardian pass,<br/>Remote Settings server list"| MOZ[("Mozilla services")]
  CORE ==>|"TLS / HTTP/2 / HTTP/3 MASQUE"| PROXY[("Mozilla proxies")]
  CORE -.->|"backup: starts, SOCKS5 127.0.0.1"| AE["Aether (libaether.so)"]
  AE -.->|"MASQUE over HTTP/2"| CF[("Cloudflare WARP")]
  CF -.->|"the same TLS/H2 to Mozilla"| PROXY
```

## Rules the code keeps

- **No fake state.** `CoreController` reports Connected only when the core runs *and* a connection test through it
  passed (and, through the WARP backup, while WARP has its tunnel). `engine/engine_path.dart` names the path from
  the core's status (`warp.active`, `warp.starting`); Home, Security and History show it. Every figure on Home/Statistics comes from the core's status (`StatsMonitor`, polled every 2 s) or its
  `Traffic()` counters; nothing is estimated or animated as data.
- **Unknown stays unknown.** `SecurityReport` levels: *verified* (measured now), *configured* (true by how the VPN is
  set up: routes, DNS), *attention*, *off*, *unavailable* (Android or the engine does not tell). The protection score
  counts unavailable checks as half, never as passed.
- **Cities.** The core exposes every usable city per location (`cities[]`); the user picks a country and the engine
  picks the city/server. The UI shows the city in use from status.
- **Smart select** ranks locations by measured delay, this phone's success history (neutral prior) and reachability.
  Mozilla publishes no server load, so none is shown.

## Android specifics

| Feature | How | Limits |
|---|---|---|
| Kill switch | Android's *Always-on VPN* + *Block connections without VPN*; `CoreService` reads `isAlwaysOn`/`isLockdownEnabled` (API 29+) | Apps cannot enable it; shown as unavailable below Android 10 |
| IPv6 leak | VPN routes `::/0` into the tunnel | — |
| DNS | VPN DNS server answered inside the tunnel (core FakeDNS/DoH) | — |
| Auto-connect | `ConnectivityManager` PendingIntent callback → `NetworkReceiver` → `Automation.evaluate`; once per network | Android 12+ background-start limits: falls back to a notification; needs VPN permission granted once |
| Trusted Wi-Fi | SSID via `WifiManager` | Needs location permission + location on |
| Reconnect | `CoreService` retries after the core gives up: first delay, doubling up to a max, reset on success | Only while the VPN mode is on |
| Boot | `BootReceiver` (BOOT_COMPLETED, MY_PACKAGE_REPLACED) re-registers the network callback | Does not start the VPN by itself; Always-on VPN does that |
| Split tunnel | `addAllowedApplication` / `addDisallowedApplication` | — |

## Build and release

`.github/workflows/android.yml`: `test` job (go vet/test, staticcheck, flutter analyze/test) and `govulncheck` job
(core) → `android` job (gomobile bind; a debug APK first, kept only as the `ArshiaVPN-android-debug` artifact; then
`flutter build apk` split + universal release, with the release key written just before that step and deleted in an
`always()` step right after it; unsigned zipaligned copies via `scripts/strip_apk_signature.py`) → `release` job on
`v*` tags only when release-key secrets exist; it publishes only the release APKs and `SHA256SUMS.txt`, never the
debug APK. Otherwise the release is published with APKs signed outside CI. Every action is pinned to a full commit
SHA; `.github/dependabot.yml` proposes weekly updates for actions, Go modules and pub packages. Version codes: since
2.3.1 every APK of a release has pubspec's build number (`force-version-code-ignoring-abi=true`), so any of them
installs over any earlier release; CI fails a build whose APKs disagree or whose build number is not above 6300.
