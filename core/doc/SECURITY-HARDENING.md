# Security hardening (v3/core)

Changes made in response to the security audit (M1, M2, M3, L3). Each section
says what changed, why this design, and what it breaks.

## M1: local proxy login while the VPN runs

The local SOCKS5/HTTP proxy (`proxy.listen`, `127.0.0.1:10810`) had no login,
and every app on the phone can reach loopback.

**Design (least breaking).** On Android (private dashboard) the proxy asks for
a **random per-run login** while the VPN's TUN listener is open, that is in VPN
mode, when no app on the phone needs the proxy because the TUN already carries
everything. It is implemented as `SOCKSServer.AuthFunc`, evaluated per new
client, so it turns on and off with the TUN without restarting the engine
(`internal/service/localauth.go`).

| Situation | Before | After |
|---|---|---|
| VPN mode, no user login, loopback | open | per-run login |
| Proxy-only mode | open | open (unchanged) |
| User set a login | user's login | user's login (wins always) |
| Listen on LAN (`0.0.0.0`), no login | open + log warning | unchanged (user's explicit choice; set a login in Settings › Connection) |
| Desktop | unchanged | unchanged |

The login is letters/digits only. It reaches the app in `GET /api/status`
(`proxy.session_username`, `proxy.session_password`; behind the local API
token). The in-app updater (`app/lib/engine/updates.dart`) passes it as
`PROXY user:pass@127.0.0.1:port` to `HttpClient.findProxy`, which sends
`Proxy-Authorization: Basic` on CONNECT. The core's own use of the proxy
(WARP provisioning through `ProxyEndpoint`) takes it too.

Binding by UID was not chosen: Go cannot reliably read a loopback peer's UID
on Android 10+ (`/proc/net/tcp` is restricted).

**WARP's SOCKS (10830).** The Aether engine takes no SOCKS login (as far as
the core knows), so on Android it now always binds a **random** loopback port
instead of the well-known 10830. This is obscurity, not authentication; a
port scan can still find it while WARP runs.

**Breaks:** apps the user pointed at `127.0.0.1:10810` while VPN mode is on
(they are already inside the VPN, so this is not needed).

## M2: encrypted backups

`POST /api/backup/export {"passphrase"}` returns the backup zip sealed with
AES-256-GCM under `scrypt(N=2^15, r=8, p=1)` of the passphrase
(`internal/service/backupcrypt.go`; `golang.org/x/crypto/scrypt`, already in
`go.mod`). File layout: `"AVPNBAK1" | kdf | logN | r | p | salt(16) |
nonce(12) | ciphertext+tag`, the header authenticated as AAD. Minimum
passphrase: 8 characters. Opening caps `logN` at 20.

- `GET /api/backup` (the plain zip) answers **410**.
- `POST /api/backup/inspect|import {"data", "passphrase"}`: a missing or wrong
  passphrase is **422**; old plain-zip backups import without one.
- The export leaves out `warp/`, `dashboard.key`, `tun2socks.yml` and crash
  files besides what it skipped before.
- The app asks for the passphrase twice with a warning of what the file
  holds, and saves `ArshiaVPN-backup-<date>.avpnbackup`.

**Breaks:** unzipping a backup by hand into a data folder (it is not a zip).

## M3: pinned routing lists, no silent auto-bypass

`internal/routing/pins.go` pins every default list to an immutable URL (a
commit, or a release tag) and a SHA-256; a mismatch is refused and the old
file kept. Saved configs with the old branch/latest URLs are rewritten to the
pinned ones on load. A list URL the user typed is not pinned.

Bump the pins with `core/scripts/update-routing-pins.sh` after reviewing the
upstream diff. Until then the lists do not change (they go stale by design).

`CoreService.suggest()` adds the region's apps to the bypass only when the
`auto_suggest_apps` pref is on (default **off**; no UI for it yet). Users add
them with the existing "Suggested apps" button.

## L3: user CAs

`mobile/roots.go` no longer adds `/data/misc/keychain/certs-added` to
`SSL_CERT_DIR`; only the system/APEX store and the embedded GlobalSign roots
are trusted. Users behind a TLS-inspecting proxy whose CA they installed can
no longer sign in through it.
