package service

import (
	"context"
	"errors"
	"net"
	"testing"
	"time"

	"github.com/arshia8058/ArshiaVPN/core/internal/config"
	"github.com/arshia8058/ArshiaVPN/core/internal/evasion"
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
		WarpServices:   []string{"telegram", "instagram", "whatsapp", "youtube"},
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

// The anti-filter switches are applied wherever the network settings are
// (configureAPIRelay: startup and every settings save), so turning one
// off takes effect without restarting the app; with the operator tactics
// off, no operator is looked up for the WARP page or a connection.
func TestConfigureAPIRelayAppliesAntiFilterSwitches(t *testing.T) {
	t.Cleanup(func() {
		evasion.SetAddressesEnabled(true)
		evasion.SetOperatorTacticsEnabled(true)
	})
	n := config.Default().Network
	n.EvasionAddressesEnabled = false
	n.WarpOperatorTacticsEnabled = false
	if err := configureAPIRelay(n); err != nil {
		t.Fatal(err)
	}
	if evasion.AddressesEnabled() || evasion.OperatorTacticsEnabled() {
		t.Fatal("the switches were not applied")
	}
	if len(evasion.ServerAddresses().Spares) != 0 || evasion.GuardianAlternateAddress() != "" {
		t.Fatal("alternate addresses are still offered")
	}
	d := newTestDaemon(t)
	d.cfg.Network.WarpOperatorTacticsEnabled = false
	if op := d.operator(context.Background()); op.name != "" || op.country != "" {
		t.Fatalf("an operator was looked up with the tactics off: %+v", op)
	}
	if op := d.currentOperator(); op.key != "" {
		t.Fatalf("a cached operator is shown with the tactics off: %+v", op)
	}
	n.EvasionAddressesEnabled = true
	n.WarpOperatorTacticsEnabled = true
	if err := configureAPIRelay(n); err != nil {
		t.Fatal(err)
	}
	if !evasion.AddressesEnabled() || !evasion.OperatorTacticsEnabled() ||
		len(evasion.ServerAddresses().Spares) == 0 {
		t.Fatal("turning them back on did not apply")
	}
}
