package service

import (
	"time"

	"testing"

	"github.com/arshia8058/ArshiaVPN/core/internal/config"
)

// ArshiaVPN keeps Mozilla as the only exit: WARP may only carry the way to
// Mozilla (network.warp_enabled), never the traffic itself.
func TestWarpNeverReplacesMozilla(t *testing.T) {
	if warpOnly(config.Network{WarpOnly: true}) {
		t.Fatal("network.warp_only must be ignored: WARP is only a backup way to Mozilla")
	}
	if got := warpRules(config.Routing{Warp: config.DefaultWarpRules}); len(got) != 0 {
		t.Fatalf("routing.warp rules must not reach the router: %v", got)
	}
}

func TestWarpBackupOnByDefault(t *testing.T) {
	if !config.Default().Network.WarpEnabled {
		t.Fatal("the WARP backup is on by default, as upstream")
	}
}

// Turning the proxy off ends the WARP backup: its engine must not keep a
// tunnel up in the background while the VPN is off.
func TestProxyOffDropsWarp(t *testing.T) {
	d := newTestDaemon(t)
	d.setOn(true)
	warpActive.Store(true)
	t.Cleanup(func() { warpActive.Store(false) })
	d.setOn(false)
	deadline := time.Now().Add(2 * time.Second)
	for warpActive.Load() && time.Now().Before(deadline) {
		time.Sleep(10 * time.Millisecond)
	}
	if warpActive.Load() {
		t.Fatal("WARP still carries the connections after the proxy was turned off")
	}
}
