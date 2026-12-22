package core

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"sync"
	"testing"
	"time"

	"github.com/metacubex/mihomo/adapter"
	"github.com/metacubex/mihomo/adapter/outboundgroup"
	"github.com/metacubex/mihomo/adapter/provider"
	"github.com/metacubex/mihomo/common/utils"
	"github.com/metacubex/mihomo/component/pingconfig"
	"github.com/metacubex/mihomo/constant"
	cp "github.com/metacubex/mihomo/constant/provider"
	"github.com/metacubex/mihomo/tunnel"
)

type nativePayloadEvent struct {
	Kind   string            `json:"kind"`
	Name   string            `json:"name,omitempty"`
	Delay  int32             `json:"delay,omitempty"`
	Ok     bool              `json:"ok,omitempty"`
	Record string            `json:"record,omitempty"`
	Picks  map[string]string `json:"picks,omitempty"`
}

type nativePayload struct {
	Generation uint64               `json:"generation"`
	Profile    *int64               `json:"profile,omitempty"`
	Scope      string               `json:"scope,omitempty"`
	Events     []nativePayloadEvent `json:"events"`
}

func decodeNativePayload(t *testing.T, data []byte) nativePayload {
	t.Helper()
	var payload nativePayload
	if err := json.Unmarshal(data, &payload); err != nil {
		t.Fatalf("native payload is not valid JSON: %v: %s", err, data)
	}
	return payload
}

func setNativeTestScope(t *testing.T, generation uint64, profileID int64, scope string) {
	t.Helper()
	oldGeneration := delayGeneration.Load()
	oldProfile := delayProfileID.Load()
	oldScope := delayHistoryScope.Load()
	t.Cleanup(func() {
		delayGeneration.Store(oldGeneration)
		delayProfileID.Store(oldProfile)
		delayHistoryScope.Store(oldScope)
	})
	delayGeneration.Store(generation)
	delayProfileID.Store(&profileID)
	delayHistoryScope.Store(&scope)
}

func subscribeNativeForTest(t *testing.T, group, leaf, testURL string) {
	t.Helper()
	SetNativeSubscription(group, leaf, testURL)
	t.Cleanup(func() { SetNativeSubscription("", "", "") })
}

func nativeTestListener(t *testing.T) chan []byte {
	t.Helper()
	received := make(chan []byte, 32)
	SetNativeEventListener(func(data []byte) {
		received <- append([]byte(nil), data...)
	})
	t.Cleanup(func() { SetNativeEventListener(nil) })
	return received
}

func blockingNativeTestListener(t *testing.T) (received chan []byte, entered chan struct{}, release chan struct{}) {
	t.Helper()
	received = make(chan []byte, 32)
	entered = make(chan struct{}, 1)
	release = make(chan struct{})
	SetNativeEventListener(func(data []byte) {
		received <- append([]byte(nil), data...)
		select {
		case entered <- struct{}{}:
		default:
		}
		<-release
	})
	t.Cleanup(func() {
		SetNativeEventListener(nil)
		select {
		case <-release:
		default:
			close(release)
		}
	})
	return received, entered, release
}

func waitNativePayload(t *testing.T, received <-chan []byte, timeout time.Duration) nativePayload {
	t.Helper()
	select {
	case data := <-received:
		return decodeNativePayload(t, data)
	case <-time.After(timeout):
		t.Fatal("native listener received no payload")
		return nativePayload{}
	}
}

func TestCompletedURLTestReachesNativeListener(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	proxy := namedProxy("node")
	tunnel.UpdateProxies(map[string]constant.Proxy{"node": proxy}, nil)
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	setNativeTestScope(t, 42, 17, "apply-42")
	received := nativeTestListener(t)
	subscribeNativeForTest(t, "", "node", server.URL)

	urlTest(t, proxy, server.URL)

	payload := waitNativePayload(t, received, 2*time.Second)
	if payload.Generation != 42 || payload.Profile == nil || *payload.Profile != 17 ||
		payload.Scope != "apply-42" {
		t.Fatalf("payload scope = %+v, want generation 42 profile 17 scope apply-42", payload)
	}
	var measured *nativePayloadEvent
	for index := range payload.Events {
		event := &payload.Events[index]
		if event.Kind == "measure" {
			measured = event
		}
	}
	if measured == nil {
		t.Fatalf("completed URLTest produced no measure event: %+v", payload.Events)
	}
	if measured.Name != "node" || !measured.Ok || measured.Delay <= 0 {
		t.Fatalf("measure event = %+v, want positive node delay", measured)
	}
	if measured.Record != delayRecordID(server.URL, latestDelayRecordTime(proxy, server.URL)) {
		t.Fatalf("measure record = %q, want the physical history record", measured.Record)
	}
}

