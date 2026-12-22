package compat_test

import (
	"encoding/json"
	"reflect"
	"testing"

	"github.com/xtls/xray-core/infra/conf"
	"portal/xray/compat"
)

func TestLegacySubscriptionsBuildWithCurrentCore(t *testing.T) {
	for _, tc := range []struct {
		protocol, settings, accountKey, account string
	}{
		{"vless", `{"vnext":[{"address":"127.0.0.1","port":443,"users":[{"id":"11111111-1111-4111-8111-111111111111","encryption":"none"}]}]}`, "id", "11111111-1111-4111-8111-111111111111"},
		{"vmess", `{"vnext":[{"address":"127.0.0.1","port":443,"users":[{"id":"11111111-1111-4111-8111-111111111111","security":"auto"}]}]}`, "id", "11111111-1111-4111-8111-111111111111"},
		{"trojan", `{"servers":[{"address":"127.0.0.1","port":443,"password":"test-password"}]}`, "password", "test-password"},
		{"shadowsocks", `{"servers":[{"address":"127.0.0.1","port":443,"method":"aes-128-gcm","password":"test-password"}]}`, "password", "test-password"},
		{"http", `{"headers":{"X-Test":"preserved"},"servers":[{"address":"127.0.0.1","port":443,"users":[{"user":"account","pass":"test-password"}]}]}`, "user", "account"},
		{"socks", `{"servers":[{"address":"127.0.0.1","port":443,"users":[{"user":"account","pass":"test-password"}]}]}`, "user", "account"},
		{"socks", `{"servers":[{"address":"127.0.0.1","port":443}]}`, "address", "127.0.0.1"},
	} {
		t.Run(tc.protocol+"/"+tc.accountKey, func(t *testing.T) {
			raw, err := compat.OutboundSettings(tc.protocol, []byte(tc.settings), nil)
			if err != nil {
				t.Fatal(err)
			}
			var flat map[string]any
			if err := json.Unmarshal(raw, &flat); err != nil {
				t.Fatal(err)
			}
			if flat[tc.accountKey] != tc.account || flat["address"] != "127.0.0.1" || flat["port"] != float64(443) {
				t.Fatalf("lost endpoint/account: %s", raw)
			}
			if tc.protocol == "http" && flat["headers"].(map[string]any)["X-Test"] != "preserved" {
				t.Fatal("lost HTTP headers")
			}
			settings := json.RawMessage(raw)
			config := conf.OutboundDetourConfig{Protocol: tc.protocol, Settings: &settings}
			if _, err := config.Build(); err != nil {
				t.Fatalf("current Xray rejected converted subscription: %v", err)
			}
		})
	}
}

func TestRejectMultipleOrMalformedLegacyAccounts(t *testing.T) {
	for _, raw := range []string{
		`{"vnext":[]}`, `{"vnext":[null]}`, `{"vnext":[{},{}]}`,
		`{"vnext":[{"users":[]}]}`, `{"vnext":[{"users":[{},{}]}]}`,
		`{"vnext":[{"users":[null]}]}`, `{"vnext":[{"users":{}}]}`,
	} {
		if _, err := compat.OutboundSettings("vless", []byte(raw), nil); err == nil {
			t.Fatalf("accepted invalid subscription: %s", raw)
		}
	}
}

func TestMultiplexMigration(t *testing.T) {
	for _, tc := range []struct {
		settings, mux, want string
	}{
		{`{}`, `{"enabled":true,"concurrency":4,"xudpConcurrency":2,"xudpProxyUDP443":"allow"}`, `{"maxInnerConns":4,"xudpMaxInnerConns":2,"xudpProxyUDP443":"allow"}`},
		{`{}`, `{"enabled":true}`, `{"maxInnerConns":128,"xudpMaxInnerConns":0,"xudpProxyUDP443":""}`},
		{`{}`, `{"enabled":false,"concurrency":4}`, `null`},
		{`{}`, `{"enabled":true,"concurrency":-1,"xudpConcurrency":-1}`, `{"maxInnerConns":0,"xudpMaxInnerConns":0,"xudpProxyUDP443":""}`},
		{`{"multiplex":{"maxInnerConns":8,"maxReuseTimes":16}}`, `{"enabled":true,"concurrency":4}`, `{"maxInnerConns":8,"maxReuseTimes":16}`},
		{`{"multiplex":{"concurrency":4,"xudpConcurrency":2}}`, `null`, `{"maxInnerConns":4,"xudpMaxInnerConns":2}`},
		{`{"multiplex":{"concurrency":4,"maxInnerConns":8}}`, `null`, `{"maxInnerConns":8}`},
	} {
		for _, protocol := range []string{"vless", "vmess"} {
			raw, err := compat.OutboundSettings(protocol, []byte(tc.settings), []byte(tc.mux))
			if err != nil {
				t.Fatal(err)
			}
			var actual map[string]any
			var want any
			json.Unmarshal(raw, &actual)
			json.Unmarshal([]byte(tc.want), &want)
			if !reflect.DeepEqual(actual["multiplex"], want) {
				t.Fatalf("%s: %s: got %s, want multiplex %s", protocol, tc.mux, raw, tc.want)
			}
		}
	}
}

func TestModernSettingsAndUnrelatedProtocolsSurvive(t *testing.T) {
	const flat = `{"address":"127.0.0.1","port":443,"id":"id","encryption":"none","custom":{"n":9007199254740993}}`
	raw, err := compat.OutboundSettings("vless", []byte(flat), nil)
	if err != nil {
		t.Fatal(err)
	}
	var before, after map[string]json.RawMessage
	json.Unmarshal([]byte(flat), &before)
	json.Unmarshal(raw, &after)
	if !reflect.DeepEqual(before, after) {
		t.Fatalf("modified modern fields: %s", raw)
	}
	const dns = `{"servers":["1.1.1.1","8.8.8.8"]}`
	if raw, err := compat.OutboundSettings("dns", []byte(dns), nil); err != nil || string(raw) != dns {
		t.Fatalf("modified DNS settings: %s: %v", raw, err)
	}
	if raw, err := compat.OutboundSettings("vless", []byte(`{"address":"flat.example","vnext":[{}]}`), nil); err != nil || string(raw) != `{"address":"flat.example"}` {
		t.Fatalf("flat address lost precedence: %s: %v", raw, err)
	}
}

func TestAccountCannotOverrideEndpointOrMultiplex(t *testing.T) {
	const legacy = `{"vnext":[{"address":"127.0.0.1","port":443,"users":[{"id":"id","encryption":"none","address":"ignored.example","port":1234,"multiplex":{"maxInnerConns":8}}]}]}`
	raw, err := compat.OutboundSettings("vless", []byte(legacy), nil)
	if err != nil {
		t.Fatal(err)
	}
	var settings map[string]any
	json.Unmarshal(raw, &settings)
	if settings["address"] != "127.0.0.1" || settings["port"] != float64(443) || settings["multiplex"] != nil {
		t.Fatalf("ignored account fields changed outbound behavior: %s", raw)
	}
}
