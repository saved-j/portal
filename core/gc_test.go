package core

import (
	"runtime"
	"runtime/debug"
	"testing"
)

func TestTheCollectorRunsOnlyAgainstTheMemoryLimit(t *testing.T) {
	tuneGC()
	if previous := debug.SetGCPercent(100); previous != -1 {
		t.Errorf("GOGC = %d, want off", previous)
	}
	t.Cleanup(tuneGC)
	if limit := debug.SetMemoryLimit(-1); limit != gcMemoryLimit() {
		t.Errorf("memory limit = %d, want %d", limit, gcMemoryLimit())
	}
	if gcMemoryLimit() < 64<<20 {
		t.Errorf("limit %d leaves the core no room for geodata", gcMemoryLimit())
	}
}

func TestDesktopHeapBudget(t *testing.T) {
	if runtime.GOOS == "android" || runtime.GOOS == "ios" {
		t.Skip("desktop only")
	}
	for value, want := range map[string]int64{"": 512, "bad": 512, "256": 256, "1024": 1024} {
		t.Setenv("PORTAL_DESKTOP_HEAP_MIB", value)
		if got := gcMemoryLimit(); got != want<<20 {
			t.Fatalf("%s: %d", value, got)
		}
	}
}
