package core

import (
	"context"
	"net/http"
	"net/http/httptest"
	"runtime"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/metacubex/mihomo/constant"
	cp "github.com/metacubex/mihomo/constant/provider"
	"github.com/metacubex/mihomo/tunnel"
)

func urlTest(t *testing.T, proxy constant.Proxy, url string) {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), defaultDelayTestTimeout)
	defer cancel()
	_, _ = proxy.URLTest(ctx, url, anyDelayTestStatus)
}

// mihomo measures whole milliseconds and reads a zero as a failed check, so
// the server must take at least one.
func noContentAfterAMillisecond(w http.ResponseWriter, _ *http.Request) {
	time.Sleep(2 * time.Millisecond)
	w.WriteHeader(http.StatusNoContent)
}

func TestDelayWatchReportsEachHistoryRecordOnce(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	proxy := namedProxy("node")
	proxies := map[string]constant.Proxy{"node": proxy}
	watch := &delayWatch{}

	if got := watch.collect(proxies); len(got) != 0 {
		t.Fatalf("collect before any test = %+v, want nothing", got)
	}
	urlTest(t, proxy, server.URL)
	got := watch.collect(proxies)
	if len(got) != 1 || got[0].Name != "node" || got[0].Url != server.URL || got[0].Value <= 0 {
		t.Fatalf("collect after a test = %d results, first %+v, want one positive delay for node", len(got), got)
	}
	if got := watch.collect(proxies); len(got) != 0 {
		t.Fatalf("collect without a new test = %+v, want nothing", got)
	}
	urlTest(t, proxy, server.URL)
	if got := watch.collect(proxies); len(got) != 1 {
		t.Fatalf("collect after a second test = %+v, want one delay", got)
	}
}

func TestDelayWatchReportsAllMeasurementsBetweenTicks(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	proxy := namedProxy("node")
	proxies := map[string]constant.Proxy{"node": proxy}
	watch := &delayWatch{}

	urlTest(t, proxy, server.URL)
	urlTest(t, proxy, server.URL)
	got := watch.collect(proxies)
	if len(got) != 2 || got[0].RecordID == got[1].RecordID {
		t.Fatalf("two completed measurements must produce two distinct events: %+v", got)
	}
	if again := watch.collect(proxies); len(again) != 0 {
		t.Fatalf("already reported measurements were repeated: %+v", again)
	}
}

func TestDelayWatchRetainsNativeResultBeforeSingleServerTest(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	proxy := namedProxy("node")
	proxies := map[string]constant.Proxy{"node": proxy}
	tunnel.UpdateProxies(proxies, map[string]cp.ProxyProvider{})
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	watch := &delayWatch{}

	urlTest(t, proxy, server.URL)
	baseline := watch.collect(proxies)
	if len(baseline) != 1 {
		t.Fatalf("expected the first native measurement, got %+v", baseline)
	}
	urlTest(t, proxy, server.URL)
	manual := handleTestDelay(&TestDelayParams{
		ProxyName: "node", TestUrl: server.URL, Timeout: 5000,
	})
	if manual == nil || manual.RecordID == "" {
		t.Fatalf("single-server test has no record identity: %+v", manual)
	}
	got := watch.collect(proxies)
	if len(got) != 2 || got[0].RecordID == baseline[0].RecordID ||
		got[0].RecordID == manual.RecordID || got[1].RecordID != manual.RecordID {
		t.Fatalf("native measurement and manual echo must both arrive in order: %+v (manual=%+v)", got, manual)
	}
	urlTest(t, proxy, server.URL)
	if next := watch.collect(proxies); len(next) != 1 || next[0].RecordID == manual.RecordID {
		t.Fatalf("native measurements must continue after a single-server test: %+v", next)
	}
}

func TestDelayWatchStampsDistinctRecordsAndScope(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	proxy := namedProxy("node")
	profile := int64(17)
	watch := &delayWatch{profileID: &profile, historyScope: "apply-17", generation: 4}
	urlTest(t, proxy, server.URL)
	first := watch.collect(map[string]constant.Proxy{"node": proxy})
	urlTest(t, proxy, server.URL)
	second := watch.collect(map[string]constant.Proxy{"node": proxy})
	if len(first) != 1 || len(second) != 1 || first[0].RecordID == "" ||
		second[0].RecordID == first[0].RecordID || second[0].HistoryScope != "apply-17" ||
		second[0].ProfileID == nil || *second[0].ProfileID != profile || second[0].Generation != 4 {
		t.Fatalf("record identity/scope: first=%+v second=%+v", first, second)
	}
}

func TestDelayWatchIgnoresPreviousGeneration(t *testing.T) {
	watch := &delayWatch{generation: 2}
	if got := watch.collectAtGeneration(nil, 1); len(got) != 0 || watch.seen != nil {
		t.Fatalf("previous watcher changed current generation: %+v", got)
	}
}

