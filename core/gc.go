package core

import (
	"os"
	"runtime"
	"runtime/debug"
)

const (
	gcMemoryLimitMobile  = 128 << 20
	gcMemoryLimitDesktop = 256 << 20
)

// Collecting only near the limit spares a phone the collector's usual minute-by-minute runs.
func tuneGC() {
	debug.SetGCPercent(-1)
	debug.SetMemoryLimit(gcMemoryLimit())
}

func gcMemoryLimit() int64 {
	if runtime.GOOS == "android" || runtime.GOOS == "ios" {
		return gcMemoryLimitMobile
	}
	// Keep a reversible escape hatch for large geodata installations.
	if os.Getenv("PORTAL_DESKTOP_HEAP_MIB") == "512" {
		return 512 << 20
	}
	return gcMemoryLimitDesktop
}

func init() {
	tuneGC()
}
