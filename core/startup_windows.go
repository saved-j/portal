package core

import (
	"github.com/metacubex/mihomo/component/dialer"
	LC "github.com/metacubex/mihomo/listener/config"
	tun "github.com/metacubex/sing-tun"
)

// The first TUIC checks can open wildcard UDP sockets in hub.ApplyConfig,
// before updateListeners installs the TUN finder. They continue sending
// on those sockets after the more specific TUN routes go live.
func prepareStartupUDP(conf LC.Tun) func() {
	if !conf.Enable || !conf.AutoRoute || !conf.AutoDetectInterface || dialer.DefaultInterfaceFinder.Load() != nil {
		return func() {}
	}
	// Do not open unpinned early provider sockets in the gap between apply
	// and listener startup. A live lease replaces this closed gate atomically.
	if approvedForwarding.Alias != "" {
		gate := &dialer.ForwardingEgress{}
		if dialer.Forwarding.CompareAndSwap(nil, gate) {
			return func() { dialer.Forwarding.CompareAndSwap(gate, nil) }
		}
	}
	old := dialer.StartupPacketInterface.Swap(tun.StrongHostUplink())
	return func() { dialer.StartupPacketInterface.Store(old) }
}
