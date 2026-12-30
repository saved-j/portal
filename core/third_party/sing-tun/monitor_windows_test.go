package tun

import (
	"net/netip"
	"os"
	"testing"

	"github.com/metacubex/sing-tun/internal/winipcfg"
	"github.com/metacubex/sing/common/control"
	"github.com/metacubex/sing/common/logger"
)

func TestStrongHostUplink(t *testing.T) {
	usable := func(protect bool, row *winipcfg.MibIPInterfaceRow) bool {
		c := uplinkChoice{requireStrongHost: protect}
		c.considerRoute("uplink", 1, 0, row, false)
		return c.index != 0
	}
	// The same adapter may change state on suspend, resume or ICS activation.
	for _, tc := range []struct{ connected, forwarding, weak, want bool }{
		{true, false, false, true}, {true, true, false, false}, {true, false, true, false},
		{false, false, false, false}, {true, false, false, true},
	} {
		row := &winipcfg.MibIPInterfaceRow{Connected: tc.connected, ForwardingEnabled: tc.forwarding, WeakHostSend: tc.weak}
		if got := usable(true, row); got != tc.want {
			t.Errorf("auto-route %+v: usable=%t", tc, got)
		}
		if got := usable(false, row); got != tc.connected {
			t.Errorf("ordinary monitor %+v: usable=%t", tc, got)
		}
	}
}

func TestWindowsForwardingRoutes(t *testing.T) {
	for _, tc := range []struct {
		name                           string
		wanForwarding, wifiUp, protect bool
		want                           int
		fail                           bool
	}{
		{"ICS and Wi-Fi", true, true, true, 5, false},
		{"two ordinary uplinks", false, true, true, 12, false},
		{"only forwarding WAN", true, false, true, 0, true},
		{"single strong WAN", false, false, true, 12, false},
		{"outside auto-route", true, true, false, 12, false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			c := uplinkChoice{requireStrongHost: tc.protect}
			c.considerRoute("Wi-Fi", 5, 0, &winipcfg.MibIPInterfaceRow{Connected: tc.wifiUp, Metric: 30}, false)
			c.considerRoute("WAN", 12, 0, &winipcfg.MibIPInterfaceRow{Connected: true, Metric: 25, ForwardingEnabled: tc.wanForwarding}, false)
			if c.index != tc.want || (c.err() == errUnsafeUplink) != tc.fail {
				t.Fatalf("uplink=%+v err=%v", c, c.err())
			}
		})
	}
	if err := (&uplinkChoice{requireStrongHost: true}).err(); err != ErrNoRoute {
		t.Fatalf("offline machine must still be able to resume: %v", err)
	}
}

// A virtual switch can appear as ordinary Ethernet (not IfTypePropVirtual).
// A host-only virtual on-link default must not outrank a usable gateway.
func TestWindowsVirtualDefaultRoute(t *testing.T) {
	for _, reverse := range []bool{false, true} {
		c := uplinkChoice{requireStrongHost: true}
		wifi := func() {
			c.considerRoute("Wi-Fi", 5, 0, &winipcfg.MibIPInterfaceRow{Connected: true, Metric: 30}, false)
		}
		virtual := func() {
			c.considerRoute("vEthernet", 28, 0, &winipcfg.MibIPInterfaceRow{Connected: true, Metric: 1}, true)
		}
		if reverse {
			wifi()
			virtual()
		} else {
			virtual()
			wifi()
		}
		c.considerRoute("WAN", 12, 0, &winipcfg.MibIPInterfaceRow{Connected: true, Metric: 25, ForwardingEnabled: true}, false)
		if c.index != 5 {
			t.Fatalf("selected %+v, want Wi-Fi", c)
		}
		c = uplinkChoice{requireStrongHost: true}
		virtual()
		if c.index != 28 {
			t.Fatal("a VM with no alternative lost its only uplink")
		}
		c = uplinkChoice{}
		wifi()
		virtual()
		if c.index != 28 {
			t.Fatal("unexpected change to ordinary non-TUN metric selection")
		}
	}
}

// Run on a Windows machine with an ICS uplink and a second default route.
// This only reads the live route table; no adapter or route is modified.
func TestWindowsTunEgress(t *testing.T) {
	want := os.Getenv("PORTAL_TEST_EGRESS")
	if want == "" {
		t.Skip("set PORTAL_TEST_EGRESS to the expected non-forwarding uplink")
	}
	m := &defaultInterfaceMonitor{interfaceFinder: control.NewDefaultInterfaceFinder(), logger: logger.NOP(), requireStrongHost: true}
	m.postCheckUpdate()
	got := m.DefaultInterface()
	if got == nil {
		t.Fatal("no default interface")
	}
	t.Logf("selected %s index=%d", got.Name, got.Index)
	if got.Name != want {
		t.Fatalf("got %s; want %s", got.Name, want)
	}
}

func TestForwardingFallback(t *testing.T) {
	for _, tc := range []struct {
		wifi, weak, forward bool
		want                int
	}{{false, false, true, 13}, {true, false, true, 5}, {false, true, true, 0}, {false, true, false, 0}} {
		c := uplinkChoice{requireStrongHost: true}
		c.considerDefault("WAN", 13, 0, &winipcfg.MibIPInterfaceRow{Metric: 25, Connected: true, ForwardingEnabled: tc.forward, WeakHostSend: tc.weak}, false, netip.MustParseAddr("192.168.2.1"), 1)
		c.considerRoute("Wi-Fi", 5, 0, &winipcfg.MibIPInterfaceRow{Metric: 35, Connected: tc.wifi}, false)
		if !tc.wifi && c.index != 0 {
			t.Fatal("unprotected forwarding selected")
		}
		c.useFallback()
		if c.index != tc.want {
			t.Errorf("%+v: got %+v", tc, c)
		}
	}
}
