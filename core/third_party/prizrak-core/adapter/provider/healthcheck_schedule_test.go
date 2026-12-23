package provider

import (
	"context"
	"sync"
	"testing"
	"time"

	"github.com/metacubex/mihomo/common/singledo"
	"github.com/metacubex/mihomo/common/utils"
	"github.com/metacubex/mihomo/component/powersave"
	C "github.com/metacubex/mihomo/constant"
)

const scheduleTestURL = "http://schedule.test/generate_204"

// scheduleProxy answers URLTest without blocking, recording one fresh call per
// invocation so the number of physical checks is observable. It models one
// runnable server.
type scheduleProxy struct {
	C.Proxy
	mu    sync.Mutex
	calls int
}

func (p *scheduleProxy) Name() string { return "schedule-node" }

func (p *scheduleProxy) URLTest(ctx context.Context, url string, expectedStatus utils.IntRanges[uint16]) (uint16, error) {
	p.mu.Lock()
	p.calls++
	p.mu.Unlock()
	return 10, nil
}

func (p *scheduleProxy) AliveForTestUrl(url string) bool { return true }

func (p *scheduleProxy) LastDelayForTestUrl(url string) uint16 { return 10 }

func (p *scheduleProxy) count() int {
	p.mu.Lock()
	defer p.mu.Unlock()
	return p.calls
}

// blockingProxy blocks inside URLTest until released, so a check can be held
// in flight while a duplicate request is issued.
type blockingProxy struct {
	scheduleProxy
	entered chan struct{}
	release chan struct{}
}

func (p *blockingProxy) URLTest(ctx context.Context, url string, expectedStatus utils.IntRanges[uint16]) (uint16, error) {
	p.mu.Lock()
	p.calls++
	p.mu.Unlock()
	p.entered <- struct{}{}
	select {
	case <-p.release:
		return 10, nil
	case <-ctx.Done():
		return 0, ctx.Err()
	}
}

// heldSecondProxy answers the initial automatic check at once, then holds the
// second (manual) call on entered/release. The later automatic tick also
// answers at once, so the test can tell whether an automatic probe ran.
type heldSecondProxy struct {
	scheduleProxy
	entered chan struct{}
	release chan struct{}
}

func (p *heldSecondProxy) URLTest(ctx context.Context, url string, expectedStatus utils.IntRanges[uint16]) (uint16, error) {
	p.mu.Lock()
	p.calls++
	call := p.calls
	p.mu.Unlock()
	if call == 2 {
		p.entered <- struct{}{}
		select {
		case <-p.release:
			return 10, nil
		case <-ctx.Done():
			return 0, ctx.Err()
		}
	}
	return 10, nil
}

func newSchedule(t *testing.T, proxy C.Proxy) *HealthCheck {
	t.Helper()
	hc := NewHealthCheck([]C.Proxy{proxy}, scheduleTestURL, 1000, 300, false, nil)
	// A tick a little past the one-second single-flight cooldown, so every
	// scheduled tick is a real fresh check, not a coalesced reuse.
	hc.interval = 1200 * time.Millisecond
	return hc
}

// TestScheduleTicksAreRealAfterManualAndOverlap drives the actual process()
// timer: the first check, then manual checks, then three more automatic ticks
// must each produce a fresh physical check. A manual request must neither stop
// nor reset the automatic cycle.
func TestScheduleTicksAreRealAfterManualAndOverlap(t *testing.T) {
	proxy := &scheduleProxy{}
	hc := newSchedule(t, proxy)
	defer hc.close()

	go hc.process()

	// Wait for the initial check and the first automatic tick.
	deadline := time.Now().Add(5 * time.Second)
	for proxy.count() < 2 {
		if time.Now().After(deadline) {
			t.Fatalf("automatic cycle produced only %d checks, want >= 2", proxy.count())
		}
		time.Sleep(20 * time.Millisecond)
	}

	// Two manual requests: the first is fresh, the second (a duplicate within
	// the one-second single-flight window) is rejected, never queued.
	hc.check()
	if got := proxy.count(); got < 3 {
		t.Fatalf("manual check did not run: %d checks", got)
	}
	manual := proxy.count()
	hc.check() // duplicate in flight/cooldown: rejected
	if got := proxy.count(); got != manual {
		t.Fatalf("duplicate manual check ran a fresh check: %d -> %d", manual, got)
	}

	// Three subsequent automatic ticks must still each be real.
	after := proxy.count()
	deadline = time.Now().Add(8 * time.Second)
	for proxy.count() < after+3 {
		if time.Now().After(deadline) {
			t.Fatalf("automatic cycle stalled after manual: %d checks, want >= %d", proxy.count(), after+3)
		}
		time.Sleep(20 * time.Millisecond)
	}
}

