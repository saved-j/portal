package core

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
)

func TestFetchSubscriptionCarriesDeviceIdentityAndClientFormat(t *testing.T) {
	var observed http.Header
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		observed = r.Header.Clone()
		w.Header().Set("X-Hwid-Active", "true")
		_, _ = w.Write([]byte("proxies: []"))
	}))
	defer server.Close()
	payload, err := json.Marshal(map[string]any{
		"url": server.URL, "userAgent": "mihomo/1.19.34",
		"headers": map[string]string{
			"x-hwid": "PortalDuo @ vivo v2454da", "x-device-os": "Android",
			"x-ver-os": "16", "x-device-model": "vivo V2454DA",
		},
	})
	if err != nil {
		t.Fatal(err)
	}
	var params fetchSubscriptionParams
	if err := json.Unmarshal(payload, &params); err != nil {
		t.Fatal(err)
	}
	reply, err := handleFetchSubscription(params)
	if err != nil {
		t.Fatal(err)
	}
	for name, expected := range map[string]string{
		"User-Agent": "mihomo/1.19.34", "X-Hwid": "PortalDuo @ vivo v2454da",
		"X-Device-Os": "Android", "X-Ver-Os": "16", "X-Device-Model": "vivo V2454DA",
	} {
		if got := observed.Get(name); got != expected {
			t.Errorf("%s = %q, want %q", name, got, expected)
		}
	}
	if got := http.Header(reply.Headers).Get("X-Hwid-Active"); got != "true" {
		t.Errorf("provider flag = %q, want true", got)
	}
}
