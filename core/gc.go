package core

import (
	"os"
	"runtime"
	"runtime/debug"
	"strconv"
)

const (
	gcMemoryLimitMobile  = 256 << 20
	gcMemoryLimitDesktop = 512 << 20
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
	// Keep a reversible escape hatch: an explicit MiB value wins (1..16384).
	if raw := os.Getenv("PORTAL_DESKTOP_HEAP_MIB"); raw != "" {
		if mib, err := strconv.ParseInt(raw, 10, 64); err == nil &&
			mib >= 1 && mib <= 16384 {
			return mib << 20
		}
	}
	return gcMemoryLimitDesktop
}

func init() {
	tuneGC()
}
