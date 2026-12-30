package sing_tun

import (
	"errors"
	"testing"

	C "github.com/metacubex/mihomo/constant"
	LC "github.com/metacubex/mihomo/listener/config"
	tun "github.com/metacubex/sing-tun"
)

func TestMixedTCPFallback(t *testing.T) {
	for _, tc := range []struct {
		name               string
		stack              C.TUNStack
		autoRoute, blocked bool
		err                error
		want               C.TUNStack
	}{
		{"blocked Mixed", C.TunMixed, true, true, nil, C.TunGvisor},
		{"allowed Mixed", C.TunMixed, true, false, nil, C.TunMixed},
		{"unavailable policy", C.TunMixed, true, false, errors.New("unavailable"), C.TunMixed},
		{"manual routes", C.TunMixed, false, true, nil, C.TunMixed},
		{"explicit System", C.TunSystem, true, true, nil, C.TunSystem},
		{"explicit gVisor", C.TunGvisor, true, true, nil, C.TunGvisor},
	} {
		t.Run(tc.name, func(t *testing.T) {
			cfg := LC.Tun{Stack: tc.stack, AutoRoute: tc.autoRoute}
			checked := false
			got := effectiveStack(cfg, func() (bool, error) { checked = true; return tc.blocked, tc.err })
			want := tc.want
			if !tun.WithGVisor {
				want = tc.stack
			}
			if got != want || checked != (tun.WithGVisor && tc.autoRoute && tc.stack == C.TunMixed) {
				t.Fatalf("got %s, checked=%t, want %s", got, checked, want)
			}
		})
	}
}
