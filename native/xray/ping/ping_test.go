package ping

import (
	"context"
	"errors"
	"net"
	"testing"
	"time"
)

func TestBeautifulFallbackAndBoth(t *testing.T) {
	for _, tc := range []struct {
		name      string
		tcp, icmp bool
	}{{"both", true, true}, {"tcp only", true, false}, {"icmp only", false, true}, {"neither", false, false}} {
		t.Run(tc.name, func(t *testing.T) {
			tcpCalls, echoCalls := 0, 0
			dial := func(context.Context, string, string) (net.Conn, error) {
				tcpCalls++
				if !tc.tcp {
					return nil, errors.New("TCP refused")
				}
				a, b := net.Pipe()
				b.Close()
				return a, nil
			}
			echo := func(context.Context, string) (time.Duration, error) {
				echoCalls++
				if !tc.icmp {
					return 0, errors.New("ICMP blocked")
				}
				return 20 * time.Millisecond, nil
			}
			got, err := Beautiful(context.Background(), "example.com:443", dial, echo)
			if tcpCalls != 1 || echoCalls != 1 {
				t.Fatalf("both probes must run: %d %d", tcpCalls, echoCalls)
			}
			if (err == nil) != (tc.tcp || tc.icmp) {
				t.Fatalf("result %v %v", got, err)
			}
			if tc.tcp && tc.icmp && (got < 10*time.Millisecond || got > 15*time.Millisecond) {
				t.Fatalf("not averaged: %v", got)
			}
			if !tc.tcp && tc.icmp && got != 20*time.Millisecond {
				t.Fatalf("lost ICMP-only reading: %v", got)
			}
		})
	}
}

func TestParseEcho(t *testing.T) {
	for _, text := range []string{"64 bytes time=12.5 ms", "Reply: time<1ms", "64 bytes time=12,5 ms"} {
		if d, e := ParseEcho(text); e != nil || d <= 0 {
			t.Fatalf("%s: %v %v", text, d, e)
		}
	}
	if _, e := ParseEcho("100% packet loss"); e == nil {
		t.Fatal("loss treated as reply")
	}
}
