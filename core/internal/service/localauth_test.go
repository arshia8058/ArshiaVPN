package service

import (
	"strings"
	"testing"
)

// On the phone the local proxy asks for the per-run login only while the
// VPN's TUN listener is open; the login is the same for the whole run and
// fits a proxy URL.
func TestLocalProxyLockedWhileTunOpen(t *testing.T) {
	d := newTestDaemon(t)
	d.privateDashboard = true
	auth := d.localProxyAuth()
	if auth() != nil {
		t.Fatal("locked before the VPN started")
	}
	if _, _, _, err := d.OpenTunListener(); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(d.CloseTunListener)
	first := auth()
	if first == nil {
		t.Fatal("not locked while the VPN runs")
	}
	user, password, ok := d.localProxySession()
	if !ok || user == "" || len(password) < 32 || strings.ContainsAny(user+password, ":@/%") {
		t.Fatalf("login %q %q %t", user, password, ok)
	}
	if again, _, _ := d.localProxySession(); again != user {
		t.Fatal("the login changed within a run")
	}
	d.CloseTunListener()
	if auth() != nil {
		t.Fatal("still locked after the VPN stopped")
	}
}

// The desktop keeps the proxy as the user set it, whatever the TUN does.
func TestLocalProxyNotLockedOnDesktop(t *testing.T) {
	d := newTestDaemon(t)
	if _, _, _, err := d.OpenTunListener(); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(d.CloseTunListener)
	if d.localProxyAuth()() != nil {
		t.Fatal("locked on the desktop")
	}
}

// Two runs of the core get different logins.
func TestLocalProxyLoginPerRun(t *testing.T) {
	var a, b localSession
	ua, pa := a.get()
	ub, pb := b.get()
	if ua == ub || pa == pb {
		t.Fatal("two runs share a login")
	}
}
