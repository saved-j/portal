package provider

import (
	"context"
	"strings"
	"sync"
	"time"

	"github.com/metacubex/mihomo/common/atomic"
	"github.com/metacubex/mihomo/common/singledo"
	"github.com/metacubex/mihomo/common/utils"
	C "github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/log"

	"github.com/dlclark/regexp2"
	"golang.org/x/sync/errgroup"
)

type HealthCheckOption struct {
	URL      string
	Interval uint
}

type extraOption struct {
	expectedStatus utils.IntRanges[uint16]
	filters        map[string]struct{}
}

type HealthCheck struct {
	ctx            context.Context
	ctxCancel      context.CancelFunc
	url            string
	extra          map[string]*extraOption
	mu             sync.Mutex
	proxies        []C.Proxy
	interval       time.Duration
	lazy           bool
	expectedStatus utils.IntRanges[uint16]
	lastTouch      atomic.TypedValue[time.Time]
	// Manual/on-demand checks complete on the manual single-flight, then restart
	// the automatic countdown from their completion: one authoritative deadline
	// per scheduler, never a second timer or a second probe. scheduledDo is the
	// automatic cycle's own single-flight, so a manual check never coalesces with
	// or resets an automatic one.
	singleDo    *singledo.Single[struct{}]
	scheduledDo *singledo.Single[struct{}]
	timeout     time.Duration
	// paused is set while the portal is stopped: the automatic cycle keeps
	// its goroutine but skips ticks, so a Stop does not leave every node
	// being probed on its interval with the tunnel down.
	pausedFlag atomic.Bool
	// resetCh restarts the one automatic timer from a completed manual check.
	// Buffered by one: a newer completion while the process is busy still
	// leaves one pending reset, which resets to the full interval from when
	// the process handles it.
	resetCh chan struct{}
}

// healthCheckRegistry holds every live provider scheduler so a completed
// manual measurement of one group or leaf restarts the core's automatic
// countdowns too, not only the provider-wide check.
var healthCheckRegistry sync.Map

// ResetAllSchedules restarts every live provider scheduler's countdown from
// now (the completion of a manual ping). No new timer, goroutine or probe is
// created; each provider's process loop resets its existing timer.
func ResetAllSchedules() {
	healthCheckRegistry.Range(func(key, _ any) bool {
		if hc, ok := key.(*HealthCheck); ok {
			hc.ResetSchedule()
		}
		return true
	})
}

// ResetSchedule asks the automatic cycle to restart its countdown from now.
func (hc *HealthCheck) ResetSchedule() {
	select {
	case hc.resetCh <- struct{}{}:
	default:
	}
}

// process runs the automatic schedule at the configured interval, with the
// first check immediately. The interval is honored regardless of the device
// power state: Portal explicitly overrides the upstream background throttle
// and idle skips, so a configured 30-second interval keeps measuring with the
// screen off. One timer owns the deadline; a completed manual check resets it.
func (hc *HealthCheck) process() {
	interval := hc.interval
	timer := time.NewTimer(interval)
	defer timer.Stop()
	go hc.check()
	for {
		select {
		case <-timer.C:
			timer.Reset(interval)
			go hc.scheduledCheck()
		case <-hc.resetCh:
			stopAndDrainTimer(timer)
			timer.Reset(interval)
		case <-hc.ctx.Done():
			return
		}
	}
}

func stopAndDrainTimer(timer *time.Timer) {
	if !timer.Stop() {
		select {
		case <-timer.C:
		default:
		}
	}
}

func (hc *HealthCheck) setProxies(proxies []C.Proxy) {
	hc.proxies = proxies
}

func (hc *HealthCheck) registerHealthCheckTask(url string, expectedStatus utils.IntRanges[uint16], filter string, interval uint) {
	url = strings.TrimSpace(url)
	if len(url) == 0 || url == hc.url {
		log.Debugln("ignore invalid health check url: %s", url)
		return
	}

	hc.mu.Lock()
	defer hc.mu.Unlock()

	// if the provider has not set up health checks, then modify it to be the same as the group's interval
	if hc.interval == 0 {
		hc.interval = time.Duration(interval) * time.Second
	}

	if hc.extra == nil {
		hc.extra = make(map[string]*extraOption)
	}

	// prioritize the use of previously registered configurations, especially those from provider
	if _, ok := hc.extra[url]; ok {
		// provider default health check does not set filter
		if url != hc.url && len(filter) != 0 {
			splitAndAddFiltersToExtra(filter, hc.extra[url])
		}

		log.Debugln("health check url: %s exists", url)
		return
	}

	option := &extraOption{filters: map[string]struct{}{}, expectedStatus: expectedStatus}
	splitAndAddFiltersToExtra(filter, option)
	hc.extra[url] = option
}

func splitAndAddFiltersToExtra(filter string, option *extraOption) {
	filter = strings.TrimSpace(filter)
	if len(filter) != 0 {
		for _, regex := range strings.Split(filter, "`") {
			regex = strings.TrimSpace(regex)
			if len(regex) != 0 {
				option.filters[regex] = struct{}{}
			}
		}
	}
}

func (hc *HealthCheck) auto() bool {
	return hc.interval != 0
}