func TestNativeBridgeDropsResultWhoseScopeChangedBeforeDelivery(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	proxy := namedProxy("node")
	tunnel.UpdateProxies(map[string]constant.Proxy{"node": proxy}, nil)
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	setNativeTestScope(t, 1, 5, "old-scope")
	received, entered, release := blockingNativeTestListener(t)
	subscribeNativeForTest(t, "", "node", server.URL)

	urlTest(t, proxy, server.URL)
	select {
	case <-entered:
	case <-time.After(2 * time.Second):
		t.Fatal("first native callback did not start")
	}
	if first := <-received; len(first) == 0 {
		t.Fatal("first payload was empty")
	}

	urlTest(t, proxy, server.URL)
	staleRecord := delayRecordID(server.URL, latestDelayRecordTime(proxy, server.URL))
	delayGeneration.Store(2)
	newScope := "new-scope"
	delayHistoryScope.Store(&newScope)
	close(release)

	deadline := time.After(300 * time.Millisecond)
	for {
		select {
		case data := <-received:
			payload := decodeNativePayload(t, data)
			for _, event := range payload.Events {
				if event.Kind == "measure" && event.Record == staleRecord {
					t.Fatalf("stale measurement was delivered after its scope changed: %+v", event)
				}
			}
		case <-deadline:
			return
		}
	}
}

func TestNativeBridgeCoalescesBurstAndKeepsDistinctRecords(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	proxy := namedProxy("node")
	tunnel.UpdateProxies(map[string]constant.Proxy{"node": proxy}, nil)
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	setNativeTestScope(t, 3, 9, "burst-scope")
	received, entered, release := blockingNativeTestListener(t)
	subscribeNativeForTest(t, "", "node", server.URL)

	urlTest(t, proxy, server.URL)
	select {
	case <-entered:
	case <-time.After(2 * time.Second):
		t.Fatal("first native callback did not start")
	}
	<-received // the first payload is delivered while the callback is blocked

	const burst = 4
	for range burst {
		urlTest(t, proxy, server.URL)
	}
	close(release)

	payload := waitNativePayload(t, received, 2*time.Second)
	records := map[string]bool{}
	measures := 0
	for _, event := range payload.Events {
		if event.Kind != "measure" {
			continue
		}
		measures++
		if event.Name != "node" || !event.Ok || event.Delay <= 0 {
			t.Fatalf("burst measure = %+v", event)
		}
		if event.Record == "" || records[event.Record] {
			t.Fatalf("burst measure record is missing or repeated: %+v", payload.Events)
		}
		records[event.Record] = true
	}
	if measures != burst {
		t.Fatalf("one coalesced callback carried %d measures, want %d: %+v", measures, burst, payload.Events)
	}
}

func TestUrlTestSelectionChangeReachesNativeListener(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	nodeA := gatedProxy("node-a", lagging(25*time.Millisecond))
	nodeB := gatedProxy("node-b", lagging(1*time.Millisecond))
	pd, err := provider.NewCompatibleProvider(
		"auto-provider",
		[]constant.Proxy{nodeA, nodeB},
		provider.NewHealthCheck([]constant.Proxy{nodeA, nodeB}, server.URL, 5000, 0, false, nil),
	)
	if err != nil {
		t.Fatal(err)
	}
	group, err := outboundgroup.NewURLTest(
		outboundgroup.GroupCommonOption{Name: "Auto", URL: server.URL},
		outboundgroup.URLTestOption{},
		namedProxy("DIRECT"),
		[]cp.ProxyProvider{pd},
	)
	if err != nil {
		t.Fatal(err)
	}
	groupProxy := adapter.NewProxy(group)
	tunnel.UpdateProxies(map[string]constant.Proxy{
		"node-a": nodeA, "node-b": nodeB, "Auto": groupProxy,
	}, map[string]cp.ProxyProvider{"auto-provider": pd})
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	setNativeTestScope(t, 5, 1, "selection-scope")
	received := nativeTestListener(t)
	subscribeNativeForTest(t, "Auto", "node-a", server.URL)

	if first := groupNow(t, groupProxy); first == "" {
		t.Fatal("URLTest group has no initial pick")
	}
	urlTest(t, nodeA, server.URL)
	urlTest(t, nodeB, server.URL)
	group.ForceSet("")
	if picked := groupNow(t, groupProxy); picked != "node-b" {
		t.Fatalf("URLTest group picked %q after measuring a faster node-b", picked)
	}

	deadline := time.After(2 * time.Second)
	for {
		select {
		case data := <-received:
			payload := decodeNativePayload(t, data)
			for _, event := range payload.Events {
				if event.Kind == "route" && event.Picks["Auto"] == "node-b" {
					return
				}
			}
		case <-deadline:
			t.Fatal("lazy URLTest selection change never reached the native listener")
		}
	}
}

