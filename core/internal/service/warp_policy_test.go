package service

import (
	"context"
	"errors"
	"net"
	"testing"
	"time"

	"github.com/arshia8058/ArshiaVPN/core/internal/config"
	"github.com/arshia8058/ArshiaVPN/core/internal/proxy"
)

// ArshiaVPN: WARP may carry chosen traffic past Mozilla
// (routing.warp_services, the user's routing.warp rules and
// routing.warp_other_ports), but WARP alone is never the whole exit:
// network.warp_only is ignored and the rest leaves through Mozilla.
func TestWarpExitOnlyForChosenTraffic(t *testing.T) {
	if warpOnly(config.Network{WarpOnly: true}) {
		t.Fatal("network.warp_only must be ignored: WARP alone is not a location")
	}
	routing := config.Routing{
		WarpServices:   config.DefaultWarpServices,
		Warp:           []string{"domain:example.com"},
		WarpOtherPorts: true,
	}
	got := warpRules(routing)
	if len(got) == 0 || got[len(got)-1] != "domain:example.com" {
		t.Fatalf("routing.warp_services/warp rules must reach the router: %v", got)
	}
	d := newTestDaemon(t)
	proxy.SetWarpDial(func(context.Context, string, string) (net.Conn, error) {
		return nil, errors.New("not opened in this test")
	})
	t.Cleanup(func() { proxy.SetWarpDial(nil) })
	d.applyRouting(routing)
	if !proxy.WarpCarriesOtherPorts() {
		t.Fatal("routing.warp_other_ports must send other ports through WARP")
	}
	proxy.SetWarpOtherPorts(true)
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
