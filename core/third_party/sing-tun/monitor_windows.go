package tun

import (
	"net/netip"
	"sync"

	"github.com/metacubex/sing-tun/internal/winipcfg"
	E "github.com/metacubex/sing/common/exceptions"
	"github.com/metacubex/sing/common/logger"
	"github.com/metacubex/sing/common/x/list"

	"golang.org/x/sys/windows"
)

// zeroTierFakeGatewayIp from
// https://github.com/zerotier/ZeroTierOne/blob/1.8.6/osdep/WindowsEthernetTap.cpp#L994
var zeroTierFakeGatewayIp = netip.MustParseAddr("25.255.255.254")

type networkUpdateMonitor struct {
	routeListener     *winipcfg.RouteChangeCallback
	interfaceListener *winipcfg.InterfaceChangeCallback
	errorHandler      E.Handler

	access    sync.Mutex
	callbacks list.List[NetworkUpdateCallback]
	logger    logger.Logger
}

func NewNetworkUpdateMonitor(logger logger.Logger) (NetworkUpdateMonitor, error) {
	return &networkUpdateMonitor{
		logger: logger,
	}, nil
}

func (m *networkUpdateMonitor) Start() error {
	routeListener, err := winipcfg.RegisterRouteChangeCallback(func(notificationType winipcfg.MibNotificationType, route *winipcfg.MibIPforwardRow2) {
		m.emit()
	})
	if err != nil {
		return err
	}
	m.routeListener = routeListener
	interfaceListener, err := winipcfg.RegisterInterfaceChangeCallback(func(notificationType winipcfg.MibNotificationType, iface *winipcfg.MibIPInterfaceRow) {
		m.emit()
	})
	if err != nil {
		routeListener.Unregister()
		return err
	}
	m.interfaceListener = interfaceListener
	return nil
}

func (m *networkUpdateMonitor) Close() error {
	if m.routeListener != nil {
		m.routeListener.Unregister()
		m.routeListener = nil
	}
	if m.interfaceListener != nil {
		m.interfaceListener.Unregister()
		m.interfaceListener = nil
	}
	return nil
}

// Forwarding (including Windows Internet Connection Sharing) allows a bound
// socket to use another interface's more specific route. IP_UNICAST_IF can
// succeed and report the requested index while traffic still re-enters TUN.
// Filter before metric selection, on every route/interface notification. Do
// not change the owner's forwarding state, even when no safe uplink is up.
type uplinkChoice struct {
	requireStrongHost bool
	alias, skipped    string
	index             int
	metric            uint64
	virtualOnLink     bool
	fallback          *forwardingDefault
}

func (c *uplinkChoice) considerRoute(alias string, index int, routeMetric uint32, iface *winipcfg.MibIPInterfaceRow, virtualOnLink bool) {
	if !iface.Connected {
		return
	}
	if c.requireStrongHost && (iface.ForwardingEnabled || iface.WeakHostSend) {
		c.skipped = alias
		return
	}
	metric := uint64(routeMetric) + uint64(iface.Metric)
	// Host-only vSwitches can advertise a cheap on-link default as normal
	// Ethernet. Prefer a real gateway, but retain the virtual fallback for
	// machines on which it is the only egress. Routed VM NICs keep their metric.
	virtualOnLink = c.requireStrongHost && virtualOnLink
	if c.alias == "" || (c.virtualOnLink && !virtualOnLink) || (c.virtualOnLink == virtualOnLink && metric < c.metric) {
		c.virtualOnLink = virtualOnLink
		c.metric, c.alias, c.index = metric, alias, index
	}
}

func (c *uplinkChoice) err() error {
	if c.alias != "" {
		return nil
	}
	if c.skipped != "" {
		return errUnsafeUplink
	}
	return ErrNoRoute
}

// Refresh reuses the same serialized check as IP Helper notifications.
func (m *defaultInterfaceMonitor) Refresh() { m.postCheckUpdate() }

// StrongHostUplink snapshots the same choice for UDP sockets opened by
// provider startup before a TUN listener owns the live monitor.
func StrongHostUplink() string {
	choice, _ := chooseUplink(true)
	return choice.alias
}

func chooseUplink(requireStrongHost bool) (uplinkChoice, error) {
	choice := uplinkChoice{requireStrongHost: requireStrongHost}
	rows, err := winipcfg.GetIPForwardTable2(windows.AF_INET)
	if err != nil {
		return choice, err
	}

	for _, row := range rows {
		if row.DestinationPrefix.PrefixLength != 0 {
			continue
		}

		if row.NextHop.Addr() == zeroTierFakeGatewayIp {
			continue
		}

		ifrow, err := row.InterfaceLUID.Interface()
		if err != nil || ifrow.OperStatus != winipcfg.IfOperStatusUp {
			continue
		}

		if ifrow.Type == winipcfg.IfTypePropVirtual || ifrow.Type == winipcfg.IfTypeSoftwareLoopback {
			continue
		}

		iface, err := row.InterfaceLUID.IPInterface(windows.AF_INET)
		if err != nil {
			continue
		}

		virtualOnLink := ifrow.Type == winipcfg.IfTypeEthernetCSMACD &&
			ifrow.InterfaceAndOperStatusFlags&winipcfg.IAOSFHardwareInterface == 0 && row.NextHop.Addr().IsUnspecified()
		choice.considerDefault(ifrow.Alias(), int(ifrow.InterfaceIndex), row.Metric, iface, virtualOnLink, row.NextHop.Addr(), row.InterfaceLUID)
	}

	return choice, choice.err()
}

func (m *defaultInterfaceMonitor) checkUpdate() error {
	choice, err := chooseUplink(m.requireStrongHost)
	// The exception is scoped to the exact default already protected by /32s.
	if m.requireStrongHost && choice.fallback != nil && protectedUplink.Load() == uint64(choice.fallback.luid) {
		choice.useFallback()
		err = choice.err()
	}
	alias, skipped := choice.alias, choice.skipped
	if err != nil {
		if skipped != "" && !m.noRoute.Load() {
			m.logger.Warn("[TUN] no safe IPv4 uplink: forwarding or weak host send on ", skipped, " can route bound sockets back into TUN")
		}
		return err
	}

	newInterface, err := m.interfaceFinder.ByIndex(choice.index)
	if err != nil {
		return E.Cause(err, "find updated interface: ", alias)
	}
	oldInterface := m.defaultInterface.Swap(newInterface)
	if oldInterface != nil && oldInterface.Equals(*newInterface) {
		return nil
	}
	if skipped == alias {
		m.logger.Info("[TUN] using protected forwarding uplink ", alias)
	} else if skipped != "" {
		m.logger.Info("[TUN] skipping IPv4 forwarding/weak host interface ", skipped, "; using ", alias)
	}
	m.emit(newInterface, 0)
	return nil
}
