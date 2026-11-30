package provider

import (
	"context"
	"sync"
	"testing"

	"github.com/metacubex/mihomo/common/utils"
	C "github.com/metacubex/mihomo/constant"
)

type countingProxy struct {
	C.Proxy
	mu    sync.Mutex
	calls int
}

func (p *countingProxy) Name() string { return "red-green" }

func (p *countingProxy) URLTest(ctx context.Context, url string, expectedStatus utils.IntRanges[uint16]) (uint16, error) {
	p.mu.Lock()
	p.calls++
	p.mu.Unlock()
	return 10, nil
}

func (p *countingProxy) AliveForTestUrl(url string) bool { return true }
func (p *countingProxy) LastDelayForTestUrl(url string) uint16 { return 10 }
func (p *countingProxy) count() int { p.mu.Lock(); defer p.mu.Unlock(); return p.calls }

// A duplicate manual check while one is in flight (or within its one-second
// window) must be rejected — joined to the in-flight result — never queued.
func TestDuplicateCheckIsRejectedNotQueued(t *testing.T) {
	proxy := &countingProxy{}
	hc := NewHealthCheck([]C.Proxy{proxy}, "http://redgreen.test/generate_204", 1000, 300, false, nil)
	defer hc.close()

	hc.check()
	hc.check() // immediate duplicate
	if got := proxy.count(); got != 1 {
		t.Fatalf("duplicate check was queued: %d checks, want 1", got)
	}
}
