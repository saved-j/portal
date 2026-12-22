//go:build portal_xray_embed

package burst

import (
	"context"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"
)

// This test is staged into Xray's burst package by build.py. Registering the
// full distro here would cycle back to burst; the manual integration test
// exercises the full core, while this one pins the native HTTP client branch.
func TestPortalNativeClientKeepsHTTPMeasurement(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodHead {
			t.Errorf("method = %s", r.Method)
		}
		time.Sleep(30 * time.Millisecond)
		w.WriteHeader(204)
	}))
	defer server.Close()
	delay, err := newDirectPingClient(server.URL, time.Second).MeasureDelay(context.Background(), http.MethodHead)
	if err != nil || delay < 30*time.Millisecond {
		t.Fatalf("%v %v", delay, err)
	}
}
