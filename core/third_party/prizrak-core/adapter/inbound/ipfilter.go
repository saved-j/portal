package inbound

import (
	"net"
	"net/netip"
	"sync"

	C "github.com/metacubex/mihomo/constant"
)

var ipfilterMu sync.RWMutex

var lanAllowedIPs []netip.Prefix
var lanDisAllowedIPs []netip.Prefix

func SetAllowedIPs(prefixes []netip.Prefix) {
	ipfilterMu.Lock()
	defer ipfilterMu.Unlock()
	lanAllowedIPs = prefixes
}

func SetDisAllowedIPs(prefixes []netip.Prefix) {
	ipfilterMu.Lock()
	defer ipfilterMu.Unlock()
	lanDisAllowedIPs = prefixes
}

func AllowedIPs() []netip.Prefix {
	ipfilterMu.RLock()
	defer ipfilterMu.RUnlock()
	return lanAllowedIPs
}

func DisAllowedIPs() []netip.Prefix {
	ipfilterMu.RLock()
	defer ipfilterMu.RUnlock()
	return lanDisAllowedIPs
}

func IsRemoteAddrDisAllowed(addr net.Addr) bool {
	m := C.Metadata{}
	if err := m.SetRemoteAddr(addr); err != nil {
		return false
	}
	ipAddr := m.AddrPort().Addr()
	if ipAddr.IsValid() {
		return isAllowed(ipAddr) && !isDisAllowed(ipAddr)
	}
	return false
}

func isAllowed(addr netip.Addr) bool {
	ipfilterMu.RLock()
	defer ipfilterMu.RUnlock()
	return prefixesContains(lanAllowedIPs, addr)
}

func isDisAllowed(addr netip.Addr) bool {
	ipfilterMu.RLock()
	defer ipfilterMu.RUnlock()
	return prefixesContains(lanDisAllowedIPs, addr)
}
