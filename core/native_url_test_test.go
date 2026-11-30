package core

import (
	"context"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync/atomic"
	"testing"
	"time"

	"github.com/metacubex/mihomo/adapter"
	"github.com/metacubex/mihomo/adapter/outboundgroup"
	"github.com/metacubex/mihomo/adapter/provider"
	"github.com/metacubex/mihomo/constant"
	cp "github.com/metacubex/mihomo/constant/provider"
	"github.com/metacubex/mihomo/tunnel"
)

// timedGate returns a DialContext gate whose lag is read live, so a test can
// flip which node measures faster without rebuilding the group.
func timedGate(lag *atomic.Int64) func(ctx context.Context) error {
	return func(ctx context.Context) error {
		select {
		case <-time.After(time.Duration(lag.Load())):
			return nil
		case <-ctx.Done():
			return ctx.Err()
		}
	}
}

// A dashboard press is a manual native check: the first is accepted, an
// immediate second press is a duplicate within the provider's one-second
// single-flight window and is rejected, never queued, so it does not invent a
// second reading.
func TestForceNativeUrlTestRejectsAnImmediateDuplicatePress(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	proxy := namedProxy("node")
	proxies := map[string]constant.Proxy{"node": proxy}
	pd, err := provider.NewCompatibleProvider(
		"timed", []constant.Proxy{proxy},
		provider.NewHealthCheck([]constant.Proxy{proxy}, server.URL, 5000, 60, false, nil),
	)
	if err != nil {
		t.Fatal(err)
	}
	tunnel.UpdateProxies(proxies, map[string]cp.ProxyProvider{"timed": pd})
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })

	if !handleForceNativeUrlTest() {
		t.Fatal("first dashboard press was not acknowledged")
	}
	if handleForceNativeUrlTest() {
		t.Fatal("an immediate duplicate press was accepted instead of rejected")
	}
}

// The dashboard bolt tests every configured runnable server, not just the
// providers a URLTest/Fallback/LoadBalance group happens to reference. A
// standalone provider with a health-check URL must still be measured.
func TestForceNativeUrlTestMeasuresEveryConfiguredProvider(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	node := namedProxy("standalone-node")
	pd, err := provider.NewCompatibleProvider("standalone-provider", []constant.Proxy{node},
		provider.NewHealthCheck([]constant.Proxy{node}, server.URL, 5000, 60, false, nil))
	if err != nil {
		t.Fatal(err)
	}
	tunnel.UpdateProxies(map[string]constant.Proxy{"standalone-node": node},
		map[string]cp.ProxyProvider{"standalone-provider": pd})
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	if !handleForceNativeUrlTest() {
		t.Fatal("dashboard bolt did not run a standalone provider")
	}
	if latestDelayRecordTime(node, server.URL).IsZero() {
		t.Fatal("standalone provider has no native reading")
	}
}

func TestForceNativeUrlTestRPCRepliesWhenNoNativeCheckIsConfigured(t *testing.T) {
	tunnel.UpdateProxies(nil, map[string]cp.ProxyProvider{})
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	raw := handleMethodCall(&MethodCall{ID: "native-check", Method: forceNativeUrlTestMethod})
	response := MethodResponse{}
	if err := json.Unmarshal(raw, &response); err != nil {
		t.Fatal(err)
	}
	if response.ID != "native-check" || response.Error != nil || response.Result != false {
		t.Fatalf("force RPC must explicitly reject an unavailable native check: %+v", response)
	}
}

func TestForceNativeUrlTestWithoutProvidersIsRejected(t *testing.T) {
	tunnel.UpdateProxies(nil, map[string]cp.ProxyProvider{})
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	if handleForceNativeUrlTest() {
		t.Fatal("force acknowledged even though no native provider is applied")
	}
}

