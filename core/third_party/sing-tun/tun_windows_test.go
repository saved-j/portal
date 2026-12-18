//go:build windows

package tun

import (
	"errors"
	"testing"

	"github.com/metacubex/sing-tun/internal/wintun"
)

type testSessionAdapter struct {
	err        error
	startCalls int
	closeCalls int
	capacity   uint32
}

func (a *testSessionAdapter) StartSession(capacity uint32) (wintun.Session, error) {
	a.startCalls++
	a.capacity = capacity
	return wintun.Session{}, a.err
}

func (a *testSessionAdapter) Close() error {
	a.closeCalls++
	return nil
}

func TestStartSessionAdapterCleanup(t *testing.T) {
	t.Run("start failure closes adapter", func(t *testing.T) {
		adapter := &testSessionAdapter{err: errors.New("start failed")}
		_, err := startSession(adapter, 0x800000)
		if err == nil {
			t.Fatal("expected the start error")
		}
		if adapter.startCalls != 1 || adapter.capacity != 0x800000 {
			t.Fatalf("unexpected start calls: count=%d capacity=%#x", adapter.startCalls, adapter.capacity)
		}
		if adapter.closeCalls != 1 {
			t.Fatalf("adapter close calls = %d, want 1", adapter.closeCalls)
		}
	})

	t.Run("successful start keeps adapter open", func(t *testing.T) {
		adapter := &testSessionAdapter{}
		_, err := startSession(adapter, 0x800000)
		if err != nil {
			t.Fatal(err)
		}
		if adapter.closeCalls != 0 {
			t.Fatalf("adapter close calls = %d, want 0", adapter.closeCalls)
		}
	})
}