func (hc *HealthCheck) touch() {
	hc.lastTouch.Store(time.Now())
}

// check checks every url now: at start, after a provider update, on demand.
// It runs on the manual single-flight independent of the automatic cycle and,
// once it completes, restarts the one automatic countdown from completion.
func (hc *HealthCheck) check() {
	hc.run(hc.singleDo)
	hc.ResetSchedule()
}

// scheduledCheck is the automatic cycle's check; it runs on the scheduled
// single-flight so a manual check never coalesces with or resets it. A lazy
// provider that has not been touched within the interval skips its tick, as
// in the stock scheduler.
func (hc *HealthCheck) scheduledCheck() {
	if hc.paused() {
		log.Debugln("Skip health check while the portal is stopped")
		return
	}
	lastTouch := hc.lastTouch.Load()
	since := time.Since(lastTouch)
	if !hc.lazy || since < hc.interval {
		hc.run(hc.scheduledDo)
	} else {
		log.Debugln("Skip once health check because we are lazy")
	}
}

// run checks every url on the given single-flight: at most one check runs at a
// time, and a duplicate request while one is in flight (or within its
// one-second result window) is rejected — joined to the in-flight result —
// never queued. Every completed check is a fresh physical history record per
// node, including timeouts.
func (hc *HealthCheck) run(single *singledo.Single[struct{}]) {
	if len(hc.proxies) == 0 {
		return
	}

	_, _, _ = single.Do(func() (struct{}, error) {
		id := utils.NewUUIDV4().String()
		log.Debugln("Start New Health Checking {%s}", id)
		b := new(errgroup.Group)
		b.SetLimit(10)

		// execute default health check
		option := &extraOption{filters: nil, expectedStatus: hc.expectedStatus}
		hc.execute(b, hc.url, id, option)

		// execute extra health check
		if len(hc.extra) != 0 {
			for url, option := range hc.extra {
				hc.execute(b, url, id, option)
			}
		}
		_ = b.Wait()
		log.Debugln("Finish A Health Checking {%s}", id)
		return struct{}{}, nil
	})
}

func (hc *HealthCheck) execute(b *errgroup.Group, url, uid string, option *extraOption) {
	url = strings.TrimSpace(url)
	if len(url) == 0 {
		log.Debugln("Health Check has been skipped due to testUrl is empty, {%s}", uid)
		return
	}

	var filterReg *regexp2.Regexp
	var expectedStatus utils.IntRanges[uint16]
	if option != nil {
		expectedStatus = option.expectedStatus
		if len(option.filters) != 0 {
			filters := make([]string, 0, len(option.filters))
			for filter := range option.filters {
				filters = append(filters, filter)
			}

			filterReg = regexp2.MustCompile(strings.Join(filters, "|"), regexp2.None)
		}
	}

	for _, proxy := range hc.proxies {
		// skip proxies that do not require health check
		if filterReg != nil {
			if match, _ := filterReg.MatchString(proxy.Name()); !match {
				continue
			}
		}

		p := proxy
		b.Go(func() error {
			ctx, cancel := context.WithTimeout(hc.ctx, hc.timeout)
			defer cancel()
			log.Debugln("Health Checking, proxy: %s, url: %s, id: {%s}", p.Name(), url, uid)
			_, _ = p.URLTest(ctx, url, expectedStatus)
			log.Debugln("Health Checked, proxy: %s, url: %s, alive: %t, delay: %d ms uid: {%s}", p.Name(), url, p.AliveForTestUrl(url), p.LastDelayForTestUrl(url), uid)
			return nil
		})
	}
}

func (hc *HealthCheck) close() {
	healthCheckRegistry.Delete(hc)
	hc.ctxCancel()
}

// paused makes the automatic scheduler skip its ticks without ending the
// provider: a stopped portal keeps its providers and their histories, and the
// next Start resumes the same process() goroutine instead of building a new
// provider. Manual HealthCheck() calls are unaffected.
func (hc *HealthCheck) paused() bool {
	return hc.pausedFlag.Load()
}

func (hc *HealthCheck) setPaused(value bool) {
	hc.pausedFlag.Store(value)
}

func NewHealthCheck(proxies []C.Proxy, url string, timeout uint, interval uint, lazy bool, expectedStatus utils.IntRanges[uint16]) *HealthCheck {
	if url == "" {
		expectedStatus = nil
		interval = 0
	}
	if timeout == 0 {
		timeout = 5000
	}
	ctx, cancel := context.WithCancel(context.Background())

	hc := &HealthCheck{
		ctx:            ctx,
		ctxCancel:      cancel,
		proxies:        proxies,
		url:            url,
		timeout:        time.Duration(timeout) * time.Millisecond,
		extra:          map[string]*extraOption{},
		interval:       time.Duration(interval) * time.Second,
		lazy:           lazy,
		expectedStatus: expectedStatus,
		singleDo:       singledo.NewSingle[struct{}](time.Second),
		scheduledDo:    singledo.NewSingle[struct{}](time.Second),
		resetCh:        make(chan struct{}, 1),
	}
	healthCheckRegistry.Store(hc, struct{}{})
	return hc
}
