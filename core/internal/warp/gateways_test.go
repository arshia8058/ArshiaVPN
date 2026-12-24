package warp

import (
	"context"
	"os"
	"path/filepath"
	"slices"
	"sync/atomic"
	"testing"
	"time"

	"github.com/arshia8058/ArshiaVPN/core/internal/evasion"
)

// fakeGateways answers handshakes as the gateways in delays do, after
// their delay; the others never answer.
func fakeGateways(t *testing.T, delays map[string]time.Duration, sni *atomic.Value) {
	t.Helper()
	old := probeSNI
	t.Cleanup(func() { probeSNI = old })
	probeSNI = func(ctx context.Context, gateway, name string) (bool, error) {
		if sni != nil && ctx.Err() == nil {
			sni.Store(name)
		}
		d, ok := delays[gateway]
		if !ok {
			<-ctx.Done()
			return false, ctx.Err()
		}
		select {
		case <-time.After(d):
			return true, nil
		case <-ctx.Done():
			return false, ctx.Err()
		}
	}
}

// Those that answered come first, the quickest first; one that does not
// answer costs no more than gatewayCheckMore after the first answer.
func TestPickGateways(t *testing.T) {
	fakeGateways(t, map[string]time.Duration{"b:443": 80 * time.Millisecond, "c:443": 10 * time.Millisecond}, nil)
	start := time.Now()
	answered, silent := pickGateways(context.Background(), []string{"a:443", "b:443", "c:443"}, "x.example")
	if !slices.Equal(answered, []string{"c:443", "b:443"}) || !slices.Equal(silent, []string{"a:443"}) {
		t.Fatalf("answered %v silent %v", answered, silent)
	}
	if took := time.Since(start); took > gatewayCheckMore+500*time.Millisecond {
		t.Fatalf("took %s", took)
	}
}

// The check uses the way's server name, or the one set by hand, and hands
// the engine those that answered.
func TestCheckGateways(t *testing.T) {
	dir := t.TempDir()
	memory := evasion.NetworkMemory()
	for _, peer := range []string{"10.0.0.1:443", "10.0.0.2:443"} {
		saveLastConn(t, dir, peer)
		memory.Ready(dir, "AS58224", "")
	}
	var sni atomic.Value
	fakeGateways(t, map[string]time.Duration{"10.0.0.1:443": 0}, &sni)
	e := &Engine{}
	network := "AS58224"
	e.network.Store(&network)
	e.checkGateways(context.Background(), dir, evasion.Tunnel{Name: "plain"}, "")
	if sni.Load() != defaultSNI {
		t.Fatalf("server name %q", sni.Load())
	}
	if got := memory.Gateways(dir, "AS58224"); !slices.Contains(got, "10.0.0.2:443") {
		t.Fatalf("one miss dropped a gateway: %v", got)
	}
	e.SetOptions(Options{SNI: "set.example"})
	e.checkGateways(context.Background(), dir, evasion.Tunnel{Name: "sni"}, "")
	if sni.Load() != "set.example" {
		t.Fatalf("server name %q", sni.Load())
	}
	// A gateway set by hand: no check.
	sni.Store("")
	e.SetOptions(Options{Endpoint: "1.2.3.4:443"})
	e.checkGateways(context.Background(), dir, evasion.Tunnel{Name: "sni"}, "a.example")
	if sni.Load() != "" {
		t.Fatal("checked with a gateway set by hand")
	}
}

// A check called off (Mozilla connected first) counts no miss: four
// such checks, one more than a gateway may miss, keep the gateways.
func TestCalledOffCheckCountsNoMiss(t *testing.T) {
	dir := t.TempDir()
	memory := evasion.NetworkMemory()
	for _, peer := range []string{"10.0.0.1:443", "10.0.0.2:443"} {
		saveLastConn(t, dir, peer)
		memory.Ready(dir, "AS58224", "")
	}
	var sni atomic.Value
	fakeGateways(t, map[string]time.Duration{}, &sni)
	e := &Engine{}
	network := "AS58224"
	e.network.Store(&network)
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	for range 4 {
		e.checkGateways(ctx, dir, evasion.Tunnel{Name: "plain"}, "")
	}
	if got := memory.Gateways(dir, "AS58224"); len(got) != 2 {
		t.Fatalf("called-off checks dropped gateways: %v", got)
	}
}

func saveLastConn(t *testing.T, dir, peer string) {
	t.Helper()
	body := "peer = \"" + peer + "\"\ncarrier = \"masque-h2\"\nrecent = [\"" + peer + "\"]\n"
	if err := os.WriteFile(filepath.Join(dir, "aether-masque-lastconn.toml"), []byte(body), 0o600); err != nil {
		t.Fatal(err)
	}
}

// network.warp_operator_tactics_enabled off: the gateways kept for the
// operator are not checked before the engine starts (no handshake is
// made for them, and none is handed over).
func TestCheckGatewaysOffWithOperatorTactics(t *testing.T) {
	dir := t.TempDir()
	evasion.SetOperatorTacticsEnabled(true)
	t.Cleanup(func() { evasion.SetOperatorTacticsEnabled(true) })
	memory := evasion.NetworkMemory()
	saveLastConn(t, dir, "10.0.0.1:443")
	memory.Ready(dir, "AS58224", "")
	var sni atomic.Value
	fakeGateways(t, map[string]time.Duration{"10.0.0.1:443": 0}, &sni)
	e := &Engine{}
	network := "AS58224"
	e.network.Store(&network)
	evasion.SetOperatorTacticsEnabled(false)
	e.checkGateways(context.Background(), dir, evasion.Tunnel{Name: "plain"}, "")
	if sni.Load() != nil {
		t.Fatalf("off: a gateway was checked with %q", sni.Load())
	}
}
