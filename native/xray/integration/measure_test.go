//go:build portal_xray_embed

package main

import (
	"context"
	"encoding/json"
	"fmt"
	"net"
	"net/http"
	"net/http/httptest"
	"net/url"
	"strings"
	"testing"
	"time"

	"github.com/xtls/xray-core/app/observatory"
	"github.com/xtls/xray-core/core"
	vlessoutbound "github.com/xtls/xray-core/proxy/vless/outbound"
)

const portalTestConfig = `{"outbounds":[{"tag":"node","protocol":"freedom"}]}`

func TestPortalMeasureServe(t *testing.T) {
	origin := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		time.Sleep(10 * time.Millisecond)
		w.WriteHeader(http.StatusNoContent)
	}))
	defer origin.Close()
	var input, output strings.Builder
	// The second document removes the first outbound; no old core or cached result may survive.
	for i, config := range []string{portalTestConfig, strings.Replace(portalTestConfig, "node", "other", 1)} {
		fmt.Fprintf(&input, `{"id":%d,"config":%q,"tags":["node","other"],"url":%q,"timeoutMs":500}`+"\n",
			i+1, "\n"+config+"\n", origin.URL)
	}
	serveMeasure(strings.NewReader(input.String()), &output)
	lines := strings.Split(strings.TrimSuffix(output.String(), "\n"), "\n")
	if len(lines) != 3 || lines[0] != "portal-measure-v1" {
		t.Fatalf("bad framing: %q", output.String())
	}
	for i, line := range lines[1:] {
		var reply struct {
			ID     int           `json:"id"`
			Result measureResult `json:"result"`
		}
		if err := json.Unmarshal([]byte(line), &reply); err != nil {
			t.Fatal(err)
		}
		rows := reply.Result.Rows
		if reply.ID != i+1 || len(rows) != 2 || rows[i].Delay < 10 || rows[1-i].Error != "unknown outbound tag" {
			t.Fatalf("wrong reply: %s", line)
		}
	}
}

func TestPortalMeasureServeRejectsBadFrames(t *testing.T) {
	for name, frame := range map[string]string{
		"malformed":     `{"config":"private"`,
		"too many tags": `{"id":1,"tags":[` + strings.Repeat(`"a",`, 32) + `"b"]}`,
		"oversized":     `{"id":1,"config":"` + strings.Repeat("a", 8<<20) + `"}`,
	} {
		t.Run(name, func(t *testing.T) {
			var output strings.Builder
			serveMeasure(strings.NewReader(frame+"\n{\"id\":2}\n"), &output)
			if output.String() != "portal-measure-v1\n" {
				t.Fatal("bad frame did not terminate the session")
			}
		})
	}
}