// The scoped form shares the forceNativeUrlTest method name; a group argument
// routes it to the group handler, and a missing group is an explicit error,
// never a silent success.
func TestForceNativeUrlTestRPCWithGroupRejectsAnUnknownGroup(t *testing.T) {
	tunnel.UpdateProxies(nil, map[string]cp.ProxyProvider{})
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	raw := handleMethodCall(&MethodCall{
		ID: "scoped", Method: forceNativeUrlTestMethod,
		Arguments: json.RawMessage(`{"group-name":"Auto"}`),
	})
	response := MethodResponse{}
	if err := json.Unmarshal(raw, &response); err != nil {
		t.Fatal(err)
	}
	if response.ID != "scoped" || response.Error == nil ||
		response.Error.Code != "group_not_applied" || response.Result != nil {
		t.Fatalf("scoped RPC must reject an unknown group explicitly: %+v", response)
	}
}

// A press must not be acknowledged when the applied configuration changes
// while its native check is in flight: the answer is rejected, never a stale
// success.
func TestForceNativeUrlTestRejectsAfterConfigChangeMidMeasurement(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	entered := make(chan struct{}, 2)
	release := make(chan struct{})
	blocking := func(ctx context.Context) error {
		entered <- struct{}{}
		select {
		case <-release:
			return nil
		case <-ctx.Done():
			return ctx.Err()
		}
	}
	node := gatedProxy("node", blocking)
	pd, err := provider.NewCompatibleProvider("timed", []constant.Proxy{node},
		provider.NewHealthCheck([]constant.Proxy{node}, server.URL, 5000, 60, false, nil))
	if err != nil {
		t.Fatal(err)
	}
	tunnel.UpdateProxies(map[string]constant.Proxy{"node": node}, map[string]cp.ProxyProvider{"timed": pd})
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })

	answer := make(chan bool, 1)
	go func() { answer <- handleForceNativeUrlTest() }()
	<-entered // the native check is in flight
	delayGeneration.Add(1)
	close(release)
	select {
	case accepted := <-answer:
		if accepted {
			t.Fatal("a press was accepted after the configuration changed mid-measurement")
		}
	case <-time.After(3 * time.Second):
		t.Fatal("native URLTest did not answer")
	}
}

func TestNativeURLTestGroupKeepsHistoryAcrossSelection(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	a, b := namedProxy("node-a"), namedProxy("node-b")
	pd, err := provider.NewCompatibleProvider("timed", []constant.Proxy{a, b},
		provider.NewHealthCheck([]constant.Proxy{a, b}, server.URL, 5000, 60, false, nil))
	if err != nil {
		t.Fatal(err)
	}
	group, err := outboundgroup.NewURLTest(
		outboundgroup.GroupCommonOption{Name: "Auto", URL: server.URL},
		outboundgroup.URLTestOption{}, a, []cp.ProxyProvider{pd})
	if err != nil {
		t.Fatal(err)
	}
	proxies := map[string]constant.Proxy{"node-a": a, "node-b": b, "Auto": adapter.NewProxy(group)}
	watch := &delayWatch{}
	pd.HealthCheck()
	first := watch.collect(proxies)
	var firstID string
	for _, reading := range first {
		if reading.Name == "Auto" && reading.Value > 0 {
			firstID = reading.RecordID
		}
	}
	if firstID == "" {
		t.Fatalf("automatic result did not create the Auto group trail: %+v", first)
	}
	group.ForceSet("node-b")
	time.Sleep(1100 * time.Millisecond) // Mihomo's health-check cooldown is one second.
	pd.HealthCheck()
	second := watch.collect(proxies)
	for _, reading := range second {
		if reading.Name == "Auto" && reading.Value > 0 && reading.RecordID != firstID {
			return
		}
	}
	t.Fatalf("the selected member changed but no new Auto slot followed the first: %+v", second)
}

