package core

import (
	"context"
	"sync"
	"sync/atomic"
	"time"

	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/tunnel"
)

// mihomo keeps the result of every check it runs in the proxy's history and
// tells nobody; a patched mihomo used to call a hook. The release's histories
// are read instead, often while records arrive and seldom once they stop.
const (
	delayWatchFastInterval = time.Second
	// The slow tick is a fallback for measurements nobody pushed as events;
	// at 5 s it kept the core waking for a headless tile process as well.
	delayWatchSlowInterval = 15 * time.Second
	delayWatchQuietAfter   = 10 * time.Second
)

type delayRecordKey struct {
	name, url string
}

type delayWatch struct {
	mu           sync.Mutex
	seen         map[delayRecordKey]time.Time
	lastChange   time.Time
	cancel       context.CancelFunc
	generation   uint64
	profileID    *int64
	historyScope string
}

var delayWatcher delayWatch
var delayGeneration atomic.Uint64
var delayProfileID atomic.Pointer[int64]
var delayHistoryScope atomic.Pointer[string]

// Applies and host reactivation start it concurrently; one lock over the
// replacement keeps a second start from orphaning the first one's watcher.
func startDelayWatch() {
	delayWatcher.mu.Lock()
	defer delayWatcher.mu.Unlock()
	delayWatcher.stopLocked()
	delayWatcher.generation = delayGeneration.Add(1)
	notifyNativeScopeChanged()
	// Headless tile process: no Flutter listener means every Delay message is
	// dropped after the whole scan was already paid for. Only a host that can
	// receive them, and is visible, gets the watcher.
	if !hostWantsEvents() {
		return
	}
	ctx, cancel := context.WithCancel(context.Background())
	delayWatcher.lastChange = time.Now()
	profile := delayProfileID.Load()
	scope := ""
	if current := delayHistoryScope.Load(); current != nil {
		scope = *current
	}
	sameProfile := (profile == nil && delayWatcher.profileID == nil) ||
		(profile != nil && delayWatcher.profileID != nil && *profile == *delayWatcher.profileID)
	// Host visibility can restart the watcher without changing the applied
	// profile. Keep its cursor so old readings do not fill three fresh slots.
	// A new apply has a new scope and must read its first native results.
	if scope == "" || scope != delayWatcher.historyScope || !sameProfile {
		delayWatcher.seen = nil
	}
	delayWatcher.profileID = profile
	delayWatcher.historyScope = scope
	delayWatcher.cancel = cancel
	go delayWatcher.run(ctx, delayWatcher.generation)
}

func (w *delayWatch) reset(now time.Time) {
	w.mu.Lock()
	defer w.mu.Unlock()
	w.lastChange = now
}

func (w *delayWatch) interval(now time.Time) time.Duration {
	w.mu.Lock()
	defer w.mu.Unlock()
	if now.Sub(w.lastChange) < delayWatchQuietAfter {
		return delayWatchFastInterval
	}
	return delayWatchSlowInterval
}

func stopDelayWatch() {
	delayWatcher.mu.Lock()
	defer delayWatcher.mu.Unlock()
	delayWatcher.stopLocked()
}

func (w *delayWatch) stopLocked() {
	if w.cancel != nil {
		w.cancel()
		w.cancel = nil
	}
}

// A lazy check skips its tick on an idle tunnel; a touch lets the first run.
func touchProviders() {
	for _, provider := range tunnel.Providers() {
		provider.Touch()
	}
}

func (w *delayWatch) run(ctx context.Context, generation uint64) {
	timer := time.NewTimer(w.interval(time.Now()))
	defer timer.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-timer.C:
			for _, delay := range w.collectAtGeneration(allProxies(), generation) {
				sendMessage(DelayMessage, delay)
			}
			timer.Reset(w.interval(time.Now()))
		}
	}
}

func (w *delayWatch) collect(proxies map[string]constant.Proxy) []*Delay {
	return w.collectAtGeneration(proxies, w.generation)
}

func (w *delayWatch) collectAtGeneration(proxies map[string]constant.Proxy, generation uint64) []*Delay {
	w.mu.Lock()
	defer w.mu.Unlock()
	if w.generation != generation {
		return nil
	}
	live := make(map[delayRecordKey]time.Time, len(w.seen))
	var delays []*Delay
	for name, proxy := range proxies {
		if isProxyGroupType(proxy.Type()) {
			continue
		}
		for url, state := range proxy.ExtraDelayHistories() {
			if len(state.History) == 0 {
				continue
			}
			last := state.History[len(state.History)-1]
			key := delayRecordKey{name: name, url: url}
			live[key] = last.Time
			previous := w.seen[key]
			for _, reading := range state.History {
				if !reading.Time.After(previous) {
					continue
				}
				delays = append(delays, &Delay{Url: url, Name: name, Value: delayValue(reading.Delay, true), RecordID: delayRecordID(url, reading.Time), ProfileID: w.profileID, Generation: w.generation, HistoryScope: w.historyScope})
			}
		}
	}
	w.seen = live
	// A URLTest group displays the selected leaf's measurement, but owns its
	// own three-slot trail. Re-key only genuinely new leaf records; copying the
	// current value at every watch tick would invent measurements.
	leafReadings := delays
	for name, proxy := range proxies {
		if proxy.Type() != constant.URLTest {
			continue
		}
		group, testURL, _, ok := autoGroupOf(proxy)
		if !ok {
			continue
		}
		selected := group.Now()
		for _, reading := range leafReadings {
			if reading.Name != selected || reading.Url != testURL {
				continue
			}
			groupReading := *reading
			groupReading.Name = name
			groupReading.RecordID = name + "|" + reading.RecordID
			delays = append(delays, &groupReading)
		}
	}
	if len(delays) > 0 {
		w.lastChange = time.Now()
	}
	return delays
}
