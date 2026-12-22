//go:build android

package core

import "testing"

func TestAnInactiveHostGetsNoConnectionStreamAndNoDelayWatch(t *testing.T) {
	t.Cleanup(func() {
		handleSetHostActive(true)
		stopDelayWatch()
		currentRequestTraffic.clear()
	})

	currentRequestTraffic.clear()
	handleSetHostActive(false)
	if hostWantsEvents() {
		t.Fatal("an inactive host still wants events")
	}
	onTrackerFound(newPipeTracker(t))
	currentRequestTraffic.mu.Lock()
	watched := len(currentRequestTraffic.requests)
	currentRequestTraffic.mu.Unlock()
	if watched != 0 {
		t.Fatalf("%d requests watched for an inactive host, want none", watched)
	}
	startDelayWatch()
	delayWatcher.mu.Lock()
	running := delayWatcher.cancel != nil
	delayWatcher.mu.Unlock()
	if running {
		t.Fatal("the delay watch runs for an inactive host")
	}

	handleSetHostActive(true)
	if !hostWantsEvents() && hasEventListener() {
		t.Fatal("an active host wants events again")
	}
}

func TestAHeadlessHostGetsNoDelayWatch(t *testing.T) {
	// A tile-only process has no Flutter listener: every Delay message would be
	// dropped after the scan was paid for, so the watcher must not start at all.
	oldListener := listening.Load()
	listening.Store(false)
	t.Cleanup(func() {
		listening.Store(oldListener)
		stopDelayWatch()
	})
	stopDelayWatch()
	waitForDelayWatches(t, 0, "before the headless start")
	startDelayWatch()
	if runningDelayWatches() != 0 {
		t.Fatal("the delay watch runs for a headless host")
	}
	delayWatcher.mu.Lock()
	running := delayWatcher.cancel != nil
	delayWatcher.mu.Unlock()
	if running {
		t.Fatal("the delay watch was cancelled only after starting")
	}
}