// A URLTest group caches its pick for ten seconds, so re-measuring its members
// alone leaves the old pick in place. The shade's Test must re-pick the fastest
// member, and it must do so for the selected group only.
func TestForceNativeUrlTestGroupRepicksTheNewFastestMember(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()

	var lagA, lagB atomic.Int64
	lagA.Store(int64(200 * time.Millisecond))
	lagB.Store(int64(time.Millisecond))
	a := gatedProxy("node-a", timedGate(&lagA))
	b := gatedProxy("node-b", timedGate(&lagB))
	pd, err := provider.NewCompatibleProvider("timed", []constant.Proxy{a, b},
		provider.NewHealthCheck([]constant.Proxy{a, b}, server.URL, 5000, 60, false, nil))
	if err != nil {
		t.Fatal(err)
	}
	group, err := outboundgroup.NewURLTest(
		outboundgroup.GroupCommonOption{Name: "Auto", URL: server.URL},
		outboundgroup.URLTestOption{}, a, []cp.ProxyProvider{pd})
	if err != nil {
		t.Fatal(err)
	}
	tunnel.UpdateProxies(map[string]constant.Proxy{"node-a": a, "node-b": b, "Auto": adapter.NewProxy(group)},
		map[string]cp.ProxyProvider{"timed": pd})
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })

	pd.HealthCheck()
	if got := group.Now(); got != "node-b" {
		t.Fatalf("initial pick = %q, want node-b (fastest)", got)
	}

	// The fastest changes: node-a speeds up, node-b slows down.
	lagA.Store(int64(time.Millisecond))
	lagB.Store(int64(200 * time.Millisecond))
	time.Sleep(1100 * time.Millisecond) // provider's one-second check cooldown

	result, err := handleForceNativeUrlTestGroup(&ForceNativeUrlTestParams{GroupName: "Auto"})
	if err != nil {
		t.Fatalf("scoped URLTest failed: %v", err)
	}
	if !result.Repicked {
		t.Fatalf("scoped URLTest did not re-pick: %+v", result)
	}
	if result.From != "node-b" || result.To != "node-a" {
		t.Fatalf("result = %+v, want from node-b to node-a", result)
	}
	if got := group.Now(); got != "node-a" {
		t.Fatalf("re-pick = %q, want node-a (new fastest)", got)
	}
}

// The scoped group result must carry the settled leaf's physical record — its
// numeric delay and record-id — so the shade reads the measured record
// directly instead of issuing a follow-up dial. The record-id is the same
// url@UnixNano the delay watcher reports.
func TestForceNativeUrlTestGroupReturnsTheSettledLeafRecord(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()

	var lagA, lagB atomic.Int64
	lagA.Store(int64(200 * time.Millisecond))
	lagB.Store(int64(time.Millisecond))
	a := gatedProxy("node-a", timedGate(&lagA))
	b := gatedProxy("node-b", timedGate(&lagB))
	pd, err := provider.NewCompatibleProvider("timed", []constant.Proxy{a, b},
		provider.NewHealthCheck([]constant.Proxy{a, b}, server.URL, 5000, 60, false, nil))
	if err != nil {
		t.Fatal(err)
	}
	group, err := outboundgroup.NewURLTest(
		outboundgroup.GroupCommonOption{Name: "Auto", URL: server.URL},
		outboundgroup.URLTestOption{}, a, []cp.ProxyProvider{pd})
	if err != nil {
		t.Fatal(err)
	}
	tunnel.UpdateProxies(map[string]constant.Proxy{"node-a": a, "node-b": b, "Auto": adapter.NewProxy(group)},
		map[string]cp.ProxyProvider{"timed": pd})
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })

	pd.HealthCheck()
	if got := group.Now(); got != "node-b" {
		t.Fatalf("initial pick = %q, want node-b (fastest)", got)
	}
	time.Sleep(1100 * time.Millisecond) // past the one-second single-flight cooldown

	result, err := handleForceNativeUrlTestGroup(&ForceNativeUrlTestParams{GroupName: "Auto"})
	if err != nil {
		t.Fatalf("scoped URLTest failed: %v", err)
	}
	if result.Leaf == "" || result.Leaf != result.To {
		t.Fatalf("result leaf = %q, want the settled pick %q", result.Leaf, result.To)
	}
	if result.Delay <= 0 {
		t.Fatalf("result delay = %d, want a positive numeric reading", result.Delay)
	}
	if result.RecordID == "" || !strings.HasPrefix(result.RecordID, server.URL+"@") {
		t.Fatalf("result record-id = %q, want the url@UnixNano physical record id", result.RecordID)
	}
}