// TestScheduleHonorsIntervalWithScreenOff proves the configured interval is
// respected regardless of the device power state: the upstream 30-minute
// background throttle and the idle skip are overridden, so a 30-second (or
// here, a fast) interval keeps measuring with the screen off. Under the
// with_powersave build tag this exercises the real mode switch; without it
// powersave.Set is a no-op and the test still enforces the schedule.
func TestScheduleHonorsIntervalWithScreenOff(t *testing.T) {
	powersave.Set(powersave.Background)
	defer powersave.Set(powersave.Active)
	proxy := &scheduleProxy{}
	hc := newSchedule(t, proxy)
	hc.interval = 80 * time.Millisecond
	// Drop the single-flight result window so the fast ticks are not coalesced
	// by the one-second cooldown: this test measures cadence, not coalescing.
	hc.singleDo = singledo.NewSingle[struct{}](0)
	hc.scheduledDo = singledo.NewSingle[struct{}](0)
	defer hc.close()

	go hc.process()

	deadline := time.Now().Add(3 * time.Second)
	for proxy.count() < 3 {
		if time.Now().After(deadline) {
			t.Fatalf("schedule with screen off produced only %d checks, want >= 3", proxy.count())
		}
		time.Sleep(10 * time.Millisecond)
	}

	powersave.Set(powersave.Idle)
	time.Sleep(100 * time.Millisecond)
	after := proxy.count()
	deadline = time.Now().Add(3 * time.Second)
	for proxy.count() < after+2 {
		if time.Now().After(deadline) {
			t.Fatalf("idle mode stalled the schedule: %d checks, want >= %d", proxy.count(), after+2)
		}
		time.Sleep(10 * time.Millisecond)
	}
}

// TestManualCheckIsIndependentOfScheduledCheck proves the manual single-flight
// and the scheduled single-flight are separate: a manual check immediately
// after a scheduled one runs its own fresh check instead of reusing it.
func TestManualCheckIsIndependentOfScheduledCheck(t *testing.T) {
	proxy := &scheduleProxy{}
	hc := NewHealthCheck([]C.Proxy{proxy}, scheduleTestURL, 1000, 300, false, nil)
	defer hc.close()

	hc.scheduledCheck()
	if got := proxy.count(); got != 1 {
		t.Fatalf("scheduled check: %d checks, want 1", got)
	}
	hc.check() // manual, immediately after the scheduled one
	if got := proxy.count(); got != 2 {
		t.Fatalf("manual check was coalesced with the scheduled one: %d checks, want 2", got)
	}
}

// TestDuplicateManualCheckIsRejected proves a duplicate manual request while
// one is in flight is joined, not queued: at most one fresh check runs.
func TestDuplicateManualCheckIsRejected(t *testing.T) {
	proxy := &blockingProxy{entered: make(chan struct{}, 8), release: make(chan struct{})}
	hc := NewHealthCheck([]C.Proxy{proxy}, scheduleTestURL, 1000, 300, false, nil)
	defer hc.close()

	done := make(chan struct{})
	go func() { hc.check(); close(done) }()
	<-proxy.entered // the manual check is in flight

	hc.check() // duplicate while in flight: rejected, not queued

	close(proxy.release)
	<-done

	if got := proxy.count(); got != 1 {
		t.Fatalf("duplicate manual request was queued: %d checks, want 1", got)
	}
}

