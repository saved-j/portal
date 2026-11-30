package core

import (
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/metacubex/mihomo/adapter"
	"github.com/metacubex/mihomo/adapter/outboundgroup"
	"github.com/metacubex/mihomo/adapter/provider"
	"github.com/metacubex/mihomo/constant"
	cp "github.com/metacubex/mihomo/constant/provider"
	"github.com/metacubex/mihomo/tunnel"
)

// A selected filter that is not a URLTest still belongs to the native core:
// its own members, not unrelated providers, must receive physical readings.
func TestScopedSelectorNativeMeasurementPreservesOtherGroups(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	previousTestURL := testURL.Load()
	setTestURL(server.URL)
	t.Cleanup(func() { testURL.Store(previousTestURL) })
	a, b, unrelated := namedProxy("selected-a"), namedProxy("selected-b"), namedProxy("unrelated")
	pd, err := provider.NewCompatibleProvider("selected-provider", []constant.Proxy{a, b},
		provider.NewHealthCheck([]constant.Proxy{a, b}, server.URL, 5000, 60, false, nil))
	if err != nil {
		t.Fatal(err)
	}
	selector, err := outboundgroup.NewSelector(
		outboundgroup.GroupCommonOption{Name: "Selected", URL: server.URL},
		outboundgroup.SelectorOption{}, nil, []cp.ProxyProvider{pd},
	)
	if err != nil {
		t.Fatal(err)
	}
	tunnel.UpdateProxies(map[string]constant.Proxy{
		"selected-a": a, "selected-b": b, "unrelated": unrelated,
		"Selected": adapter.NewProxy(selector),
	}, map[string]cp.ProxyProvider{"selected-provider": pd})
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	unrelatedBefore := latestDelayRecordTime(unrelated, server.URL)
	result, err := handleForceNativeUrlTestGroup(&ForceNativeUrlTestParams{GroupName: "Selected"})
	if err != nil || result == nil || !result.Measured {
		t.Fatalf("selector filter must be measured in core, result=%+v error=%v", result, err)
	}
	if result.Repicked {
		t.Fatal("measuring a manually selected filter must not overwrite its owner pick")
	}
	for _, member := range []constant.Proxy{a, b} {
		if latestDelayRecordTime(member, server.URL).IsZero() {
			t.Fatalf("filter member %s has no native reading", member.Name())
		}
	}
	if after := latestDelayRecordTime(unrelated, server.URL); !after.Equal(unrelatedBefore) {
		t.Fatal("scoped filter measurement changed an unrelated server")
	}
}

// A manual reading may change a node's history but must never replace the
// provider's own automatic schedule. The provider can still run afterward.
func TestManualCoreReadingDoesNotDisableNativeAutoCheck(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(noContentAfterAMillisecond))
	defer server.Close()
	proxy := namedProxy("node")
	pd, err := provider.NewCompatibleProvider("auto-provider", []constant.Proxy{proxy},
		provider.NewHealthCheck([]constant.Proxy{proxy}, server.URL, 5000, 60, false, nil))
	if err != nil {
		t.Fatal(err)
	}
	tunnel.UpdateProxies(map[string]constant.Proxy{"node": proxy},
		map[string]cp.ProxyProvider{"auto-provider": pd})
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })
	pd.HealthCheck()
	first := latestDelayRecordTime(proxy, server.URL)
	if first.IsZero() {
		t.Fatal("automatic provider did not create a first reading")
	}
	manual, err := handleTestDelayRPC(&TestDelayParams{ProxyName: "node", TestUrl: server.URL, Timeout: 5000})
	if err != nil || manual == nil || manual.RecordID == "" {
		t.Fatalf("manual core request did not produce a native record: %+v, %v", manual, err)
	}
	manualAt := latestDelayRecordTime(proxy, server.URL)
	if !manualAt.After(first) {
		t.Fatal("manual core test did not advance node history")
	}
	time.Sleep(1100 * time.Millisecond)
	pd.HealthCheck()
	if after := latestDelayRecordTime(proxy, server.URL); !after.After(manualAt) {
		t.Fatal("automatic provider did not resume its native check after manual test")
	}
}
