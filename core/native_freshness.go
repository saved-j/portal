package core

import (
	"encoding/json"
	"maps"
	"sync"
	"sync/atomic"
	"time"

	"github.com/metacubex/mihomo/adapter"
	"github.com/metacubex/mihomo/adapter/outboundgroup"
	"github.com/metacubex/mihomo/constant"
)

// The compact native notification bridge is independent of the Flutter event
// stream and of Flutter's host visibility: it carries only completed physical
// measurements and committed route changes for the notification's selected
// group/leaf/test URL while a service-owned listener is registered. The
// URLTest observer only snapshots and enqueues; resolving group picks runs
// later on the bridge's own goroutine, never inside a group's cache lock.

const nativeBridgePendingLimit = 512

type nativeScope struct {
	Generation uint64 `json:"generation"`
	Profile    *int64 `json:"profile,omitempty"`
	Scope      string `json:"scope,omitempty"`
}

func (s nativeScope) equal(other nativeScope) bool {
	if s.Generation != other.Generation || s.Scope != other.Scope {
		return false
	}
	if (s.Profile == nil) != (other.Profile == nil) {
		return false
	}
	return s.Profile == nil || *s.Profile == *other.Profile
}

func nativeScopeNow() nativeScope {
	scope := nativeScope{Generation: delayGeneration.Load()}
	if profile := delayProfileID.Load(); profile != nil {
		value := *profile
		scope.Profile = &value
	}
	if current := delayHistoryScope.Load(); current != nil {
		scope.Scope = *current
	}
	return scope
}

// nativeSubscription is the notification's selected scope. Measurements outside
// it are rejected by the start observer before any queue, JSON or JNI work.
type nativeSubscription struct {
	Group   string
	Leaf    string
	TestURL string
}

func (s nativeSubscription) empty() bool {
	return s.Group == "" && s.Leaf == "" && s.TestURL == ""
}

func (s nativeSubscription) matchesMeasurement(name, url string) bool {
	if s.empty() || s.Leaf == "" || name != s.Leaf {
		return false
	}
	return s.TestURL == "" || s.TestURL == url
}

type nativeObservation struct {
	kind     string
	proxy    constant.Proxy
	name     string
	url      string
	delay    int32
	ok       bool
	record   string
	scope    nativeScope
	subEpoch uint64
}

type nativeMeasurementToken struct {
	scope    nativeScope
	subEpoch uint64
	proxy    constant.Proxy
	name     string
	url      string
}

type nativeBridgeEvent struct {
	Kind   string            `json:"kind"`
	Name   string            `json:"name,omitempty"`
	Delay  int32             `json:"delay,omitempty"`
	Ok     bool              `json:"ok,omitempty"`
	Record string            `json:"record,omitempty"`
	Picks  map[string]string `json:"picks,omitempty"`
}

type nativeBridgePayload struct {
	Generation uint64              `json:"generation"`
	Profile    *int64              `json:"profile,omitempty"`
	Scope      string              `json:"scope,omitempty"`
	Events     []nativeBridgeEvent `json:"events"`
}

type nativeFreshnessBridge struct {
	mu           sync.Mutex
	listenerMu   sync.RWMutex
	listener     func([]byte)
	listenerSet  atomic.Bool
	epoch        uint64
	pending      []nativeObservation
	routeDirty   bool
	scopeDirty   bool
	subscription nativeSubscription
	subEpoch     uint64
	lastPicks    map[string]string
	lastScope    *nativeScope
	wake         chan struct{}
	started      bool
}

var nativeBridge = &nativeFreshnessBridge{wake: make(chan struct{}, 1)}

func init() {
	adapter.SetURLTestStartObserver(observeNativeURLTestStart)
	adapter.SetURLTestObserver(observeNativeURLTest)
	outboundgroup.SetURLTestSelectionObserver(observeNativeSelection)
}

// SetNativeEventListener registers the service-owned native listener. It is
// separate from the Flutter event listener. Installing or clearing it resets
// pending work, route/scope caches and the subscription, and advances an epoch
// so a delivery already in flight for the old listener cannot escape.
func SetNativeEventListener(listener func([]byte)) {
	bridge := nativeBridge
	bridge.listenerMu.Lock()
	bridge.mu.Lock()
	bridge.listener = listener
	bridge.listenerSet.Store(listener != nil)
	bridge.epoch++
	bridge.pending = nil
	bridge.routeDirty = false
	bridge.scopeDirty = false
	bridge.subscription = nativeSubscription{}
	bridge.subEpoch++
	bridge.lastPicks = nil
	bridge.lastScope = nil
	start := false
	if listener != nil && !bridge.started {
		bridge.started = true
		start = true
	}
	bridge.mu.Unlock()
	bridge.listenerMu.Unlock()
	if start {
		go bridge.run()
	}
	bridge.signal()
}

