# Changelog

## Unreleased

### New app icon / آیکون جدید برنامه

- **en:** A new mark everywhere on Android: a bold geometric "A" of two glowing emerald strokes with a keyhole in
  its crossbar, on a polished black/graphite glass tile with a neon green underglow. Adaptive launcher icon as
  vectors (foreground in the 66 dp safe zone, glass background, monochrome layer for Android 13 themed icons),
  legacy and round PNGs for every density, Play Store 512 px icon, notification and Quick Settings icons (a
  simplified silhouette whose keyhole still reads at 24 dp), the launch screen and Android 12+ splash, the
  home-screen widget's buttons, the Android TV banner, and the in-app logo (header, About, sign-in dialog), which
  replaces the globe-in-shield. Vector masters in `app/assets/branding/`; all made by `app/tool/arshia_icons.py`.
  Screenshots regenerated.
- **fa:** نشان تازه در همه‌جای اندروید: حرف «A» هندسی و پررنگ از دو خط زمردی درخشان که در میله‌ی وسطش یک سوراخ
  کلید است، روی کاشی شیشه‌ای براق مشکی/گرافیتی با درخشش نئونی سبز از پایین. آیکون تطبیقی لانچر به‌صورت برداری
  (پیش‌زمینه در محدوده‌ی امن ۶۶dp، پس‌زمینه‌ی شیشه‌ای، لایه‌ی تک‌رنگ برای آیکون‌های تم‌دار اندروید ۱۳)، PNGهای
  قدیمی و گرد برای همه‌ی تراکم‌ها، آیکون ۵۱۲ پیکسلی Play Store، آیکون اعلان و کاشی تنظیمات سریع (نسخه‌ی ساده‌شده
  که سوراخ کلیدش در ۲۴dp هم دیده می‌شود)، صفحه‌ی شروع و اسپلش اندروید ۱۲ به بعد، دکمه‌های ویجت صفحه‌ی اصلی، بنر
  Android TV و لوگوی داخل برنامه (سربرگ، درباره، پنجره‌ی ورود) به‌جای کره‌ی داخل سپر. فایل‌های برداری اصلی در
  `app/assets/branding/`؛ همه با `app/tool/arshia_icons.py` ساخته می‌شوند. اسکرین‌شات‌ها دوباره ساخته شدند.

### Tests

- `go test -race` found two more test-only data races: a test shortening the UDP keepalive times
  (`proxy/udp_h2.go`) or the adapter check (`tunservice/session.go`) while an earlier test's connection or session
  still read them. Those durations are now atomic.

## 2.1.0 — 2026-12-02

### From upstream Arman VPN 1.0.21 (2026-12-01)

Compared: upstream `48228f9` (1.0.20 update notice, the commit ArshiaVPN was imported from) → tag `v1.0.21`
(`feb27ff`), 142 files.

Ported:

- **Cloudflare WARP as a backup way to Mozilla** — `core/internal/warp` (runs the Aether engine as a separate
  process, SOCKS5 on loopback, restart with backoff, gateway search), `core/internal/service/warp*.go` (direct
  first, WARP after a 5 s head start and a failed direct connect; `GET /api/warp`, `POST /api/warp/test`,
  `POST /api/warp/clear`; `warp` in `/api/status`), `proxy/warp_session.go`, `network.warp_enabled` (on by default),
  the WARP page (`app/lib/ui/warp_details.dart`), Cloudflare logo, `SetWarpEngine` / `libaether.so` packaging.
- Upstream proxy: SOCKS5/HTTP auto-detection (`resolver/detect.go`, `resolver/httpconnect.go`) and a test endpoint
  (`POST /api/upstream-proxy/test`).
- Guardian route remembered per network (by operator, apart through a proxy), `netstate` network label.
- Edge scan sends a probe request to prove data flows; edge/route fixes; bursts of refusals at the connection limit
  are reported once (`proxy/repeated.go`, `proxy/socks.go`); renewal starts a new session when there is no pass.
- `localhost` never asked of DNS (`egress`); stale temporary files removed (`securefile.RemoveStale`).
- The phone's time zone in the core (`mobile.SetTimeZone`): data-usage days start at local midnight, not 03:30
  Tehran time.