func TestInactiveHostApplyStillAdvancesMeasurementGeneration(t *testing.T) {
	oldActive := hostActive.Swap(false)
	t.Cleanup(func() {
		hostActive.Store(oldActive)
		stopDelayWatch()
	})
	stopDelayWatch()
	before := delayGeneration.Load()
	startDelayWatch()
	if delayGeneration.Load() <= before {
		t.Fatalf("inactive apply left generation at %d, want it advanced", before)
	}
}

func TestCommittedSelectorSelectionReachesNativeListener(t *testing.T) {
	group := selectorGroup(t, "group", "node-a", "node-b")
	tunnel.UpdateProxies(map[string]constant.Proxy{"group": group}, nil)
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	setNativeTestScope(t, 9, 3, "selector-scope")
	received := nativeTestListener(t)
	subscribeNativeForTest(t, "group", "node-a", "")

	result := handleChangeProxy(&ChangeProxyParams{GroupName: "group", ProxyName: "node-b"})
	if result.Message != "" || !result.Changed {
		t.Fatalf("selector change result = %+v, want a committed change", result)
	}

	deadline := time.After(2 * time.Second)
	for {
		select {
		case data := <-received:
			payload := decodeNativePayload(t, data)
			for _, event := range payload.Events {
				if event.Kind == "route" && event.Picks["group"] == "node-b" {
					return
				}
			}
		case <-deadline:
			t.Fatal("committed selector route change never reached the native listener")
		}
	}
}

func TestNativeBridgeScopesLargeIrrelevantSweepAndDeliversSelected(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	const irrelevant = 32
	proxies := make(map[string]constant.Proxy, irrelevant+1)
	for i := range irrelevant {
		name := "irrelevant-" + string(rune('a'+i%26)) + string(rune('a'+i/26))
		proxies[name] = namedProxy(name)
	}
	selected := namedProxy("selected-node")
	proxies["selected-node"] = selected
	tunnel.UpdateProxies(proxies, nil)
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	setNativeTestScope(t, 61, 3, "sweep-scope")
	received := nativeTestListener(t)
	subscribeNativeForTest(t, "", "selected-node", server.URL)

	otherServer := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer otherServer.Close()
	urlTest(t, selected, otherServer.URL)
	select {
	case data := <-received:
		t.Fatalf("a reading for another test URL produced a callback: %s", data)
	case <-time.After(100 * time.Millisecond):
	}

	for name, proxy := range proxies {
		if name == "selected-node" {
			continue
		}
		urlTest(t, proxy, server.URL)
	}
	select {
	case data := <-received:
		t.Fatalf("irrelevant sweep produced a native callback: %s", data)
	case <-time.After(100 * time.Millisecond):
	}

	urlTest(t, selected, server.URL)
	payload := waitNativePayload(t, received, 2*time.Second)
	measures := 0
	for _, event := range payload.Events {
		if event.Kind != "measure" {
			continue
		}
		measures++
		if event.Name != "selected-node" || event.Delay <= 0 || !event.Ok || event.Record == "" {
			t.Fatalf("selected measure = %+v", event)
		}
	}
	if measures != 1 {
		t.Fatalf("selected reading delivered %d measures, want 1: %+v", measures, payload.Events)
	}
}

