package service

import (
	"crypto/rand"
	"encoding/hex"
	"sync"

	"github.com/arshia8058/ArshiaVPN/core/internal/proxy"
)

// The local SOCKS5/HTTP proxy (proxy.listen, 127.0.0.1:10810 by default)
// has no login unless the user sets one. On a phone any installed app can
// reach a loopback port, so while the VPN runs - when nothing on the phone
// needs the proxy, since every app's traffic already goes through the TUN -
// the proxy asks for a random login made for this run of the core
// (security audit M1). The app's own in-app updater reads it from
// GET /api/status (proxy.session_username / session_password, behind the
// local API token) and keeps working; the core's own requests through the
// proxy (WARP provisioning) take it from ProxyEndpoint.
//
// What stays as it was:
//   - "Proxy only" mode (no VPN): apps the user pointed at the proxy keep
//     working without a login, as the user set it up.
//   - A login the user set always wins, in every mode.
//   - The desktop: the lock is applied only with the private (Android)
//     dashboard.
//
// The TUN's own listener (tun.go) has always had a per-run login.

// localSession is the per-run login of the local proxy, made on first use.
type localSession struct {
	mu             sync.Mutex
	user, password string
}

func (s *localSession) get() (string, string) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.password == "" {
		s.user, s.password = "s-"+randomHex(6), randomHex(24)
	}
	return s.user, s.password
}

// randomHex is n random bytes as hex: letters and digits only, so the login
// fits a proxy URL (user:password@host) without escaping.
func randomHex(n int) string {
	b := make([]byte, n)
	_, _ = rand.Read(b)
	return hex.EncodeToString(b)
}

// localProxyLocked reports whether the local proxy asks for the per-run
// login now: on the phone, while the VPN's TUN listener is open.
func (d *Daemon) localProxyLocked() bool {
	return d.privateDashboard && d.localLock.Load()
}

// localProxySession is the login a client of the local proxy must present
// when the user set none: the per-run one while the VPN runs, else none.
func (d *Daemon) localProxySession() (user, password string, ok bool) {
	if !d.localProxyLocked() {
		return "", "", false
	}
	user, password = d.localSession.get()
	return user, password, true
}

// localProxyAuth is the proxy server's AuthFunc for a proxy without the
// user's own login.
func (d *Daemon) localProxyAuth() func() *proxyCredentials {
	return func() *proxyCredentials {
		user, password, ok := d.localProxySession()
		if !ok {
			return nil
		}
		return proxy.SOCKSCredentials(user, password)
	}
}

// proxyCredentials is the proxy package's login type.
type proxyCredentials = proxy.Credentials
