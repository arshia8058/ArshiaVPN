package service

import (
	"context"
	"fmt"
	"os"
	"testing"
	"time"

	"github.com/arshia8058/ArshiaVPN/core/internal/proxy"
	"github.com/arshia8058/ArshiaVPN/core/internal/warp"
)

// fakeWarp makes this test binary stand in for the WARP engine: "ready"
// has a tunnel and keeps it; "drop" loses it a moment later.
const fakeWarp = "ARSHIA_VPN_TEST_FAKE_WARP"

func TestMain(m *testing.M) {
	if mode := os.Getenv(fakeWarp); mode != "" {
		fmt.Println("[Wed 2026-12-02 3:30 PM (UTC+03:30) INFO  aether::socks] [+] socks5 server listening on 127.0.0.1:1")
		if mode == "drop" {
			time.Sleep(400 * time.Millisecond)
			fmt.Println("[Wed 2026-12-02 3:30 PM (UTC+03:30) WARN  aether::masque] [-] MASQUE tunnel ended: test; reconnecting")
		}
		time.Sleep(time.Minute)
		os.Exit(0)
	}
	os.Exit(m.Run())
}

// startFakeWarp runs the fake engine as WARP, carrying the connections.
// Upstream's helper also takes the idle grace period; ArshiaVPN stops
// the engine at once when the proxy turns off (idleWarp), so a grace
// passed here is ignored.
func startFakeWarp(t *testing.T, mode string, _ ...time.Duration) *Daemon {
	t.Helper()
	d := newTestDaemon(t)
	bin, err := os.Executable()
	if err != nil {
		t.Fatal(err)
	}
	t.Setenv(fakeWarp, mode)
	warp.SetBinary(bin)
	t.Cleanup(func() {
		warp.Default.Stop()
		warp.SetBinary("")
		warpActive.Store(false)
	})
	if _, err := warp.Default.StartWith(t.TempDir(), "", ""); err != nil {
		t.Fatal(err)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	if err := warp.Default.WaitReady(ctx); err != nil {
		t.Fatal(err)
	}
	warpActive.Store(true)
	return d
}

// A connection while WARP carries the connections but has no tunnel does
// not wait on that engine: it is stopped, and the connection decides anew.
func TestWarpWithoutTunnelStartsAgain(t *testing.T) {
	d := startFakeWarp(t, "drop")
	deadline := time.Now().Add(3 * time.Second)
	for warp.Default.Ready() {
		if time.Now().After(deadline) {
			t.Fatal("the fake tunnel did not end")
		}
		time.Sleep(20 * time.Millisecond)
	}
	d.cfg.Network.WarpEnabled = true
	var throughWarp bool
	_, err := d.connectWithWarp(context.Background(), func() (*proxy.Controller, error) {
		throughWarp = warpActive.Load()
		return nil, nil
	})
	if err != nil || throughWarp {
		t.Fatalf("connected through the engine without a tunnel: err=%v", err)
	}
	if warp.Default.Address() != "" {
		t.Fatal("the engine without a tunnel still runs")
	}
}

// With a tunnel, the engine that carries the connections is kept.
func TestWarpWithTunnelKept(t *testing.T) {
	d := startFakeWarp(t, "ready")
	d.cfg.Network.WarpEnabled = true
	var throughWarp bool
	if _, err := d.connectWithWarp(context.Background(), func() (*proxy.Controller, error) {
		throughWarp = warpActive.Load()
		return nil, nil
	}); err != nil || !throughWarp {
		t.Fatalf("a working WARP was dropped: err=%v", err)
	}
}

// A stop forgets that WARP carried the connections: the phone's process
// hosts the next start.
func TestWarpForgottenAfterShutdown(t *testing.T) {
	d := newTestDaemon(t)
	d.mu.Lock()
	d.cfg.Dashboard.Listen = "127.0.0.1:0"
	d.mu.Unlock()
	done := make(chan error, 1)
	go func() { done <- d.Run() }()
	warpActive.Store(true)
	t.Cleanup(func() { warpActive.Store(false) })
	d.Shutdown()
	select {
	case <-done:
	case <-time.After(10 * time.Second):
		t.Fatal("run did not return")
	}
	if warpActive.Load() {
		t.Fatal("WARP is still taken for carrying the connections")
	}
}

// waitWarp waits until the WARP engine runs (running) or not.
func waitWarp(running bool, wait time.Duration) bool {
	deadline := time.Now().Add(wait)
	for {
		if (warp.Default.Address() != "") == running {
			return true
		}
		if time.Now().After(deadline) {
			return false
		}
		time.Sleep(20 * time.Millisecond)
	}
}