func TestNativeBridgeScopeResetResendsRouteCacheForSameProfile(t *testing.T) {
	group := selectorGroup(t, "ScopeGroup", "node-a", "node-b")
	tunnel.UpdateProxies(map[string]constant.Proxy{"ScopeGroup": group}, nil)
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	setNativeTestScope(t, 91, 3, "same-profile-scope")
	received := nativeTestListener(t)
	subscribeNativeForTest(t, "ScopeGroup", "node-a", "")

	handleChangeProxy(&ChangeProxyParams{GroupName: "ScopeGroup", ProxyName: "node-b"})
	seenRoute := func() bool {
		deadline := time.After(2 * time.Second)
		for {
			select {
			case data := <-received:
				payload := decodeNativePayload(t, data)
				for _, event := range payload.Events {
					if event.Kind == "route" && event.Picks["ScopeGroup"] == "node-b" {
						return true
					}
				}
			case <-deadline:
				return false
			}
		}
	}
	if !seenRoute() {
		t.Fatal("first route change never reached the listener")
	}

	delayGeneration.Add(1)
	notifyNativeScopeChanged()
	deadline := time.After(2 * time.Second)
	for {
		select {
		case data := <-received:
			payload := decodeNativePayload(t, data)
			gotScope := false
			gotRoute := false
			for _, event := range payload.Events {
				if event.Kind == "scope" {
					gotScope = true
				}
				if event.Kind == "route" && event.Picks["ScopeGroup"] == "node-b" {
					gotRoute = true
				}
			}
			if gotScope && gotRoute {
				return
			}
		case <-deadline:
			t.Fatal("a new generation with the same profile did not resend its scope/route")
		}
	}
}

func TestNativeBridgeResolvesNestedGroupToPhysicalLeaf(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	nodeA := namedProxy("node-a")
	nodeB := namedProxy("node-b")
	pd, err := provider.NewCompatibleProvider(
		"nested-provider",
		[]constant.Proxy{nodeA, nodeB},
		provider.NewHealthCheck([]constant.Proxy{nodeA, nodeB}, server.URL, 5000, 60, false, nil),
	)
	if err != nil {
		t.Fatal(err)
	}
	auto, err := outboundgroup.NewURLTest(
		outboundgroup.GroupCommonOption{Name: "Auto", URL: server.URL},
		outboundgroup.URLTestOption{},
		namedProxy("DIRECT"),
		[]cp.ProxyProvider{pd},
	)
	if err != nil {
		t.Fatal(err)
	}
	autoProxy := adapter.NewProxy(auto)
	outerProvider, err := provider.NewCompatibleProvider(
		"outer-provider",
		[]constant.Proxy{autoProxy},
		provider.NewHealthCheck([]constant.Proxy{autoProxy}, "", 0, 0, false, nil),
	)
	if err != nil {
		t.Fatal(err)
	}
	outer, err := outboundgroup.NewSelector(
		outboundgroup.GroupCommonOption{Name: "Filter"},
		outboundgroup.SelectorOption{DefaultSelected: "Auto"},
		namedProxy("DIRECT"),
		[]cp.ProxyProvider{outerProvider},
	)
	if err != nil {
		t.Fatal(err)
	}
	outerProxy := adapter.NewProxy(outer)
	tunnel.UpdateProxies(map[string]constant.Proxy{
		"node-a": nodeA, "node-b": nodeB, "Auto": autoProxy, "Filter": outerProxy,
	}, map[string]cp.ProxyProvider{"nested-provider": pd, "outer-provider": outerProvider})
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	setNativeTestScope(t, 62, 3, "nested-scope")
	received := nativeTestListener(t)
	subscribeNativeForTest(t, "Filter", "node-a", server.URL)

	markNativeRouteDirty()

	deadline := time.After(2 * time.Second)
	for {
		select {
		case data := <-received:
			payload := decodeNativePayload(t, data)
			for _, event := range payload.Events {
				if event.Kind != "route" {
					continue
				}
				if leaf := event.Picks["Filter"]; leaf == "node-a" || leaf == "node-b" {
					return
				}
				t.Fatalf("route picks did not resolve Filter to a physical leaf: %+v", event.Picks)
			}
		case <-deadline:
			t.Fatal("nested route change never reached the native listener")
		}
	}
}