// TestManualCompletionResetsScheduledDeadline proves a completed manual check
// restarts the automatic countdown from its completion, not from the old
// deadline and not from the manual start: with the old ticker the due tick
// fires 200 ms after completion, and a start-based reset would fire 400 ms
// after completion; a completion-based reset waits the full interval.
func TestManualCompletionResetsScheduledDeadline(t *testing.T) {
	proxy := &heldSecondProxy{entered: make(chan struct{}, 8), release: make(chan struct{})}
	hc := newSchedule(t, proxy)
	hc.interval = 1200 * time.Millisecond
	// No manual cooldown: the initial check must not swallow the manual one.
	hc.singleDo = singledo.NewSingle[struct{}](0)
	defer hc.close()

	go hc.process()

	deadline := time.Now().Add(4 * time.Second)
	for proxy.count() < 1 {
		if time.Now().After(deadline) {
			t.Fatalf("initial check did not run: %d checks", proxy.count())
		}
		time.Sleep(10 * time.Millisecond)
	}
	start := time.Now()
	// The initial check completes immediately; wait until 800 ms into the
	// cycle, then run a manual check that completes at 1000 ms — 200 ms before
	// the original 1200 ms deadline.
	time.Sleep(time.Until(start.Add(800 * time.Millisecond)))
	done := make(chan struct{})
	go func() { hc.check(); close(done) }()
	<-proxy.entered
	time.Sleep(time.Until(start.Add(1000 * time.Millisecond)))
	close(proxy.release)
	<-done
	if got := proxy.count(); got != 2 {
		t.Fatalf("manual check count = %d, want 2", got)
	}

	// Past the old deadline (1200 ms), nothing automatic may have run.
	time.Sleep(time.Until(start.Add(1260 * time.Millisecond)))
	if got := proxy.count(); got != 2 {
		t.Fatalf("old deadline fired after manual completion: %d checks, want 2", got)
	}

	// Past a start-based reset (800 + 1200 = 2000 ms) but before
	// completion + 1200 ms (2200 ms), still nothing automatic.
	time.Sleep(time.Until(start.Add(2070 * time.Millisecond)))
	if got := proxy.count(); got != 2 {
		t.Fatalf("manual start was used as the new origin: %d checks, want 2", got)
	}

	// One full interval after completion (2200 ms) the automatic cycle resumes.
	deadline = time.Now().Add(2 * time.Second)
	for proxy.count() < 3 {
		if time.Now().After(deadline) {
			t.Fatalf("automatic cycle did not resume after completion: %d checks, want >= 3", proxy.count())
		}
		time.Sleep(10 * time.Millisecond)
	}
}

// TestResetAllSchedulesSignalsEveryLiveProvider proves a completed manual
// measurement of a group/leaf reaches every provider's one scheduler without
// creating another timer or probing anything itself.
func TestResetAllSchedulesSignalsEveryLiveProvider(t *testing.T) {
	first := NewHealthCheck([]C.Proxy{&scheduleProxy{}}, scheduleTestURL, 1000, 300, false, nil)
	second := NewHealthCheck([]C.Proxy{&scheduleProxy{}}, scheduleTestURL, 1000, 300, false, nil)
	defer first.close()
	defer second.close()

	ResetAllSchedules()

	for name, hc := range map[string]*HealthCheck{"first": first, "second": second} {
		select {
		case <-hc.resetCh:
		default:
			t.Fatalf("%s scheduler received no reset signal", name)
		}
	}
}

// TestDuplicateScheduledCheckIsRejected proves the scheduled single-flight
// likewise rejects a duplicate scheduled tick while one is in flight.
func TestDuplicateScheduledCheckIsRejected(t *testing.T) {
	proxy := &blockingProxy{entered: make(chan struct{}, 8), release: make(chan struct{})}
	hc := NewHealthCheck([]C.Proxy{proxy}, scheduleTestURL, 1000, 300, false, nil)
	defer hc.close()

	done := make(chan struct{})
	go func() { hc.scheduledCheck(); close(done) }()
	<-proxy.entered

	hc.scheduledCheck() // duplicate while in flight: rejected

	close(proxy.release)
	<-done

	if got := proxy.count(); got != 1 {
		t.Fatalf("duplicate scheduled check was queued: %d checks, want 1", got)
	}
}