// The shade's Test targets the selected filter's group, not every URLTest group
// in the tunnel: a second group whose own fastest changed must keep its pick.
func TestForceNativeUrlTestGroupLeavesOtherGroupsAlone(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()

	var lagA, lagB atomic.Int64
	lagA.Store(int64(time.Millisecond))
	lagB.Store(int64(200 * time.Millisecond))
	autoA, autoB := gatedProxy("node-a", timedGate(&lagA)), gatedProxy("node-b", timedGate(&lagB))
	pdAuto, err := provider.NewCompatibleProvider("timed-auto", []constant.Proxy{autoA, autoB},
		provider.NewHealthCheck([]constant.Proxy{autoA, autoB}, server.URL, 5000, 60, false, nil))
	if err != nil {
		t.Fatal(err)
	}
	auto, err := outboundgroup.NewURLTest(
		outboundgroup.GroupCommonOption{Name: "Auto", URL: server.URL},
		outboundgroup.URLTestOption{}, autoA, []cp.ProxyProvider{pdAuto})
	if err != nil {
		t.Fatal(err)
	}

	var lagX, lagY atomic.Int64
	lagX.Store(int64(time.Millisecond))
	lagY.Store(int64(200 * time.Millisecond))
	otherX, otherY := gatedProxy("node-x", timedGate(&lagX)), gatedProxy("node-y", timedGate(&lagY))
	pdOther, err := provider.NewCompatibleProvider("timed-other", []constant.Proxy{otherX, otherY},
		provider.NewHealthCheck([]constant.Proxy{otherX, otherY}, server.URL, 5000, 60, false, nil))
	if err != nil {
		t.Fatal(err)
	}
	other, err := outboundgroup.NewURLTest(
		outboundgroup.GroupCommonOption{Name: "Other", URL: server.URL},
		outboundgroup.URLTestOption{}, otherX, []cp.ProxyProvider{pdOther})
	if err != nil {
		t.Fatal(err)
	}
	tunnel.UpdateProxies(map[string]constant.Proxy{
		"node-a": autoA, "node-b": autoB, "Auto": adapter.NewProxy(auto),
		"node-x": otherX, "node-y": otherY, "Other": adapter.NewProxy(other),
	}, map[string]cp.ProxyProvider{"timed-auto": pdAuto, "timed-other": pdOther})
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })

	pdAuto.HealthCheck()
	pdOther.HealthCheck()
	if got := auto.Now(); got != "node-a" {
		t.Fatalf("Auto initial pick = %q, want node-a", got)
	}
	if got := other.Now(); got != "node-x" {
		t.Fatalf("Other initial pick = %q, want node-x", got)
	}

	// Both groups' fastest change, but only Auto is asked to re-pick.
	lagA.Store(int64(200 * time.Millisecond))
	lagB.Store(int64(time.Millisecond))
	lagX.Store(int64(200 * time.Millisecond))
	lagY.Store(int64(time.Millisecond))
	time.Sleep(1100 * time.Millisecond)

	if _, err := handleForceNativeUrlTestGroup(&ForceNativeUrlTestParams{GroupName: "Auto"}); err != nil {
		t.Fatalf("scoped URLTest failed: %v", err)
	}
	if got := auto.Now(); got != "node-b" {
		t.Fatalf("Auto re-pick = %q, want node-b", got)
	}
	// Other's cache was not reset: it keeps the pick from before its members
	// changed, proving the re-pick is scoped to the named group.
	if got := other.Now(); got != "node-x" {
		t.Fatalf("Other pick = %q, want node-x untouched by the scoped Auto test", got)
	}
}

// A manually pinned URLTest group is the owner's choice: the scoped Test must
// still measure it, but never ForceSet over the pin.
func TestForceNativeUrlTestGroupPreservesAPinnedSelection(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	a, b := namedProxy("node-a"), namedProxy("node-b")
	pd, err := provider.NewCompatibleProvider("timed", []constant.Proxy{a, b},
		provider.NewHealthCheck([]constant.Proxy{a, b}, server.URL, 5000, 60, false, nil))
	if err != nil {
		t.Fatal(err)
	}
	group, err := outboundgroup.NewURLTest(
		outboundgroup.GroupCommonOption{Name: "Auto", URL: server.URL},
		outboundgroup.URLTestOption{}, a, []cp.ProxyProvider{pd})
	if err != nil {
		t.Fatal(err)
	}
	tunnel.UpdateProxies(map[string]constant.Proxy{"node-a": a, "node-b": b, "Auto": adapter.NewProxy(group)},
		map[string]cp.ProxyProvider{"timed": pd})
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })

	group.ForceSet("node-a")

	result, err := handleForceNativeUrlTestGroup(&ForceNativeUrlTestParams{GroupName: "Auto"})
	if err != nil {
		t.Fatalf("scoped URLTest failed: %v", err)
	}
	if !result.Measured {
		t.Fatalf("a pinned group must still be measured, not skipped: %+v", result)
	}
	if result.Repicked {
		t.Fatalf("a pinned group was re-picked: %+v", result)
	}
	if got := group.Now(); got != "node-a" {
		t.Fatalf("pin = %q, want node-a preserved", got)
	}
}