func TestPortalNativeAndAlternativeHTTPing(t *testing.T) {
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
				target = fmt.Sprintf("portal-ping://%s?url=%s", method, url.QueryEscape(target))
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

func TestPortalBurstMeasuresImmediately(t *testing.T) {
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
				target = fmt.Sprintf("portal-ping://%s?url=%s", method, url.QueryEscape(target))
			}
			quoted, _ := json.Marshal(target)
			config := fmt.Sprintf(`{"outbounds":[{"tag":"node","protocol":"freedom"}],"burstObservatory":{"subjectSelector":["node"],"pingConfig":{"destination":%s,"interval":"1h","sampling":1,"timeout":"500ms","httpMethod":"HEAD"}}}`, quoted)
			inst, err := core.StartInstance("json", []byte(config))
			if err != nil {
				t.Fatal(err)
			}
			defer inst.Close()
			observer := inst.Observatory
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

func TestPortalStopCutsHTTPing(t *testing.T) {
	started := make(chan struct{})
	server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		close(started)
		<-r.Context().Done()
	}))
	defer server.Close()
	done := make(chan struct{})
	go func() {
		defer close(done)
		MeasureTags(portalTestConfig, []string{"node"}, "portal-ping://normal?url="+url.QueryEscape(server.URL), 8000, 1)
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

func TestPortalMeasuresResponseThroughVLESSWithMux(t *testing.T) {
	origin := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if r.Method != http.MethodHead || r.URL.RequestURI() != "/204?q=1" {
			t.Errorf("unexpected request: %s %s", r.Method, r.URL)
		}
		time.Sleep(40 * time.Millisecond)
		w.WriteHeader(http.StatusNoContent)
	}))
	defer origin.Close()
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	port := listener.Addr().(*net.TCPAddr).Port
	listener.Close()
	const id = "11111111-1111-4111-8111-111111111111"
	serverConfig := fmt.Sprintf(`{"inbounds":[{"listen":"127.0.0.1","port":%d,"protocol":"vless","settings":{"decryption":"none","clients":[{"id":%q}]}}],"outbounds":[{"protocol":"freedom","settings":{"finalRules":[{"action":"allow","ip":["127.0.0.1/32"]}]}}]}`, port, id)
	server, err := core.StartInstance("json", []byte(serverConfig))
	if err != nil {
		t.Fatal(err)
	}
	defer server.Close()
	for _, mux := range []bool{false, true} {
		config := fmt.Sprintf(`{"outbounds":[{"tag":"node","protocol":"vless","settings":{"vnext":[{"address":"127.0.0.1","port":%d,"users":[{"id":%q,"encryption":"none"}]}]},"mux":{"enabled":%t,"concurrency":4}}]}`, port, id, mux)
		parsed, err := core.LoadConfig("json", strings.NewReader(config))
		if err != nil {
			t.Fatal(err)
		}
		settings, err := parsed.Outbound[0].ProxySettings.GetInstance()
		if err != nil {
			t.Fatal(err)
		}
		multiplex := settings.(*vlessoutbound.Config).Multiplex
		if (multiplex != nil) != mux || (mux && multiplex.MaxInnerConns != 4) {
			t.Fatalf("legacy mux was not carried into the built config: %+v", multiplex)
		}
		for _, method := range []string{"native", "normal", "beautiful"} {
			t.Run(fmt.Sprintf("%s/mux=%t", method, mux), func(t *testing.T) {
				target := origin.URL + "/204?q=1"
				if method != "native" {
					// No direct endpoint: Beautiful must use the real outbound via Normal.
					target = "portal-ping://" + method + "?url=" + url.QueryEscape(target)
				}
				rows, err := MeasureTags(config, []string{"node"}, target, 1000, 1)
				if err != nil || len(rows) != 1 || rows[0].Delay < 40 || rows[0].Error != "" {
					t.Fatalf("response was not measured: %+v %v", rows, err)
				}
			})
		}
	}
}

func TestPortalAlternativesReachOriginalNativeProbe(t *testing.T) {
	for _, method := range []string{"normal", "beautiful"} {
		t.Run(method, func(t *testing.T) {
			normal, native := 0, 0
			server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				if r.UserAgent() != "portal-delay" {
					normal++
					conn, _, err := w.(http.Hijacker).Hijack()
					if err != nil {
						t.Error(err)
						return
					}
					conn.Close()
					return
				}
				native++
				time.Sleep(30 * time.Millisecond)
				w.WriteHeader(http.StatusNoContent)
			}))
			defer server.Close()
			rows, err := MeasureTags(portalTestConfig, []string{"node"}, "portal-ping://"+method+"?url="+url.QueryEscape(server.URL), 1000, 1)
			if err != nil || len(rows) != 1 || rows[0].Delay < 30 || normal != 1 || native != 1 {
				t.Fatalf("%+v %v; attempts %d/%d", rows, err, normal, native)
			}
		})
	}
}

func TestPortalBurstFallsBackToItsNativeMethod(t *testing.T) {
	for _, method := range []string{"normal", "beautiful"} {
		t.Run(method, func(t *testing.T) {
			server := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				if r.Method == http.MethodHead {
					conn, _, err := w.(http.Hijacker).Hijack()
					if err != nil {
						t.Error(err)
						return
					}
					conn.Close()
					return
				}
				if r.Method != http.MethodGet {
					t.Errorf("unexpected native method %s", r.Method)
				}
				time.Sleep(30 * time.Millisecond)
				w.WriteHeader(http.StatusNoContent)
			}))
			defer server.Close()
			target, _ := json.Marshal("portal-ping://" + method + "?url=" + url.QueryEscape(server.URL))
			config := fmt.Sprintf(`{"outbounds":[{"tag":"node","protocol":"freedom"}],"burstObservatory":{"subjectSelector":["node"],"pingConfig":{"destination":%s,"interval":"1h","sampling":1,"timeout":"500ms","httpMethod":"GET"}}}`, target)
			inst, err := core.StartInstance("json", []byte(config))
			if err != nil {
				t.Fatal(err)
			}
			defer inst.Close()
			observer := inst.Observatory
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
			t.Fatal("native burst fallback did not answer")
		})
	}
}
