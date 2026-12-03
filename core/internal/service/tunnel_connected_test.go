package service

import (
	"testing"
	"time"

	"github.com/arshia8058/ArshiaVPN/core/internal/proxy"
)

// connectedView is the state the phone calls connected: a running proxy whose
// connection test passed after it started.
func connectedView() StatusView {
	at := time.Date(2026, 12, 3, 10, 0, 0, 0, time.UTC)
	return StatusView{
		State:    engineState{Phase: PhaseRunning},
		Proxy:    &proxyView{StartedAt: at.Add(-time.Minute)},
		LastTest: &proxy.ConnectionTestResult{At: at, OK: true},
	}
}

// TestTunnelConfirmed pins the rule the notification, the widget and the
// Quick Settings tile show "connected" by: it must never be true because a
// country is known or the proxy is merely on.
func TestTunnelConfirmed(t *testing.T) {
	const (
		at = 30 * time.Second
	)

	tests := []struct {
		name string
		// edit changes the connected view; nil leaves it connected.
		edit func(*StatusView)
		want bool
	}{
		{name: "a passing test on a running proxy", want: true},
		{
			name: "no test yet",
			edit: func(v *StatusView) { v.LastTest = nil },
		},
		{
			name: "the test failed",
			edit: func(v *StatusView) { v.LastTest.OK = false },
		},
		{
			name: "the test predates the proxy",
			edit: func(v *StatusView) { v.Proxy.StartedAt = v.LastTest.At.Add(at) },
		},
		{
			name: "the test predates a network change",
			edit: func(v *StatusView) { v.NetworkChangedAt = v.LastTest.At.Add(at) },
		},
		{
			name: "the test predates a network change a moment ago",
			edit: func(v *StatusView) { v.NetworkChangedAt = v.LastTest.At.Add(time.Millisecond) },
		},
		{
			name: "a connection to Mozilla failed after the test",
			edit: func(v *StatusView) {
				v.Proxy.WakeError = "timeout"
				v.Proxy.WakeFailedAt = v.LastTest.At.Add(at)
			},
		},
		{
			name: "the exit country is known but the proxy is off",
			edit: func(v *StatusView) { v.Proxy = nil },
		},
		{
			name: "a connect is being tried",
			edit: func(v *StatusView) { v.ConnectPending = true },
		},
		{
			name: "the phone has no network",
			edit: func(v *StatusView) { v.NoNetwork = true },
		},
		{
			name: "the proxy is still starting",
			edit: func(v *StatusView) { v.State.Phase = PhaseStarting },
		},
		{
			name: "WARP is searched for",
			edit: func(v *StatusView) { v.Warp.Starting = true },
		},
		{
			name: "the WARP tunnel is lost",
			edit: func(v *StatusView) {
				v.Warp.Active = true
				v.Warp.Ready = false
			},
		},
		{
			name: "the WARP tunnel works",
			edit: func(v *StatusView) {
				v.Warp.Active = true
				v.Warp.Ready = true
			},
			want: true,
		},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			view := connectedView()
			if tt.edit != nil {
				tt.edit(&view)
			}
			if got := tunnelConfirmed(view); got != tt.want {
				t.Fatalf("tunnelConfirmed() = %v, want %v (view %+v)", got, tt.want, view)
			}
		})
	}
}