- App: update-notice snooze (3 days), WARP failure texts, `warp` connection route colour, new flags (ir, az, bd, cn,
  hu, id, ru, sa, tr, tw, vn), translations for the new strings (Persian included), Android 13 themed (monochrome)
  launcher icon — redrawn from ArshiaVPN's own logo.

Changed for ArshiaVPN (Mozilla stays the only engine and the only exit):

- `network.warp_only` ("WARP alone, never Mozilla") is ignored by the core and not offered in the app.
- `network.warp_always` is not offered; the switch writes it off.
- `routing.warp` rules (upstream sends Telegram, Instagram, WhatsApp and YouTube through WARP *instead of* Mozilla)
  never reach the router.
- The WARP engine stops when the VPN is turned off (upstream keeps it while the core runs).

Skipped: desktop-only changes (Windows/macOS/Linux build scripts and installers, `desktop_integration.dart`,
desktop web dashboard pages beyond the core's embedded files), the upstream `overview_page`/`mobile_shell`/
`welcome_page` UI (replaced by ArshiaVPN's own screens), the optional private build profile (`build-profile`
action, needs upstream's secrets), `.github/updates.json`.

### ArshiaVPN

- Settings → **Backup connection (Cloudflare WARP)** (en/fa) with *WARP backup details*; disabled with "Not part of
  this build" when the engine is missing.
- Home and Security Center show the engine in use: *Mozilla · direct*, *Trying the WARP backup…*, or
  *Mozilla · via WARP backup*. Statistics show the session's engine and how many sessions used WARP; History marks
  WARP sessions (`engine` in `arshia_history.json`).
- Attribution: NOTICE, README, About → Open-source licenses (Aether, AGPLv3).
- CI: pinned WARP engine download (SHA-256 checked) into `jniLibs`, APKs checked for `libaether.so`,
  `go test -race`, staticcheck (correctness checks).

### Bugs found and fixed in the debug pass

1. **Connected while the WARP backup had no tunnel** — `coreReportsConnected` now also requires WARP's tunnel when
   the connections go through it (test: `a WARP backup without its tunnel is never shown connected`).
2. **WARP engine kept running after disconnect** — the core stays up with the proxy off while the app is open, and
   the Aether process kept its Cloudflare tunnel; turning the proxy off now stops it (`TestProxyOffDropsWarp`).
3. **Overlapping history writes** — two saves could write the same `.tmp` file at once and corrupt or lose the
   history; saves are now serialized.
4. **Possible ANR on closing the app** — `MainActivity.onDestroy` stopped the core on the UI thread (waits up to
   15 s plus the WARP engine); now on a background thread. `startCore` runs off the UI thread, `startCore`/`stopCore`
   are synchronized, and a stop is skipped when the VPN was turned on meanwhile.
5. **Thread leak** — each `MainActivity` created an executor that was never shut down; now shut down in
   `onDestroy`, and late channel calls are refused cleanly instead of throwing `RejectedExecutionException`.
6. **Long status lines** on Home (WARP messages, Persian) could overflow on small phones — centred, two lines max,
   ellipsis.
7. `update_manifest_test` failed on arm64 hosts (the fixture had no Linux arm64 archive); it was wrongly blamed on
   the sandbox proxy in TESTING.md.
8. Strict analysis (`strict-casts`, `strict-inference`, `strict-raw-types`) enabled; two inference issues fixed.
9. staticcheck: no correctness bug in the core; two intentional patterns annotated.
10. Test harness: settings taps under the navigation bar (now scrolled into view).
11. **Data race in the core's network watcher** (found by the new `go test -race` step) — `watchNetwork` read the
    test-replaceable `networkNow`/`networkWatchInterval` from a goroutine that can outlive `Daemon.Run`; Run now
    passes them in.

## 2.0.0 — 2026-12-02

5-tab UI (Home orbit, Servers list + world map, Security Center, Statistics, Settings), History, Automation, Split
tunnel, Persian/English, new release key (uninstall 1.x first). See the README.

## 1.0.0 — 2026-12-01

First ArshiaVPN release: Android-only rebrand of Arman VPN 1.0.20.