// A pin placed while the shade's check is running must survive the re-pick: the
// handler re-reads the raw selection under selectMu immediately before ForceSet.
func TestForceNativeUrlTestGroupDoesNotWipeAPinPlacedDuringTheCheck(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()

	entered := make(chan struct{}, 2)
	release := make(chan struct{})
	blocking := func(ctx context.Context) error {
		entered <- struct{}{}
		select {
		case <-release:
			return nil
		case <-ctx.Done():
			return ctx.Err()
		}
	}
	a := gatedProxy("node-a", blocking)
	b := gatedProxy("node-b", blocking)
	pd, err := provider.NewCompatibleProvider("timed", []constant.Proxy{a, b},
		provider.NewHealthCheck([]constant.Proxy{a, b}, server.URL, 5000, 60, false, nil))
	if err != nil {
		t.Fatal(err)
	}
	group, err := outboundgroup.NewURLTest(
		outboundgroup.GroupCommonOption{Name: "Auto", URL: server.URL},
		outboundgroup.URLTestOption{}, a, []cp.ProxyProvider{pd})
	if err != nil {
		t.Fatal(err)
	}
	tunnel.UpdateProxies(map[string]constant.Proxy{"node-a": a, "node-b": b, "Auto": adapter.NewProxy(group)},
		map[string]cp.ProxyProvider{"timed": pd})
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })

	done := make(chan *ForceNativeUrlTestResult, 1)
	failed := make(chan error, 1)
	go func() {
		result, err := handleForceNativeUrlTestGroup(&ForceNativeUrlTestParams{GroupName: "Auto"})
		if err != nil {
			failed <- err
			return
		}
		done <- result
	}()

	// Wait until the native check is in flight, then pin node-b the way a row
	// tap does: set the selection and end any hold, under selectMu.
	<-entered
	<-entered
	selectMu.Lock()
	group.ForceSet("node-b")
	userPicked("Auto")
	selectMu.Unlock()
	close(release)

	select {
	case result := <-done:
		if result.Repicked {
			t.Fatalf("the pin placed during the check was wiped: %+v", result)
		}
		if !result.Measured {
			t.Fatalf("the group was not measured: %+v", result)
		}
	case err := <-failed:
		t.Fatalf("scoped URLTest failed: %v", err)
	case <-time.After(8 * time.Second):
		t.Fatal("scoped URLTest did not return")
	}
	if got := group.Now(); got != "node-b" {
		t.Fatalf("pin = %q, want node-b preserved", got)
	}
}