// SetNativeSubscription scopes the bridge to the notification's selected group,
// physical leaf and test URL. Measurements outside this scope never create a
// token or enter the queue; a changed selection drops queued old-leaf results.
func SetNativeSubscription(group, leaf, testURL string) {
	bridge := nativeBridge
	next := nativeSubscription{Group: group, Leaf: leaf, TestURL: testURL}
	bridge.mu.Lock()
	if bridge.subscription == next {
		bridge.mu.Unlock()
		return
	}
	bridge.subscription = next
	bridge.subEpoch++
	bridge.pending = nil
	bridge.mu.Unlock()
	if !next.empty() {
		bridge.signal()
	}
}

func (b *nativeFreshnessBridge) signal() {
	select {
	case b.wake <- struct{}{}:
	default:
	}
}

func (b *nativeFreshnessBridge) run() {
	for range b.wake {
		for {
			b.mu.Lock()
			if b.listener == nil || (len(b.pending) == 0 && !b.routeDirty && !b.scopeDirty) {
				b.mu.Unlock()
				break
			}
			pending := b.pending
			b.pending = nil
			routeDirty := b.routeDirty
			b.routeDirty = false
			scopeDirty := b.scopeDirty
			b.scopeDirty = false
			listener := b.listener
			epoch := b.epoch
			b.mu.Unlock()
			if listener == nil {
				continue
			}
			b.deliver(epoch, pending, routeDirty, scopeDirty, listener)
		}
	}
}

func (b *nativeFreshnessBridge) active(epoch uint64) bool {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.listener != nil && b.epoch == epoch
}

func (b *nativeFreshnessBridge) deliver(
	epoch uint64,
	pending []nativeObservation,
	routeDirty bool,
	scopeDirty bool,
	listener func([]byte),
) {
	if !b.active(epoch) {
		return
	}
	current := nativeScopeNow()
	events := make([]nativeBridgeEvent, 0, len(pending)+2)

	b.mu.Lock()
	if b.listener == nil || b.epoch != epoch {
		b.mu.Unlock()
		return
	}
	scopeChanged := b.lastScope == nil || !b.lastScope.equal(current)
	needScope := scopeDirty || scopeChanged
	if scopeChanged {
		b.lastPicks = nil
	}
	if needScope {
		events = append(events, nativeBridgeEvent{Kind: "scope"})
	}
	subscription := b.subscription
	subEpoch := b.subEpoch
	b.mu.Unlock()

	measures := make([]nativeObservation, 0, len(pending))
	for _, observation := range pending {
		if observation.kind != "measure" {
			continue
		}
		if !observation.scope.equal(current) {
			continue
		}
		if observation.subEpoch != subEpoch || !subscription.matchesMeasurement(observation.name, observation.url) {
			continue
		}
		if lookupProxy(observation.name) != observation.proxy {
			continue
		}
		measures = append(measures, observation)
	}

	if routeDirty || len(measures) > 0 || needScope {
		picks := readNativeRoutePicks(subscription)
		if picks != nil {
			b.mu.Lock()
			if b.listener == nil || b.epoch != epoch ||
				b.subscription != subscription || b.subEpoch != subEpoch {
				b.mu.Unlock()
				return
			}
			changed := make(map[string]string)
			for name, leaf := range picks {
				if previous, ok := b.lastPicks[name]; !ok || previous != leaf {
					changed[name] = leaf
				}
			}
			updatedLeaf := ""
			if len(picks) > 0 && subscription.Group != "" {
				if leaf, ok := picks[subscription.Group]; ok && leaf != "" && leaf != subscription.Leaf {
					b.subscription.Leaf = leaf
					b.subEpoch++
					updatedLeaf = leaf
					b.pending = nil
				}
			}
			if updatedLeaf != "" || !maps.Equal(picks, b.lastPicks) {
				b.lastPicks = maps.Clone(picks)
				b.mu.Unlock()
				if len(changed) > 0 {
					events = append(events, nativeBridgeEvent{Kind: "route", Picks: changed})
				}
			} else {
				b.mu.Unlock()
			}
		}
	}

	for _, observation := range measures {
		events = append(events, nativeBridgeEvent{
			Kind:   "measure",
			Name:   observation.name,
			Delay:  observation.delay,
			Ok:     observation.ok,
			Record: observation.record,
		})
	}
	if len(events) == 0 {
		return
	}
	payload := nativeBridgePayload{
		Generation: current.Generation,
		Profile:    current.Profile,
		Scope:      current.Scope,
		Events:     events,
	}
	data, err := json.Marshal(payload)
	if err != nil {
		return
	}
	b.listenerMu.RLock()
	defer b.listenerMu.RUnlock()
	b.mu.Lock()
	active := b.listener != nil && b.epoch == epoch
	if active && needScope {
		delivered := current
		b.lastScope = &delivered
	}
	b.mu.Unlock()
	if !active {
		return
	}
	listener(data)
}

