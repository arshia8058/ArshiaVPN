package evasion

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"testing"
)

// restoreToggles puts both switches back on, as they are by default, when
// the test ends: they are process-wide.
func restoreToggles(t *testing.T) {
	t.Helper()
	SetAddressesEnabled(true)
	SetOperatorTacticsEnabled(true)
	t.Cleanup(func() {
		SetAddressesEnabled(true)
		SetOperatorTacticsEnabled(true)
	})
}

// network.evasion_addresses_enabled off: no alternate address is offered,
// of Mozilla's servers or of Guardian; on again, they are back.
func TestAddressesSwitch(t *testing.T) {
	restoreToggles(t)
	if got := ServerAddresses(); len(got.Spares) == 0 || len(got.Candidates) == 0 ||
		len(got.LastResort) == 0 || len(got.Others("us.m1.fastly-masque.net")) == 0 {
		t.Fatalf("on: %+v", got)
	}
	if GuardianAlternateAddress() == "" {
		t.Fatal("on: no Guardian alternate address")
	}
	SetAddressesEnabled(false)
	got := ServerAddresses()
	if len(got.Spares) != 0 || len(got.Candidates) != 0 || got.Sample != 0 || got.Want != 0 ||
		len(got.LastResort) != 0 || got.Others == nil || len(got.Others("us.m1.fastly-masque.net")) != 0 {
		t.Fatalf("off: %+v", got)
	}
	if GuardianAlternateAddress() != "" {
		t.Fatal("off: a Guardian alternate address is still offered")
	}
	SetAddressesEnabled(true)
	if len(ServerAddresses().Spares) == 0 || GuardianAlternateAddress() == "" {
		t.Fatal("back on: the addresses did not return")
	}
}

// network.warp_operator_tactics_enabled off: the operator is not looked
// up, and the network memory is neither read nor written; what was kept
// before is still there when it is turned back on. The ways and the
// registration ahead of time are not operator tactics and stay.
func TestOperatorTacticsSwitch(t *testing.T) {
	restoreToggles(t)
	dir := t.TempDir()
	memory := NetworkMemory()
	memory.Note(dir, "AS58224", false)
	engineSaved(t, dir, "162.159.198.1:443")
	memory.Ready(dir, "AS58224", "fragment")
	if memory.Strikes(dir, "AS58224") != 1 || len(memory.Gateways(dir, "AS58224")) != 1 ||
		memory.Start(dir, "AS58224") != "fragment" {
		t.Fatal("on: the memory was not kept")
	}

	SetOperatorTacticsEnabled(false)
	fetched := false
	key, name, country := memory.Operator(context.Background(), func(context.Context, string) ([]byte, error) {
		fetched = true
		return nil, errors.New("must not be asked")
	})
	if fetched || key != "" || name != "" || country != "" {
		t.Fatalf("off: the operator was looked up: %q %q %q", key, name, country)
	}
	if memory.Strikes(dir, "AS58224") != 0 || len(memory.Gateways(dir, "AS58224")) != 0 ||
		memory.Start(dir, "AS58224") != "" {
		t.Fatal("off: the memory was read")
	}
	// Nothing is written either: a strike, a gateway and a check leave
	// the files as they were.
	before := map[string]string{}
	for _, f := range []string{"networks.json", "ways.json", filepath.Join("gateways", "AS58224.json"), lastConn} {
		raw, _ := os.ReadFile(filepath.Join(dir, f))
		before[f] = string(raw)
	}
	memory.Note(dir, "AS58224", false)
	memory.Note(dir, "AS58224", true)
	engineSaved(t, dir, "162.159.198.2:443")
	memory.Ready(dir, "AS58224", "sni")
	memory.Checked(dir, "AS58224", []string{"162.159.198.1:443"}, nil)
	for f, want := range before {
		if f == lastConn {
			continue // engineSaved rewrote it, as the engine itself would
		}
		raw, _ := os.ReadFile(filepath.Join(dir, f))
		if string(raw) != want {
			t.Errorf("off: %s was written", f)
		}
	}
	// The plain ways and registering ahead of time stay.
	if ways := Tunnels(); len(ways) == 0 || ways[0].Name != "sni" {
		t.Fatalf("off: the ways went: %+v", ways)
	}
	registered := false
	how, err := Prepare(context.Background(), func(context.Context, string) error {
		registered = true
		return nil
	}, "")
	if err != nil || !registered || how != "directly" {
		t.Fatalf("off: Prepare %q %v", how, err)
	}

	SetOperatorTacticsEnabled(true)
	if memory.Strikes(dir, "AS58224") != 1 || len(memory.Gateways(dir, "AS58224")) != 1 ||
		memory.Start(dir, "AS58224") != "fragment" {
		t.Fatal("back on: what was kept before was lost or changed while off")
	}
}
