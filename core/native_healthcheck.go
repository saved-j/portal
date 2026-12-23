package core

import (
	"context"
	"encoding/json"
	"sync"
	"time"

	"github.com/metacubex/mihomo/adapter"
	"github.com/metacubex/mihomo/adapter/outboundgroup"
	adapterprovider "github.com/metacubex/mihomo/adapter/provider"
	"github.com/metacubex/mihomo/constant"
	cp "github.com/metacubex/mihomo/constant/provider"
	"github.com/metacubex/mihomo/tunnel"
)

type nativeHistoryKey struct {
	name string
	url  string
}

// handleForceNativeUrlTest is the dashboard bolt: one call to every applied
// provider's native health check, the same check the automatic interval runs.
// It measures every configured runnable server, not one filter's. The stock
// single-flight inside each provider rejects a duplicate in-flight request (it
// joins the in-flight result rather than queueing), so a manual press never
// re-queues or resets the automatic schedule. True means at least one fresh
// physical history record appeared; a coalesced or rejected request returns
// false rather than inventing a reading. The delay watcher still delivers each
// physical record to the UI.
func handleForceNativeUrlTest() bool {
	providers := make([]cp.ProxyProvider, 0, len(tunnel.Providers()))
	for _, provider := range tunnel.Providers() {
		if provider.HealthCheckURL() != "" {
			providers = append(providers, provider)
		}
	}
	if len(providers) == 0 {
		return false
	}
	generation := delayGeneration.Load()
	before := nativeHistorySnapshot()
	var completed sync.WaitGroup
	for _, provider := range providers {
		completed.Add(1)
		go func(p cp.ProxyProvider) {
			defer completed.Done()
			p.HealthCheck()
		}(provider)
	}
	completed.Wait()
	// A completed manual check restarts the core's automatic countdown from
	// its completion; no second timer or probe is created.
	adapterprovider.ResetAllSchedules()
	if delayGeneration.Load() != generation {
		return false
	}
	return nativeHistoryAdvanced(before)
}

func nativeHistorySnapshot() map[nativeHistoryKey]time.Time {
	last := map[nativeHistoryKey]time.Time{}
	for name, proxy := range allProxies() {
		if isProxyGroupType(proxy.Type()) {
			continue
		}
		for url, state := range proxy.ExtraDelayHistories() {
			if len(state.History) > 0 {
				last[nativeHistoryKey{name: name, url: url}] = state.History[len(state.History)-1].Time
			}
		}
	}
	return last
}

func nativeHistoryAdvanced(before map[nativeHistoryKey]time.Time) bool {
	for key, when := range nativeHistorySnapshot() {
		if when.After(before[key]) {
			return true
		}
	}
	return false
}

// Scoped snapshots of a single group's members: a shade press measures its own
// filter, so a fresh reading must advance these members, not any provider that
// happens to share a node with another group.
func nativeHistorySnapshotOf(proxies []constant.Proxy) map[nativeHistoryKey]time.Time {
	last := map[nativeHistoryKey]time.Time{}
	for _, proxy := range proxies {
		if isProxyGroupType(proxy.Type()) {
			continue
		}
		for url, state := range proxy.ExtraDelayHistories() {
			if len(state.History) > 0 {
				last[nativeHistoryKey{name: proxy.Name(), url: url}] = state.History[len(state.History)-1].Time
			}
		}
	}
	return last
}

func nativeHistoryAdvancedOf(before map[nativeHistoryKey]time.Time, proxies []constant.Proxy) bool {
	for key, when := range nativeHistorySnapshotOf(proxies) {
		if when.After(before[key]) {
			return true
		}
	}
	return false
}

// The dashboard bolt is the global, no-argument form; a group-name argument
// turns the same call into the scoped form the shade's Test uses. Both share
// one method name so the Dart CoreMethod enum needs no new entry.
func forceNativeUrlTestHandler(call *MethodCall) (any, error) {
	if len(call.Arguments) == 0 || string(call.Arguments) == "null" {
		return handleForceNativeUrlTest(), nil
	}
	params, err := decodeArguments[ForceNativeUrlTestParams](call)
	if err != nil {
		return nil, err
	}
	if params.GroupName == "" {
		return handleForceNativeUrlTest(), nil
	}
	return handleForceNativeUrlTestGroup(&params)
}