func TestNativeBridgeRejectsMeasurementStartedBeforeScopeChange(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	entered := make(chan struct{}, 1)
	release := make(chan struct{})
	gate := func(ctx context.Context) error {
		select {
		case entered <- struct{}{}:
		default:
		}
		select {
		case <-release:
			return nil
		case <-ctx.Done():
			return ctx.Err()
		}
	}
	proxy := gatedProxy("node", gate)
	tunnel.UpdateProxies(map[string]constant.Proxy{"node": proxy}, nil)
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	setNativeTestScope(t, 71, 5, "before-scope")
	received := nativeTestListener(t)
	subscribeNativeForTest(t, "", "node", server.URL)

	done := make(chan struct{})
	go func() {
		urlTest(t, proxy, server.URL)
		close(done)
	}()
	select {
	case <-entered:
	case <-time.After(2 * time.Second):
		t.Fatal("URLTest did not start")
	}
	delayGeneration.Store(72)
	newScope := "after-scope"
	delayHistoryScope.Store(&newScope)
	close(release)
	<-done

	select {
	case data := <-received:
		payload := decodeNativePayload(t, data)
		for _, event := range payload.Events {
			if event.Kind == "measure" {
				t.Fatalf("a measurement started under an old scope was delivered under the new one: %+v", event)
			}
		}
	case <-time.After(200 * time.Millisecond):
	}
}

type blockingRouteGroup struct {
	*outboundgroup.Selector
	entered chan struct{}
	release chan struct{}
	once    sync.Once
}

func (g *blockingRouteGroup) Now() string {
	g.once.Do(func() {
		close(g.entered)
		<-g.release
	})
	return g.Selector.Now()
}

func TestNativeBridgeRejectsInFlightDeliveryAfterListenerReplacement(t *testing.T) {
	group := selectorGroup(t, "Filter", "node-a")
	selector, ok := group.(*adapter.Proxy).ProxyAdapter.(*outboundgroup.Selector)
	if !ok {
		t.Fatal("selector test group is not a Selector")
	}
	blocking := &blockingRouteGroup{
		Selector: selector,
		entered:  make(chan struct{}),
		release:  make(chan struct{}),
	}
	blockingProxy := adapter.NewProxy(blocking)
	tunnel.UpdateProxies(map[string]constant.Proxy{"Filter": blockingProxy}, nil)
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	setNativeTestScope(t, 81, 6, "replace-scope")

	var oldCalls atomicInt
	SetNativeEventListener(func([]byte) { oldCalls.add(1) })
	t.Cleanup(func() { SetNativeEventListener(nil) })
	subscribeNativeForTest(t, "Filter", "node-a", "")

	markNativeRouteDirty()
	select {
	case <-blocking.entered:
	case <-time.After(2 * time.Second):
		t.Fatal("route delivery did not read the pick")
	}
	newReceived := make(chan []byte, 4)
	SetNativeEventListener(func(data []byte) {
		newReceived <- append([]byte(nil), data...)
	})
	close(blocking.release)
	time.Sleep(150 * time.Millisecond)
	if oldCalls.load() != 0 {
		t.Fatalf("old listener received %d callbacks after replacement", oldCalls.load())
	}
	select {
	case <-newReceived:
	default:
	}
}

type atomicInt struct {
	mu sync.Mutex
	n  int
}

func (a *atomicInt) add(delta int) {
	a.mu.Lock()
	a.n += delta
	a.mu.Unlock()
}

func (a *atomicInt) load() int {
	a.mu.Lock()
	defer a.mu.Unlock()
	return a.n
}

type cycleRouteGroup struct {
	*outboundgroup.Selector
	next string
}

func (g *cycleRouteGroup) Now() string {
	return g.next
}