// A transient hold (the core's pre-check pin) is masked as fixed='' to the host,
// but the raw selection is the held node. The shade's Test must measure the group
// and release only that transient hold, then re-pick — without wiping a genuine
// manual pin.
func TestForceNativeUrlTestGroupMeasuresAHeldGroupAndReleasesTheHold(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()

	var lagA, lagB atomic.Int64
	lagA.Store(int64(200 * time.Millisecond))
	lagB.Store(int64(time.Millisecond))
	a := gatedProxy("node-a", timedGate(&lagA))
	b := gatedProxy("node-b", timedGate(&lagB))
	pd, err := provider.NewCompatibleProvider("timed", []constant.Proxy{a, b},
		provider.NewHealthCheck([]constant.Proxy{a, b}, server.URL, 5000, 60, false, nil))
	if err != nil {
		t.Fatal(err)
	}
	group, err := outboundgroup.NewURLTest(
		outboundgroup.GroupCommonOption{Name: "Auto", URL: server.URL},
		outboundgroup.URLTestOption{}, a, []cp.ProxyProvider{pd})
	if err != nil {
		t.Fatal(err)
	}
	autoProxy := adapter.NewProxy(group)
	tunnel.UpdateProxies(map[string]constant.Proxy{"node-a": a, "node-b": b, "Auto": autoProxy},
		map[string]cp.ProxyProvider{"timed": pd})
	t.Cleanup(func() {
		tunnel.UpdateProxies(nil, nil)
		selectMu.Lock()
		delete(heldPicks, "Auto")
		selectMu.Unlock()
	})

	// Simulate the transient hold holdPicks would place on an apply: the raw
	// selection is node-a while the host sees fixed=''.
	selectMu.Lock()
	group.ForceSet("node-a")
	heldPicks["Auto"] = heldPick{group: autoProxy, proxy: "node-a", testURL: server.URL, revision: pickRevisions["Auto"]}
	selectMu.Unlock()

	result, err := handleForceNativeUrlTestGroup(&ForceNativeUrlTestParams{GroupName: "Auto"})
	if err != nil {
		t.Fatalf("scoped URLTest failed: %v", err)
	}
	if !result.Measured {
		t.Fatalf("held group was not measured: %+v", result)
	}
	if !result.Repicked {
		t.Fatalf("held group did not re-pick after the fresh check: %+v", result)
	}
	selectMu.Lock()
	_, stillHeld := heldPicks["Auto"]
	selectMu.Unlock()
	if stillHeld {
		t.Fatal("the transient hold outlived the fresh check")
	}
	if got := group.Now(); got != "node-b" {
		t.Fatalf("re-pick = %q, want node-b", got)
	}
}

// A provider that yields no fresh history (empty health-check URL) leaves the
// group without a new reading even after the retry; the handler must fail with
// an explicit no_new_reading error and leave the selection and cache untouched,
// never report a re-pick on stale data.
func TestForceNativeUrlTestGroupWithNoFreshReadingLeavesTheGroupUnchanged(t *testing.T) {
	a, b := namedProxy("node-a"), namedProxy("node-b")
	pd, err := provider.NewCompatibleProvider("timed", []constant.Proxy{a, b},
		provider.NewHealthCheck([]constant.Proxy{a, b}, "", 5000, 0, false, nil))
	if err != nil {
		t.Fatal(err)
	}
	group, err := outboundgroup.NewURLTest(
		outboundgroup.GroupCommonOption{Name: "Auto", URL: ""},
		outboundgroup.URLTestOption{}, a, []cp.ProxyProvider{pd})
	if err != nil {
		t.Fatal(err)
	}
	tunnel.UpdateProxies(map[string]constant.Proxy{"node-a": a, "node-b": b, "Auto": adapter.NewProxy(group)},
		map[string]cp.ProxyProvider{"timed": pd})
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })

	// The owner pinned node-b; a failed re-pick must not move it. With an empty
	// group test URL there is nothing to measure, so the scoped Test must fail
	// explicitly with no_new_reading instead of a silent success.
	group.ForceSet("node-b")

	result, err := handleForceNativeUrlTestGroup(&ForceNativeUrlTestParams{GroupName: "Auto"})
	var methodErr *MethodError
	if err == nil || !errors.As(err, &methodErr) || methodErr.Code != "no_new_reading" {
		t.Fatalf("err = %v (result %+v), want an explicit no_new_reading error", err, result)
	}
	if got := group.Now(); got != "node-b" {
		t.Fatalf("pin = %q, want node-b untouched by the failed re-pick", got)
	}
}

