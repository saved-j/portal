package tun

import (
	"context"
	"errors"
	"fmt"
	"net/netip"
	"os/exec"
	"path/filepath"
	"sync/atomic"
	"syscall"
	"time"
	"unsafe"

	"github.com/metacubex/sing-tun/internal/winipcfg"
	"golang.org/x/sys/windows"
)

type forwardingDefault struct {
	alias   string
	index   int
	metric  uint64
	gateway netip.Addr
	luid    winipcfg.LUID
}

func (c *uplinkChoice) considerDefault(alias string, index int, metric uint32, iface *winipcfg.MibIPInterfaceRow, virtual bool, gw netip.Addr, luid winipcfg.LUID) {
	c.considerRoute(alias, index, metric, iface, virtual)
	if !c.requireStrongHost || !iface.Connected || !iface.ForwardingEnabled || iface.WeakHostSend || !gw.Is4() || !gw.IsGlobalUnicast() {
		return
	}
	total := uint64(metric) + uint64(iface.Metric)
	if c.fallback == nil || total < c.fallback.metric {
		c.fallback = &forwardingDefault{alias, index, total, gw, luid}
	}
}
func (c *uplinkChoice) useFallback() {
	if f := c.fallback; f != nil && c.alias == "" {
		c.index, c.alias, c.metric = f.index, f.alias, f.metric
	}
}

var protectedUplink atomic.Uint64

func ProtectForwardingUplink(luid uint64) { protectedUplink.Store(luid) }

// ForwardingUplink is a read-only preflight. Never admit WeakHostSend or a
// shared LAN without a gateway, even when the owner has opted into bypasses.
func ForwardingUplink() (alias string, index int, luid uint64, gateway, source netip.Addr, err error) {
	c, e := chooseUplink(true)
	if e == nil || errors.Is(e, ErrNoRoute) {
		return
	}
	if e != errUnsafeUplink || c.fallback == nil {
		err = e
		return
	}
	f := c.fallback
	_, source, err = bestRoute(uint32(f.index), f.gateway)
	return f.alias, f.index, uint64(f.luid), f.gateway, source, err
}

var getBestRoute2 = windows.NewLazySystemDLL("iphlpapi.dll").NewProc("GetBestRoute2")

func bestRoute(index uint32, ip netip.Addr) (row winipcfg.MibIPforwardRow2, source netip.Addr, err error) {
	var dst, src winipcfg.RawSockaddrInet
	if err = dst.SetAddr(ip); err != nil {
		return
	}
	code, _, _ := getBestRoute2.Call(0, uintptr(index), 0, uintptr(unsafe.Pointer(&dst)), 0, uintptr(unsafe.Pointer(&row)), uintptr(unsafe.Pointer(&src)))
	if code != 0 {
		err = windows.Errno(code)
		return
	}
	return row, src.Addr(), nil
}

func VerifyForwardingRoute(luid uint64, gw, source, ip netip.Addr) error {
	// Deliberately no interface constraint: check what Windows will actually
	// select under weak-host routing, not what IP_UNICAST_IF requested.
	row, src, err := bestRoute(0, ip)
	if err != nil {
		return err
	}
	if uint64(row.InterfaceLUID) != luid || row.NextHop.Addr() != gw || row.DestinationPrefix.PrefixLength != 32 || src != source {
		return errors.New("bypass route does not select the expected uplink and source")
	}
	return nil
}

// Finite ActiveStore rows also expire if a crashed Core is never restarted.
const leaseSeconds = 240

