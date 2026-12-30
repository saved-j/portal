package dialer

import (
	"errors"
	"net"
	"net/netip"
	"sync/atomic"
)

// Forwarding is non-nil only while a Windows ICS route lease is held. Guard
// the resolved peer (not just the hostname): a rotating answer must not
// silently escape the route plan or turn user DIRECT requests into bypasses.
var Forwarding atomic.Pointer[ForwardingEgress]

type ForwardingEgress struct {
	Alias  string
	Index  int
	Source netip.Addr
	Check  func(netip.Addr) bool
	Verify func(netip.Addr) error
}

var errUnprotected = errors.New("no protected IPv4 route for this forwarding peer")

func (f *ForwardingEgress) permits(ip netip.Addr) bool {
	ip = ip.Unmap()
	return ip.Is4() && f.Check != nil && f.Check(ip)
}
func (f *ForwardingEgress) pin(opt *option, ip netip.Addr) error {
	if !f.permits(ip) || DefaultSocketHook != nil || (opt.interfaceName != "" && opt.interfaceName != f.Alias) {
		return errUnprotected
	}
	opt.interfaceName = f.Alias
	opt.fallbackBind = false
	return f.Verify(ip.Unmap())
}

// An unconnected UDP socket can be reused with a different WriteTo peer.
// Don't expose the raw UDPConn fast path in forwarding mode.
type forwardingPacket struct {
	net.PacketConn
	lease *ForwardingEgress
}

func (pc *forwardingPacket) WriteTo(p []byte, addr net.Addr) (int, error) {
	dst, ok := addr.(*net.UDPAddr)
	if !ok || Forwarding.Load() != pc.lease || !pc.lease.permits(dst.AddrPort().Addr()) {
		return 0, errUnprotected
	}
	if err := pc.lease.Verify(dst.AddrPort().Addr().Unmap()); err != nil {
		return 0, err
	}
	return pc.PacketConn.WriteTo(p, addr)
}