// A slow provider (probes of a few seconds) still completes honestly: the fresh
// reading advances the members and the group re-picks within the host's 15s
// wait, never a claimed 6.5s.
func TestForceNativeUrlTestGroupWithSlowProviderStillRepicks(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()

	var lagA, lagB atomic.Int64
	lagA.Store(int64(2 * time.Second))
	lagB.Store(int64(time.Millisecond))
	a := gatedProxy("node-a", timedGate(&lagA))
	b := gatedProxy("node-b", timedGate(&lagB))
	pd, err := provider.NewCompatibleProvider("timed", []constant.Proxy{a, b},
		provider.NewHealthCheck([]constant.Proxy{a, b}, server.URL, 5000, 60, false, nil))
	if err != nil {
		t.Fatal(err)
	}
	group, err := outboundgroup.NewURLTest(
		outboundgroup.GroupCommonOption{Name: "Auto", URL: server.URL},
		outboundgroup.URLTestOption{}, a, []cp.ProxyProvider{pd})
	if err != nil {
		t.Fatal(err)
	}
	tunnel.UpdateProxies(map[string]constant.Proxy{"node-a": a, "node-b": b, "Auto": adapter.NewProxy(group)},
		map[string]cp.ProxyProvider{"timed": pd})
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })

	start := time.Now()
	result, err := handleForceNativeUrlTestGroup(&ForceNativeUrlTestParams{GroupName: "Auto"})
	if err != nil {
		t.Fatalf("slow provider re-pick failed: %v", err)
	}
	if !result.Measured {
		t.Fatalf("slow provider was not measured: %+v", result)
	}
	if got := group.Now(); got != "node-b" {
		t.Fatalf("re-pick = %q, want node-b (fastest)", got)
	}
	if elapsed := time.Since(start); elapsed > 10*time.Second {
		t.Fatalf("slow re-pick took %v, exceeding the honest bound", elapsed)
	}
}

// The scoped Test must measure only the group's own members, never a whole
// provider: a node the same provider supplies but the group's filter excludes
// must receive zero new physical readings.
func TestForceNativeUrlTestGroupDoesNotMeasureNodesTheFilterExcludes(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()

	var lagA, lagB, lagC atomic.Int64
	lagA.Store(int64(200 * time.Millisecond))
	lagB.Store(int64(time.Millisecond))
	lagC.Store(int64(time.Millisecond))
	a := gatedProxy("node-a", timedGate(&lagA))
	b := gatedProxy("node-b", timedGate(&lagB))
	c := gatedProxy("node-c", timedGate(&lagC))

	// One provider supplies all three nodes; the group's filter keeps only
	// node-a and node-b, so node-c is excluded from this filter.
	parser := func(_ []byte) ([]constant.Proxy, error) {
		return []constant.Proxy{a, b, c}, nil
	}
	pd, err := provider.NewInlineProvider("timed", nil, parser,
		provider.NewHealthCheck([]constant.Proxy{a, b, c}, server.URL, 5000, 60, false, nil))
	if err != nil {
		t.Fatal(err)
	}
	group, err := outboundgroup.NewURLTest(
		outboundgroup.GroupCommonOption{Name: "Auto", URL: server.URL, Filter: "node-(a|b)"},
		outboundgroup.URLTestOption{}, a, []cp.ProxyProvider{pd})
	if err != nil {
		t.Fatal(err)
	}
	tunnel.UpdateProxies(map[string]constant.Proxy{
		"node-a": a, "node-b": b, "node-c": c, "Auto": adapter.NewProxy(group),
	}, map[string]cp.ProxyProvider{"timed": pd})
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })

	pd.HealthCheck()
	if got := group.Now(); got != "node-b" {
		t.Fatalf("initial pick = %q, want node-b (fastest member)", got)
	}
	time.Sleep(1100 * time.Millisecond) // past the one-second single-flight cooldown

	cBefore := latestDelayRecordTime(c, server.URL)
	if cBefore.IsZero() {
		t.Fatal("excluded node-c has no baseline reading to compare against")
	}
	if _, err := handleForceNativeUrlTestGroup(&ForceNativeUrlTestParams{GroupName: "Auto"}); err != nil {
		t.Fatalf("scoped URLTest failed: %v", err)
	}
	if got := latestDelayRecordTime(c, server.URL); !got.Equal(cBefore) {
		t.Fatalf("excluded node-c received a new reading (before %v, after %v): the scoped Test over-measured the provider", cBefore, got)
	}
	if got := latestDelayRecordTime(b, server.URL); !got.After(cBefore) {
		t.Fatalf("member node-b did not advance (before %v, after %v)", cBefore, got)
	}
}