// resolveNativePickLeaf walks a committed selection through nested groups to the
// physical node, reading the live group view each step (dynamic providers are
// picked up by their current members) and guarding against cycles.
func resolveNativePickLeaf(name string) string {
	if name == "" {
		return ""
	}
	visited := map[string]bool{}
	current := name
	proxy := lookupProxy(current)
	for depth := 0; depth < 32; depth++ {
		if current == "" || proxy == nil || visited[current] {
			return ""
		}
		visited[current] = true
		group, ok := adapterAs[outboundgroup.ProxyGroup](proxy)
		if !ok || !isProxyGroupType(proxy.Type()) {
			return proxy.Name()
		}
		next := group.Now()
		if next == "" || next == current {
			return ""
		}
		var nextProxy constant.Proxy = lookupProxy(next)
		if nextProxy == nil {
			for _, member := range group.Proxies() {
				if member.Name() == next {
					nextProxy = member
					break
				}
			}
		}
		current = next
		proxy = nextProxy
	}
	return ""
}

func readNativeRoutePicks(subscription nativeSubscription) map[string]string {
	if subscription.Group == "" {
		return nil
	}
	leaf := resolveNativePickLeaf(subscription.Group)
	if leaf == "" {
		return nil
	}
	return map[string]string{subscription.Group: leaf}
}

func observeNativeURLTestStart(proxy constant.Proxy, name, url string) any {
	bridge := nativeBridge
	if !bridge.listenerSet.Load() {
		return nil
	}
	bridge.mu.Lock()
	defer bridge.mu.Unlock()
	if bridge.listener == nil || !bridge.subscription.matchesMeasurement(name, url) {
		return nil
	}
	return &nativeMeasurementToken{
		scope:    nativeScopeNow(),
		subEpoch: bridge.subEpoch,
		proxy:    proxy,
		name:     name,
		url:      url,
	}
}

func observeNativeURLTest(
	proxy constant.Proxy,
	name string,
	url string,
	delay uint16,
	ok bool,
	at time.Time,
	token any,
) {
	bridge := nativeBridge
	if !bridge.listenerSet.Load() {
		return
	}
	started, _ := token.(*nativeMeasurementToken)
	if started == nil || started.proxy != proxy || started.name != name || started.url != url {
		return
	}
	observation := nativeObservation{
		kind:     "measure",
		proxy:    proxy,
		name:     name,
		url:      url,
		delay:    int32(delay),
		ok:       ok && delay > 0,
		record:   delayRecordID(url, at),
		scope:    started.scope,
		subEpoch: started.subEpoch,
	}
	bridge.mu.Lock()
	if bridge.listener == nil || bridge.subEpoch != started.subEpoch ||
		!bridge.subscription.matchesMeasurement(name, url) ||
		len(bridge.pending) >= nativeBridgePendingLimit {
		bridge.mu.Unlock()
		return
	}
	bridge.pending = append(bridge.pending, observation)
	bridge.mu.Unlock()
	bridge.signal()
}

func observeNativeSelection(_, _ string) {
	markNativeRouteDirty()
}

func markNativeRouteDirty() {
	bridge := nativeBridge
	if !bridge.listenerSet.Load() {
		return
	}
	bridge.mu.Lock()
	if bridge.listener == nil {
		bridge.mu.Unlock()
		return
	}
	bridge.routeDirty = true
	bridge.mu.Unlock()
	bridge.signal()
}

func notifyNativeScopeChanged() {
	bridge := nativeBridge
	if !bridge.listenerSet.Load() {
		return
	}
	bridge.mu.Lock()
	if bridge.listener == nil {
		bridge.mu.Unlock()
		return
	}
	bridge.scopeDirty = true
	bridge.mu.Unlock()
	bridge.signal()
}
