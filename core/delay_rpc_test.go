package core

import (
	"encoding/json"
	"testing"

	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/tunnel"
)

func TestDelayRPCDistinguishesUnappliedConfigFromADeadServer(t *testing.T) {
	tunnel.UpdateProxies(nil, nil)
	params, err := json.Marshal(TestDelayParams{
		ProxyName: "missing", TestUrl: "http://127.0.0.1:1", Timeout: 1,
	})
	if err != nil {
		t.Fatal(err)
	}
	response := MethodResponse{}
	if err := json.Unmarshal(handleMethodCall(&MethodCall{
		ID: "missing", Method: asyncTestDelayMethod, Arguments: params,
	}), &response); err != nil {
		t.Fatal(err)
	}
	if response.Error == nil || response.Error.Code != "proxy_not_applied" || response.Result != nil {
		t.Fatalf("missing applied proxy must be a configuration error, not a dead node: %+v", response)
	}
}

func TestDelayRPCReportsBusyInsteadOfSilentlyReturningNull(t *testing.T) {
	for range delayTestConcurrency {
		delayTestSlots <- struct{}{}
	}
	t.Cleanup(func() {
		for range delayTestConcurrency {
			<-delayTestSlots
		}
	})
	tunnel.UpdateProxies(map[string]constant.Proxy{"node": namedProxy("node")}, nil)
	t.Cleanup(func() { tunnel.UpdateProxies(nil, nil) })

	params, err := json.Marshal(TestDelayParams{
		ProxyName: "node", TestUrl: "http://127.0.0.1:1", Timeout: 1,
	})
	if err != nil {
		t.Fatal(err)
	}
	raw := handleMethodCall(&MethodCall{
		ID: "busy", Method: asyncTestDelayMethod, Arguments: params,
	})
	response := MethodResponse{}
	if err := json.Unmarshal(raw, &response); err != nil {
		t.Fatal(err)
	}
	if response.ID != "busy" || response.Error == nil ||
		response.Error.Code != "delay_not_measured" || response.Result != nil {
		t.Fatalf("a saturated core must explicitly refuse the test, not return null: %+v", response)
	}
}