func TestNativePickResolutionGuardsCyclesAndReadsDynamicProviders(t *testing.T) {
	selectorGroupA, err := outboundgroup.NewSelector(
		outboundgroup.GroupCommonOption{Name: "CycleA"},
		outboundgroup.SelectorOption{},
		namedProxy("DIRECT"),
		nil,
	)
	if err != nil {
		t.Fatal(err)
	}
	selectorGroupB, err := outboundgroup.NewSelector(
		outboundgroup.GroupCommonOption{Name: "CycleB"},
		outboundgroup.SelectorOption{},
		namedProxy("DIRECT"),
		nil,
	)
	if err != nil {
		t.Fatal(err)
	}
	cycleA := adapter.NewProxy(&cycleRouteGroup{Selector: selectorGroupA, next: "CycleB"})
	cycleB := adapter.NewProxy(&cycleRouteGroup{Selector: selectorGroupB, next: "CycleA"})
	tunnel.UpdateProxies(map[string]constant.Proxy{"CycleA": cycleA, "CycleB": cycleB}, nil)
	if leaf := resolveNativePickLeaf("CycleA"); leaf != "" {
		t.Fatalf("cyclic groups resolved to %q, want empty", leaf)
	}

	dynamic := &dynamicProxyProvider{name: "dynamic"}
	nodeA := namedProxy("node-a")
	nodeB := namedProxy("node-b")
	dynamic.set([]constant.Proxy{nodeA})
	group, err := outboundgroup.NewSelector(
		outboundgroup.GroupCommonOption{Name: "Dynamic"},
		outboundgroup.SelectorOption{DefaultSelected: "node-a"},
		namedProxy("DIRECT"),
		[]cp.ProxyProvider{dynamic},
	)
	if err != nil {
		t.Fatal(err)
	}
	groupProxy := adapter.NewProxy(group)
	tunnel.UpdateProxies(
		map[string]constant.Proxy{"Dynamic": groupProxy, "node-a": nodeA, "node-b": nodeB},
		map[string]cp.ProxyProvider{"dynamic": dynamic},
	)
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	if leaf := resolveNativePickLeaf("Dynamic"); leaf != "node-a" {
		t.Fatalf("initial dynamic leaf = %q, want node-a", leaf)
	}
	dynamic.set([]constant.Proxy{nodeA, nodeB})
	group.ForceSet("node-b")
	if leaf := resolveNativePickLeaf("Dynamic"); leaf != "node-b" {
		t.Fatalf("updated dynamic leaf = %q, want node-b", leaf)
	}
}

type dynamicProxyProvider struct {
	mu      sync.Mutex
	name    string
	proxies []constant.Proxy
	version uint32
}

func (p *dynamicProxyProvider) set(proxies []constant.Proxy) {
	p.mu.Lock()
	p.proxies = proxies
	p.version++
	p.mu.Unlock()
}

func (p *dynamicProxyProvider) Name() string                { return p.name }
func (p *dynamicProxyProvider) VehicleType() cp.VehicleType { return cp.Compatible }
func (p *dynamicProxyProvider) Type() cp.ProviderType       { return cp.Proxy }
func (p *dynamicProxyProvider) Initial() error              { return nil }
func (p *dynamicProxyProvider) Update() error               { return nil }
func (p *dynamicProxyProvider) Proxies() []constant.Proxy {
	p.mu.Lock()
	defer p.mu.Unlock()
	return append([]constant.Proxy(nil), p.proxies...)
}
func (p *dynamicProxyProvider) Count() int {
	p.mu.Lock()
	defer p.mu.Unlock()
	return len(p.proxies)
}
func (p *dynamicProxyProvider) Touch()       {}
func (p *dynamicProxyProvider) HealthCheck() {}
func (p *dynamicProxyProvider) Version() uint32 {
	p.mu.Lock()
	defer p.mu.Unlock()
	return p.version
}
func (p *dynamicProxyProvider) RegisterHealthCheckTask(string, utils.IntRanges[uint16], string, uint) {
}
func (p *dynamicProxyProvider) HealthCheckURL() string { return "" }
func (p *dynamicProxyProvider) SetHealthChecksPaused(bool) {}

func TestOfflineConnectivityCheckDoesNotEmitFakeFailure(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	url := server.URL
	server.Close()
	profile := &pingconfig.Profile{
		URL:          url,
		Destination:  url,
		Method:       pingconfig.MethodHEAD,
		Interval:     10 * time.Second,
		Sampling:     1,
		Timeout:      200 * time.Millisecond,
		Connectivity: "http://127.0.0.1:1/generate_204",
	}
	registry := pingconfig.NewRegistry()
	if kept, conflict := registry.Add(profile); kept == nil || conflict {
		t.Fatalf("ping profile registration = %v conflict=%v", kept, conflict)
	}
	pingconfig.SetActive(registry)
	t.Cleanup(func() { pingconfig.SetActive(nil) })
	proxy := namedProxy("node")
	tunnel.UpdateProxies(map[string]constant.Proxy{"node": proxy}, nil)
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	setNativeTestScope(t, 11, 4, "offline-scope")
	received := nativeTestListener(t)
	subscribeNativeForTest(t, "", "node", url)

	urlTest(t, proxy, url)

	select {
	case data := <-received:
		payload := decodeNativePayload(t, data)
		for _, event := range payload.Events {
			if event.Kind == "measure" {
				t.Fatalf("an offline connectivity check emitted a fake failure: %+v", event)
			}
		}
	case <-time.After(250 * time.Millisecond):
	}
}
