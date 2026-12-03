package mobile

import "testing"

// No core, no beat: the app's watchdog must not take a beat left by a core
// that stopped for a hung one and restart it.
func TestLastBeatIsZeroWithoutACore(t *testing.T) {
	Stop()
	lastBeat.Store(12345)
	t.Cleanup(func() { lastBeat.Store(0) })
	if got := LastBeat(); got != 0 {
		t.Fatalf("LastBeat without a core = %d, want 0", got)
	}
}