// urlTestGroupOf narrows autoGroupOf to the group whose re-pick is the shade's
// business: a URLTest group caches its pick for ten seconds (fastSingle), so
// re-measuring its members alone does not move it. Fallback re-scans on every
// Now() and is left to the automatic schedule.
func urlTestGroupOf(proxy any) (*outboundgroup.URLTest, bool) {
	adapterProxy, isAdapter := proxy.(*adapter.Proxy)
	if !isAdapter {
		return nil, false
	}
	urlTest, isURLTest := adapterProxy.ProxyAdapter.(*outboundgroup.URLTest)
	return urlTest, isURLTest
}

// Non-URLTest filters use Mihomo's own ProxyGroup.URLTest, not a host-side
// sweep of individual proxies. Only this group's members are checked; the
// native history watcher reports their physical records to the UI.
func handleForceNativeProxyGroup(group constant.Proxy) (*ForceNativeUrlTestResult, error) {
	wrapped, ok := group.(*adapter.Proxy)
	if !ok {
		return nil, &MethodError{Code: "not_proxy_group", Message: "The requested proxy is not a filter"}
	}
	proxyGroup, ok := wrapped.ProxyAdapter.(outboundgroup.ProxyGroup)
	if !ok {
		return nil, &MethodError{Code: "not_proxy_group", Message: "The requested proxy is not a filter"}
	}
	members := proxyGroup.Proxies()
	if len(members) == 0 {
		return nil, &MethodError{Code: "no_members", Message: "The filter has no proxies to measure"}
	}
	generation := delayGeneration.Load()
	before := nativeHistorySnapshotOf(members)
	beforeSelection := proxyGroup.Now()
	ctx, cancel := context.WithTimeout(context.Background(), defaultDelayTestTimeout)
	defer cancel()
	_, _ = proxyGroup.URLTest(ctx, currentTestURL(), anyDelayTestStatus)
	adapterprovider.ResetAllSchedules()
	if delayGeneration.Load() != generation {
		return nil, &MethodError{Code: "config_changed", Message: "The configuration changed during the filter test"}
	}
	if !nativeHistoryAdvancedOf(before, members) {
		return nil, &MethodError{Code: "no_new_reading", Message: "The native filter test produced no new history record"}
	}
	afterSelection := proxyGroup.Now()
	delay, recordID := settledLeafReading(proxyGroup, afterSelection, currentTestURL())
	return &ForceNativeUrlTestResult{Measured: true, Repicked: afterSelection != beforeSelection, From: beforeSelection, To: afterSelection, Leaf: afterSelection, Delay: delay, RecordID: recordID}, nil
}

// rawURLTestFixed reads the group's raw selection, which is the owner's pin when
// it is a manual pick and the core's transient hold otherwise. The host sees a
// held pick masked as fixed=” (handleGetProxies), so only this raw read can
// tell the two apart.
func rawURLTestFixed(urlTest *outboundgroup.URLTest) string {
	data, err := urlTest.MarshalJSON()
	if err != nil {
		return ""
	}
	var view struct {
		Fixed string `json:"fixed"`
	}
	if json.Unmarshal(data, &view) != nil {
		return ""
	}
	return view.Fixed
}

// urlTestTestURL reads the group's health-check URL from its JSON view.
func urlTestTestURL(urlTest *outboundgroup.URLTest) string {
	data, err := urlTest.MarshalJSON()
	if err != nil {
		return ""
	}
	var view struct {
		TestURL string `json:"testUrl"`
	}
	if json.Unmarshal(data, &view) != nil {
		return ""
	}
	return view.TestURL
}

// settledLeafReading returns the settled leaf's latest physical record: the
// numeric delay and record-id the delay watcher reports for it, so the caller
// reads the measured record directly instead of issuing a follow-up dial.
func settledLeafReading(group outboundgroup.ProxyGroup, leaf, testURL string) (int32, string) {
	var member constant.Proxy
	for _, m := range group.Proxies() {
		if m.Name() == leaf {
			member = m
			break
		}
	}
	if member == nil {
		return 0, ""
	}
	state, ok := member.ExtraDelayHistories()[testURL]
	if !ok || len(state.History) == 0 {
		return 0, ""
	}
	last := state.History[len(state.History)-1]
	return delayValue(last.Delay, true), delayRecordID(testURL, last.Time)
}

