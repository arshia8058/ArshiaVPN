package mobile

import "testing"

func TestTrafficText(t *testing.T) {
	if got := trafficText(1024, 20, 3, 4); got != "1024,20,3,4" {
		t.Fatalf("trafficText = %q", got)
	}
}

func TestTrafficWithoutCore(t *testing.T) {
	if got := Traffic(); got != "0,0,0,0" {
		t.Fatalf("Traffic without a core = %q", got)
	}
}
