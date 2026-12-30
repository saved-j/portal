package core

import (
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"reflect"
	"testing"
)

func TestFetchSubscriptionGatewayDetailsThroughRPC(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.URL.Path == "/start" {
			http.Redirect(w, r, "/private-path?key=private-query", http.StatusFound)
			return
		}
		w.Header().Set("Via", "1.1 private-proxy")
		http.Error(w, "private upstream text", http.StatusBadGateway)
	}))
	defer server.Close()
	params, err := json.Marshal(fetchSubscriptionParams{
		URL:       server.URL + "/start",
		UserAgent: "Happ/private-version",
		Headers:   map[string]string{"x-hwid": "private-device"},
	})
	if err != nil {
		t.Fatal(err)
	}
	frame := handleMethodCall(&MethodCall{Method: fetchSubscriptionMethod, Arguments: params})
	var reply MethodResponse
	if err := json.Unmarshal(frame, &reply); err != nil {
		t.Fatal(err)
	}
	// The app logs the entire error, so assert the complete set of public fields.
	want := &MethodError{Code: "core_error", Message: "http 502", Details: map[string]any{
		"statusCode": float64(502), "agentFamily": "Happ", "hasHwid": true,
		"engineDial": false, "envProxy": "none", "https": false,
		"redirected": true, "via": true,
	}}
	if reply.Result != nil || !reflect.DeepEqual(reply.Error, want) {
		t.Fatalf("unexpected gateway response: %s", frame)
	}
}

func TestFetchSubscriptionInvalidRequestOmitsCredentialURL(t *testing.T) {
	_, err := handleFetchSubscription(fetchSubscriptionParams{URL: "http://example.invalid/private-path/%zz"})
	if err == nil || err.Error() != "invalid subscription request" {
		t.Fatalf("expected a redacted request error, got %v", err)
	}
}

func TestFetchSubscriptionTransportErrorOmitsCredentialURL(t *testing.T) {
	server := httptest.NewServer(http.NotFoundHandler())
	server.Close()
	_, err := handleFetchSubscription(fetchSubscriptionParams{
		URL:       server.URL + "/private-path?key=private-query",
		UserAgent: "private-client/1",
	})
	if err == nil {
		t.Fatal("expected a closed port to fail")
	}
	failure := asMethodError(err)
	details, ok := failure.Details.(map[string]any)
	if failure.Message != "subscription transport: connection" || !ok || details["agentFamily"] != "other" || details["statusCode"] != nil {
		t.Fatalf("expected a redacted transport failure without an HTTP status, got %+v", failure)
	}
}

func TestFetchSubscriptionKeepsStatusOnTruncatedErrorPage(t *testing.T) {
	for _, tc := range []struct {
		status int
		want   string
	}{
		{http.StatusBadGateway, "http 502"},
		{http.StatusTooManyRequests, "http 429"},
	} {
		t.Run(tc.want, func(t *testing.T) {
			server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				w.Header().Set("Content-Length", "100")
				w.WriteHeader(tc.status)
				_, _ = w.Write([]byte("partial"))
			}))
			defer server.Close()
			_, err := handleFetchSubscription(fetchSubscriptionParams{URL: server.URL})
			if err == nil || err.Error() != tc.want {
				t.Fatalf("got %v, want %q", err, tc.want)
			}
		})
	}
}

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
			"x-hwid": "a1b2c3d4e5f60718", "x-device-os": "Android",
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
		"User-Agent": "mihomo/1.19.34", "X-Hwid": "a1b2c3d4e5f60718",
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