func handleForceNativeUrlTestGroup(params *ForceNativeUrlTestParams) (*ForceNativeUrlTestResult, error) {
	group := lookupProxy(params.GroupName)
	if group == nil {
		return nil, &MethodError{
			Code:    "group_not_applied",
			Message: "Group is not in the applied configuration",
		}
	}
	urlTest, ok := urlTestGroupOf(group)
	if !ok {
		return handleForceNativeProxyGroup(group)
	}
	providers := urlTest.Providers()
	if len(providers) == 0 {
		return nil, &MethodError{
			Code:    "no_providers",
			Message: "The URLTest group has no providers to check",
		}
	}
	members := urlTest.Proxies()
	testURL := urlTestTestURL(urlTest)
	if testURL == "" {
		return nil, &MethodError{Code: "no_new_reading", Message: "The selected URLTest group has no test URL to measure"}
	}

	// The pick the shade sees before the re-measure.
	selectMu.Lock()
	before := urlTest.Now()
	selectMu.Unlock()

	// Run the native check of the group's members, concurrently over its
	// providers. Each provider's stock single-flight rejects a duplicate
	// request rather than queueing it, so a shade press while the same members
	// are already being checked produces no new reading and fails explicitly
	// below, never a re-pick on stale data.
	generation := delayGeneration.Load()
	snapshot := nativeHistorySnapshotOf(members)
	// Measure the group's own members through the stock group.URLTest, which
	// checks only the filter-applied proxy set (this group's members), never a
	// whole provider. The provider-wide HealthCheck would over-measure nodes
	// this group does not reference — an excluded node on the same provider
	// must receive no new physical reading.
	ctx, cancel := context.WithTimeout(context.Background(), defaultDelayTestTimeout)
	defer cancel()
	_, _ = urlTest.URLTest(ctx, testURL, anyDelayTestStatus)
	adapterprovider.ResetAllSchedules()
	if delayGeneration.Load() != generation {
		return nil, &MethodError{Code: "config_changed", Message: "The configuration changed during the scoped URLTest"}
	}
	if !nativeHistoryAdvancedOf(snapshot, members) {
		// No fresh reading: the members were not re-measured (a duplicate was
		// rejected, or the providers produced nothing), so there is nothing to
		// re-pick from. Leave the selection and the fastSingle cache untouched
		// rather than report a re-pick on stale data. This is an explicit
		// failure, never a silent success.
		return nil, &MethodError{
			Code:    "no_new_reading",
			Message: "The native URLTest produced no new reading for the selected group",
		}
	}

	// Re-pick under selectMu, re-reading the raw pin and the held pick so a pin
	// placed while the check ran is never wiped.
	selectMu.Lock()
	defer selectMu.Unlock()
	if delayGeneration.Load() != generation {
		return nil, &MethodError{Code: "config_changed", Message: "The configuration changed before the scoped re-pick"}
	}
	fixed := rawURLTestFixed(urlTest)
	pick, transientHold := heldPicks[params.GroupName]
	transientHold = transientHold && pick.proxy == fixed
	if fixed != "" && !transientHold {
		// A genuine manual pin (possibly placed while the check ran): the
		// owner's choice stands; the group was measured but is not re-picked.
		delay, recordID := settledLeafReading(urlTest, fixed, testURL)
		return &ForceNativeUrlTestResult{Measured: true, Repicked: false, From: fixed, To: fixed, Leaf: fixed, Delay: delay, RecordID: recordID}, nil
	}
	if transientHold {
		// The host masked this transient hold as fixed=''; it is the core's own
		// pre-check hold, not the owner's pick. The members were just measured,
		// so let the group re-pick and drop the hold.
		delete(heldPicks, params.GroupName)
	}
	urlTest.ForceSet("")
	after := urlTest.Now()
	delay, recordID := settledLeafReading(urlTest, after, testURL)
	return &ForceNativeUrlTestResult{Measured: true, Repicked: after != before, From: before, To: after, Leaf: after, Delay: delay, RecordID: recordID}, nil
}
