//go:build portal_xray_embed

package main

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"net/url"
	"testing"
	"time"

	"github.com/xtls/xray-core/app/observatory"
	"github.com/xtls/xray-core/core"
	"github.com/xtls/xray-core/features/extension"
)

const portalTestConfig = `{"outbounds":[{"tag":"node","protocol":"freedom"}]}`

func TestPortalNativeAndAlternativeFallback(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodHead {
			t.Errorf("native method: %s", r.Method)
		}
		time.Sleep(30 * time.Millisecond)
		w.WriteHeader(http.StatusNoContent)
	}))
	defer server.Close()
	for _, method := range []string{"native", "normal", "beautiful"} {
		t.Run(method, func(t *testing.T) {
			target := server.URL
			if method != "native" {
				// Missing direct endpoint and CONNECT alias force the real HTTP
				// fallback through the original outbound, not a fake TLS timing.
				target = fmt.Sprintf("portal-ping://%s?url=%s&tags=%s", method, url.QueryEscape(target), url.QueryEscape(`{"node":"missing"}`))
			}
			rows, err := MeasureTags(portalTestConfig, []string{"node"}, target, 500, 1)
			if err != nil || len(rows) != 1 {
				t.Fatalf("%v %v", rows, err)
			}
			if rows[0].Delay < 30 || rows[0].Error != "" {
				t.Fatalf("not a native HTTP response: %+v", rows[0])
			}
		})
	}
}

func TestPortalBurstUsesNativeHTTPAfterAlternatives(t *testing.T) {
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodHead {
			t.Errorf("native method: %s", r.Method)
		}
		time.Sleep(30 * time.Millisecond)
		w.WriteHeader(http.StatusNoContent)
	}))
	defer server.Close()
	for _, method := range []string{"native", "normal", "beautiful"} {
		t.Run(method, func(t *testing.T) {
			target := server.URL
			if method != "native" {
				target = fmt.Sprintf("portal-ping://%s?url=%s&tags=%s", method, url.QueryEscape(target), url.QueryEscape(`{"node":"missing"}`))
			}
			quoted, _ := json.Marshal(target)
			config := fmt.Sprintf(`{"outbounds":[{"tag":"node","protocol":"freedom"}],"burstObservatory":{"subjectSelector":["node"],"pingConfig":{"destination":%s,"interval":"1h","sampling":1,"timeout":"500ms","httpMethod":"HEAD"}}}`, quoted)
			inst, err := core.StartInstance("json", []byte(config))
			if err != nil {
				t.Fatal(err)
			}
			defer inst.Close()
			observer := inst.GetFeature(extension.ObservatoryType()).(extension.Observatory)
			deadline := time.Now().Add(2 * time.Second)
			for time.Now().Before(deadline) {
				result, err := observer.GetObservation(context.Background())
				if err != nil {
					t.Fatal(err)
				}
				for _, row := range result.(*observatory.ObservationResult).Status {
					if row.OutboundTag == "node" && row.Alive && row.Delay >= 30 {
						return
					}
				}
				time.Sleep(10 * time.Millisecond)
			}
			t.Fatal("burst observer did not return the native HTTP response")
		})
	}
}

func TestPortalStopCutsNativeFallback(t *testing.T) {
	started := make(chan struct{})
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		close(started)
		<-r.Context().Done()
	}))
	defer server.Close()
	done := make(chan struct{})
	go func() {
		defer close(done)
		MeasureTags(portalTestConfig, []string{"node"}, "portal-ping://normal?url="+url.QueryEscape(server.URL)+"&tags="+url.QueryEscape(`{"node":"missing"}`), 8000, 1)
	}()
	select {
	case <-started:
	case <-time.After(time.Second):
		t.Fatal("HTTP fallback did not start")
	}
	StopMeasure()
	select {
	case <-done:
	case <-time.After(time.Second):
		t.Fatal("cancel waited for the network timeout")
	}
}
