package dialer

import (
	"net"
	"net/netip"
	"testing"
)

func TestForwardingEgress(t *testing.T) {
	ip := netip.MustParseAddr("203.0.113.1")
	f := &ForwardingEgress{Index: 13, Source: netip.MustParseAddr("192.168.2.2"), Check: func(peer netip.Addr) bool { return peer == ip }}
	for _, tc := range []struct {
		peer netip.Addr
		want bool
	}{{ip, true}, {netip.Addr{}, false}, {netip.MustParseAddr("8.8.8.8"), false}, {netip.MustParseAddr("2001:db8::1"), false}} {
		if got := f.permits(tc.peer); got != tc.want {
			t.Fatalf("peer %v got %v", tc.peer, got)
		}
	}
}

// An unconnected QUIC transport can change destinations between writes.
// A permitted DNS socket must not become an arbitrary bypass after opening.
func TestForwardingEgressUDP(t *testing.T) {
	peer := netip.MustParseAddr("203.0.113.1")
	checked := 0
	lease := &ForwardingEgress{Alias: "WAN", Index: 13, Source: netip.MustParseAddr("192.168.2.2"), Check: func(ip netip.Addr) bool { return ip == peer }, Verify: func(ip netip.Addr) error { checked++; return nil }}
	old := Forwarding.Swap(lease)
	defer Forwarding.Store(old)
	var opt option
	opt.fallbackBind = true
	if err := lease.pin(&opt, peer); err != nil || opt.fallbackBind || opt.interfaceName != "WAN" {
		t.Fatal("wrong socket policy", err)
	}
	opt.interfaceName = "other"
	if lease.pin(&opt, peer) != errUnprotected {
		t.Fatal("ignored explicit interface mismatch")
	}
	stub := new(forwardingPacketSink)
	pc := &forwardingPacket{stub, lease}
	addr := net.UDPAddrFromAddrPort(netip.AddrPortFrom(peer, 443))
	if _, err := pc.WriteTo([]byte{1}, addr); err != nil || checked != 2 {
		t.Fatal("missing send verification", err)
	}
	if _, err := pc.WriteTo(nil, &net.UDPAddr{IP: net.IPv4(8, 8, 8, 8), Port: 443}); err != errUnprotected {
		t.Fatal("unexpected UDP bypass")
	}
	Forwarding.Store(nil)
	if _, err := pc.WriteTo(nil, addr); err != errUnprotected || stub.writes != 1 {
		t.Fatal("expired UDP lease")
	}
}

type forwardingPacketSink struct {
	net.PacketConn
	writes int
}

func (s *forwardingPacketSink) WriteTo(buf []byte, _ net.Addr) (int, error) {
	s.writes++
	return len(buf), nil
}