func ForwardingRouteState(luid uint64, gw, ip netip.Addr) (exists, leased bool, err error) {
	row, err := winipcfg.LUID(luid).Route(netip.PrefixFrom(ip, 32), gw)
	if errors.Is(err, windows.ERROR_NOT_FOUND) || errors.Is(err, windows.ERROR_FILE_NOT_FOUND) {
		return false, false, nil
	}
	if err != nil {
		return false, false, err
	}
	return true, row.Protocol == winipcfg.RouteProtocolNetMgmt && row.Metric == 1 && !row.Immortal && row.ValidLifetime <= leaseSeconds && !row.Publish, nil
}
func CreateForwardingRoute(luid uint64, gw, ip netip.Addr) error {
	var row winipcfg.MibIPforwardRow2
	row.Init()
	row.InterfaceLUID = winipcfg.LUID(luid)
	if err := row.DestinationPrefix.SetPrefix(netip.PrefixFrom(ip, 32)); err != nil {
		return err
	}
	if err := row.NextHop.SetAddr(gw); err != nil {
		return err
	}
	row.Metric = 1
	row.Protocol = winipcfg.RouteProtocolNetMgmt
	row.ValidLifetime = leaseSeconds
	row.PreferredLifetime = leaseSeconds
	return row.Create()
}
func RenewForwardingRoute(luid uint64, gw, ip netip.Addr) error {
	row, err := winipcfg.LUID(luid).Route(netip.PrefixFrom(ip, 32), gw)
	if err != nil {
		return err
	}
	if row.ValidLifetime > leaseSeconds || row.Protocol != winipcfg.RouteProtocolNetMgmt || row.Metric != 1 || row.Immortal || row.Publish {
		return errors.New("bypass ownership changed")
	}
	row.ValidLifetime = leaseSeconds
	row.PreferredLifetime = leaseSeconds
	return row.Set()
}
func DeleteForwardingRoute(luid uint64, gw, ip netip.Addr) error {
	return winipcfg.LUID(luid).DeleteRoute(netip.PrefixFrom(ip, 32), gw)
}
func CheckForwardingIPv6() error {
	rows, err := winipcfg.GetIPForwardTable2(windows.AF_INET6)
	if err != nil {
		return err
	}
	for _, row := range rows {
		if row.DestinationPrefix.PrefixLength == 0 {
			return errors.New("forwarding bypass requires an IPv4-only uplink; IPv6 default present")
		}
	}
	return nil
}

// This command has no caller-supplied adapter name, path or script fragment.
// Only the just re-selected public adapter's kernel GUID is passed to ICS.
// Never stop SharedAccess (it also manages unrelated NATs, including WSL).
func DisableUplinkSharing(id uint64) error {
	luid := winipcfg.LUID(id)
	guid, err := luid.GUID()
	if err != nil {
		return err
	}
	sys, err := windows.GetSystemDirectory()
	if err != nil {
		return err
	}
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	const script = `$ErrorActionPreference='Stop'
 $manager=New-Object -ComObject HNetCfg.HNetShare
 foreach ($nic in $manager.EnumEveryConnection) {
   if ([guid]$manager.NetConnectionProps($nic).Guid -ne [guid]$env:PORTAL_UPLINK_GUID) {continue}
   $share=$manager.INetSharingConfigurationForINetConnection($nic)
   if ($share.SharingEnabled) {
     if ($share.SharingConnectionType -ne 0) {exit 2}
     $share.DisableSharing()
     if ($manager.INetSharingConfigurationForINetConnection($nic).SharingEnabled) {exit 3}
   }
   exit 0
 }
 exit 4`
	cmd := exec.CommandContext(ctx, filepath.Join(sys, "WindowsPowerShell", "v1.0", "powershell.exe"), "-NoLogo", "-NoProfile", "-NonInteractive", "-Command", script)
	cmd.SysProcAttr = &syscall.SysProcAttr{HideWindow: true}
	cmd.Env = append(cmd.Environ(), "PORTAL_UPLINK_GUID="+guid.String())
	if err = cmd.Run(); err != nil {
		return fmt.Errorf("disable uplink Internet Connection Sharing: %w", err)
	}
	// A manually enabled IPv4 router can forward even without an ICS role.
	row, err := luid.IPInterface(windows.AF_INET)
	if err != nil {
		return err
	}
	if row.ForwardingEnabled {
		row.ForwardingEnabled = false
		return row.Set()
	}
	return nil
}

func UplinkGUID(id uint64) (string, error) {
	guid, err := winipcfg.LUID(id).GUID()
	if err != nil {
		return "", err
	}
	return guid.String(), nil
}
