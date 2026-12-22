package probe_test

import (
	"context"
	"errors"
	"net/url"
	"testing"
	"time"

	"portal/xray/probe"
)

func TestNormalUsesCoreHTTPingWithoutTestSiteTLS(t *testing.T) {
	for _, tc := range []struct{ target, want string }{
		{"https://example.com/204?q=1", "http://example.com/204?q=1"},
		{"https://[::1]:443/204", "http://[::1]:80/204"},
		{"https://example.com:8080/204", "http://example.com:8080/204"},
		{"http://example.com:8080/204", "http://example.com:8080/204"},
	} {
		t.Run(tc.target, func(t *testing.T) {
			got, err := probe.Measure(context.Background(), "portal-ping://normal?url="+url.QueryEscape(tc.target), "node", time.Second,
				func(ctx context.Context, target string) (time.Duration, error) {
					if target != tc.want {
						t.Fatalf("target = %s, want %s", target, tc.want)
					}
					if _, ok := ctx.Deadline(); !ok {
						t.Fatal("missing deadline")
					}
					return 42 * time.Millisecond, nil
				}, func(context.Context, string) (time.Duration, error) { t.Fatal("unexpected fallback"); return 0, nil })
			if err != nil || got != 42*time.Millisecond {
				t.Fatalf("%v %v", got, err)
			}
		})
	}
}

func TestAlternativeFailureReachesNativeWithOriginalURL(t *testing.T) {
	const target = "https://example.com/204?q=1"
	for _, method := range []string{"normal", "beautiful"} {
		for _, endpoints := range []string{"", "{}", "invalid-json"} {
			called := 0
			got, err := probe.Measure(context.Background(), "portal-ping://"+method+"?url="+url.QueryEscape(target)+"&endpoints="+url.QueryEscape(endpoints), "node", time.Second,
				func(context.Context, string) (time.Duration, error) {
					called++
					return 0, errors.New("plain HTTP refused")
				},
				func(ctx context.Context, actual string) (time.Duration, error) {
					if actual != target || ctx.Err() != nil {
						t.Fatalf("fallback lost URL or budget: %s %v", actual, ctx.Err())
					}
					return 63 * time.Millisecond, nil
				})
			if err != nil || got != 63*time.Millisecond || called != 1 {
				t.Fatalf("%s: %v %v, HTTPing calls %d", method, got, err, called)
			}
		}
	}
}

func TestBeautifulMissingEndpointFallsBackToCoreHTTPing(t *testing.T) {
	got, err := probe.Measure(context.Background(), "portal-ping://beautiful?url=http%3A%2F%2Fexample.com", "node", time.Second,
		func(context.Context, string) (time.Duration, error) { return 17 * time.Millisecond, nil },
		func(context.Context, string) (time.Duration, error) {
			t.Fatal("unexpected native fallback")
			return 0, nil
		})
	if err != nil || got != 17*time.Millisecond {
		t.Fatalf("%v %v", got, err)
	}
}