func TestDelayRecordIDIncludesURLAndTime(t *testing.T) {
	instant := time.Unix(0, 42)
	if delayRecordID("https://a", instant) == delayRecordID("https://b", instant) ||
		delayRecordID("https://a", instant) == delayRecordID("https://a", instant.Add(time.Nanosecond)) {
		t.Fatal("distinct history records share an identity")
	}
}

func TestDelayWatchReportsAFailedCheckAsTimeout(t *testing.T) {
	server := httptest.NewServer(http.NotFoundHandler())
	url := server.URL
	server.Close()
	proxy := namedProxy("node")
	proxies := map[string]constant.Proxy{"node": proxy}
	watch := &delayWatch{}

	urlTest(t, proxy, url)
	got := watch.collect(proxies)
	if len(got) != 1 || got[0].Value != delayTimedOut {
		t.Fatalf("collect after a failed test = %+v, want value %d", got, delayTimedOut)
	}
}

func TestDelayWatchSkipsGroups(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	group := selectorGroup(t, "GROUP", "node")
	proxies := map[string]constant.Proxy{"GROUP": group}
	watch := &delayWatch{}

	urlTest(t, group, server.URL)
	if got := watch.collect(proxies); len(got) != 0 {
		t.Fatalf("collect for a group = %+v, want nothing", got)
	}
}

func TestDelayWatchSlowsDownWhileNothingArrives(t *testing.T) {
	start := time.Now()
	watch := &delayWatch{}
	watch.reset(start)
	if got := watch.interval(start); got != delayWatchFastInterval {
		t.Fatalf("interval right after start = %v, want %v", got, delayWatchFastInterval)
	}
	if got := watch.interval(start.Add(delayWatchQuietAfter)); got != delayWatchSlowInterval {
		t.Fatalf("interval after a quiet spell = %v, want %v", got, delayWatchSlowInterval)
	}
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	proxy := namedProxy("node")
	urlTest(t, proxy, server.URL)
	watch.collect(map[string]constant.Proxy{"node": proxy})
	if got := watch.interval(time.Now()); got != delayWatchFastInterval {
		t.Fatalf("interval after a new record = %v, want %v", got, delayWatchFastInterval)
	}
}

func runningDelayWatches() int {
	buf := make([]byte, 1<<16)
	for {
		n := runtime.Stack(buf, true)
		if n < len(buf) {
			return strings.Count(string(buf[:n]), ".(*delayWatch).run(")
		}
		buf = make([]byte, 2*len(buf))
	}
}

func waitForDelayWatches(t *testing.T, want int, after string) {
	t.Helper()
	deadline := time.Now().Add(2 * time.Second)
	for runningDelayWatches() != want {
		if time.Now().After(deadline) {
			t.Fatalf("%d delay watches run %s, want %d", runningDelayWatches(), after, want)
		}
		time.Sleep(5 * time.Millisecond)
	}
}

func TestHostReactivationDoesNotReplayPreviouslyReportedHistory(t *testing.T) {
	oldActive := hostActive.Swap(true)
	t.Cleanup(func() { hostActive.Store(oldActive) })
	oldProfile := delayProfileID.Load()
	oldScope := delayHistoryScope.Load()
	t.Cleanup(func() {
		delayProfileID.Store(oldProfile)
		delayHistoryScope.Store(oldScope)
		stopDelayWatch()
	})
	profile := int64(817)
	scope := "same-applied-config"
	delayProfileID.Store(&profile)
	delayHistoryScope.Store(&scope)
	stopDelayWatch()
	delayWatcher.mu.Lock()
	delayWatcher.profileID = &profile
	delayWatcher.historyScope = scope
	delayWatcher.seen = nil
	delayWatcher.mu.Unlock()

	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	proxy := namedProxy("node")
	proxies := map[string]constant.Proxy{"node": proxy}
	urlTest(t, proxy, server.URL)
	if first := delayWatcher.collect(proxies); len(first) != 1 {
		t.Fatalf("initial reading = %+v", first)
	}
	startDelayWatch()
	if replay := delayWatcher.collect(proxies); len(replay) != 0 {
		t.Fatalf("unchanged Mihomo history replayed after host reactivation: %+v", replay)
	}
}

func TestConcurrentStartsLeaveOneDelayWatchForTheStop(t *testing.T) {
	t.Cleanup(stopDelayWatch)
	stopDelayWatch()
	waitForDelayWatches(t, 0, "before the starts")
	var starts sync.WaitGroup
	for range 64 {
		starts.Add(1)
		go func() {
			defer starts.Done()
			startDelayWatch()
		}()
	}
	starts.Wait()
	waitForDelayWatches(t, 1, "after concurrent starts")

	stopDelayWatch()
	waitForDelayWatches(t, 0, "after the stop")
}
