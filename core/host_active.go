package core

import (
	"sync/atomic"

	"github.com/metacubex/mihomo/component/powersave"
	"github.com/metacubex/mihomo/tunnel/statistic"
)

// Out of the host's sight the connection, DNS and delay streams stop; the tunnel runs on.
var hostActive atomic.Bool

func init() {
	hostActive.Store(true)
}

func hostWantsEvents() bool {
	return hasEventListener() && hostActive.Load()
}

func handleSetHostActive(active bool) bool {
	if hostActive.Swap(active) == active {
		return true
	}
	// The core's own powersave decides what the periodic work may do while the device is
	// in use: with the host out of sight the statistic ticker sleeps once traffic is zero
	// and idle sessions are closed; back in sight everything runs as configured. Built
	// with with_powersave (build_config.yaml), Set is a no-op without the tag.
	if active {
		powersave.Set(powersave.Active)
	} else {
		powersave.Set(powersave.Background)
	}
	if !active {
		stopDelayWatch()
		return true
	}
	if isRunning.Load() && hasEventListener() {
		startDelayWatch()
	}
	statistic.DefaultManager.Range(func(tracker statistic.Tracker) bool {
		watchRequestTraffic(tracker)
		return true
	})
	return true
}
