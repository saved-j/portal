package core

import (
	"context"
	"encoding/json"
	"errors"
	"net"
	"net/netip"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"time"

	"github.com/metacubex/mihomo/component/dialer"
	capture "github.com/metacubex/mihomo/component/loopback"
	"github.com/metacubex/mihomo/component/resolver"
	"github.com/metacubex/mihomo/config"
	"github.com/metacubex/mihomo/constant"
	"github.com/metacubex/mihomo/dns"
	"github.com/metacubex/mihomo/log"
	tun "github.com/metacubex/sing-tun"
	"golang.org/x/sys/windows"
)

func init() {
	detectForwarding = windowsForwarding
	disableSharing = disableWindowsSharing
	initializeForwarding = recoverWindowsRoutes
	beforeTun = beginWindowsRoutes
	afterTun = verifyWindowsRoutes
	releaseForwarding = endWindowsRoutes
}

func windowsForwarding() (l forwardingLink, err error) {
	l.Alias, l.Index, l.LUID, l.Gateway, l.Source, err = tun.ForwardingUplink()
	if err == nil && l.LUID != 0 {
		l.Scope, err = tun.UplinkGUID(l.LUID)
	}
	return
}

func disableWindowsSharing(link forwardingLink) error {
	// A decision cannot come from a profile, HTTP controller or a direct Core.
	// Helper validates the local owner SID and pipe, locks and hashes this image.
	if len(os.Args) != 2 || !strings.HasPrefix(os.Args[1], `\\.\pipe\PortalCore_`) || os.Getenv("PORTAL_HELPER_PIPE") != os.Args[1] || !windows.GetCurrentProcessToken().IsElevated() {
		return errors.New("elevated Windows Helper required to disable sharing")
	}
	if err := tun.DisableUplinkSharing(link.LUID); err != nil {
		return err
	}
	for range 25 {
		if tun.StrongHostUplink() == link.Alias {
			return nil
		}
		time.Sleep(200 * time.Millisecond)
	}
	return errors.New("no strong IPv4 default after disabling sharing")
}

type windowsRoutes struct{}

func (windowsRoutes) state(l forwardingLink, ip netip.Addr) (bypassState, error) {
	exists, owned, err := tun.ForwardingRouteState(l.LUID, l.Gateway, ip)
	if err != nil || !exists {
		return routeAbsent, err
	}
	if owned {
		return routeOwned, nil
	}
	return routeExisting, nil
}
func (windowsRoutes) add(l forwardingLink, ip netip.Addr) error {
	return tun.CreateForwardingRoute(l.LUID, l.Gateway, ip)
}
func (windowsRoutes) remove(l forwardingLink, ip netip.Addr) error {
	return tun.DeleteForwardingRoute(l.LUID, l.Gateway, ip)
}

// The journal belongs to the elevated identity, NOT the host-supplied profile
// directory. An exclusive handle excludes recovery by a second running Core.
func lockJournal() (string, *os.File, error) {
	dir, err := windows.KnownFolderPath(windows.FOLDERID_LocalAppData, 0)
	if err != nil {
		return "", nil, err
	}
	dir = filepath.Join(dir, "Portal", "TunRoutes")
	if err = os.MkdirAll(dir, 0700); err != nil {
		return "", nil, err
	}
	lock := filepath.Join(dir, "active.lock")
	name, err := windows.UTF16PtrFromString(lock)
	if err != nil {
		return "", nil, err
	}
	h, err := windows.CreateFile(name, windows.GENERIC_READ|windows.GENERIC_WRITE, 0, nil, windows.OPEN_ALWAYS, windows.FILE_ATTRIBUTE_NORMAL|windows.FILE_FLAG_DELETE_ON_CLOSE, 0)
	if err != nil {
		return "", nil, err
	}
	return filepath.Join(dir, "lease.json"), os.NewFile(uintptr(h), lock), nil
}
func recoverWindowsRoutes() error {
	if !windows.GetCurrentProcessToken().IsElevated() {
		return nil
	}
	path, lock, err := lockJournal()
	if errors.Is(err, windows.ERROR_SHARING_VIOLATION) {
		return nil
	}
	if err != nil {
		return err
	}
	defer lock.Close()
	return recoverRoutes(path, windowsRoutes{})
}

func forwardingEndpoints(cfg *config.Config) []string {
	endpoints := slices.Clone(bridgeEndpoints)
	for _, proxy := range cfg.Proxies {
		endpoints = append(endpoints, proxy.Addr())
	}
	for _, provider := range cfg.Providers {
		for _, proxy := range provider.Proxies() {
			endpoints = append(endpoints, proxy.Addr())
		}
	}
	if d := cfg.DNS; d != nil && d.Enable {
		collect := func(servers []dns.NameServer) {
			for _, ns := range servers {
				switch ns.Net {
				case "", "tcp", "tls", "https", "quic":
					if ns.ProxyName == "" || ns.ProxyName == "DIRECT" || ns.ProxyName == dns.RespectRules {
						endpoints = append(endpoints, ns.Addr)
					}
				}
			}
		}
		collect(d.DefaultNameserver)
		collect(d.NameServer)
		collect(d.Fallback)
		collect(d.ProxyServerNameserver)
		collect(d.DirectNameServer)
		for _, policy := range d.NameServerPolicy {
			collect(policy.NameServers)
		}
		for _, policy := range d.ProxyServerPolicy {
			collect(policy.NameServers)
		}
	}
	return endpoints
}

type windowsLease struct {
	captured   chan struct{}
	link       forwardingLink
	ips, owned []netip.Addr
	path       string
	lock       *os.File
	stop       chan struct{}
	watching   bool
}

var leaseMu sync.Mutex // exit fallback can run without configMu
var activeLease *windowsLease

func beginWindowsRoutes(cfg *config.Config) error {
	leaseMu.Lock()
	defer leaseMu.Unlock()
	conf := cfg.General.Tun
	if !conf.Enable || !conf.AutoRoute {
		return nil
	}
	if activeLease != nil {
		return activeLease.verify()
	}
	link, err := windowsForwarding()
	if err != nil {
		return err
	}
	needed, err := authorizeForwarding(link, link == approvedForwarding)
	if err != nil || !needed {
		return err
	}
	if !conf.AutoDetectInterface || dialer.DefaultInterface.Load() != "" {
		return errors.New("forwarding requires automatic interface selection")
	}
	if err = tun.CheckForwardingIPv6(); err != nil {
		return err
	}
	ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
	defer cancel()
	// Prefer the same hosts table / resolver that will resolve the actual
	// proxy sockets. A second answer outside this snapshot is refused by pin.
	lookup := func(ctx context.Context, network, host string) ([]netip.Addr, error) {
		if dialer.Forwarding.Load() == nil && len(bridgeEndpoints) == 0 {
			short, done := context.WithTimeout(ctx, 3*time.Second)
			ips, e := resolver.LookupIPv4WithResolver(short, host, resolver.ReadProxyServerHostResolver())
			done()
			if e == nil && len(ips) > 0 {
				return ips, nil
			}
		}
		return net.DefaultResolver.LookupNetIP(ctx, network, host)
	}
	ips, err := forwardingPlan(ctx, forwardingEndpoints(cfg), lookup)
	if err != nil {
		return err
	}
	if len(ips) == 0 {
		return errors.New("no public IPv4 forwarding endpoints")
	}
	path, lock, err := lockJournal()
	if err != nil {
		return err
	}
	lease := &windowsLease{link: link, ips: ips, path: path, lock: lock, stop: make(chan struct{})}
	defer func() {
		if activeLease != lease {
			lock.Close()
		}
	}()
	if err = recoverRoutes(path, windowsRoutes{}); err != nil {
		return err
	}
	if err = installRoutes(path, windowsRoutes{}, link, ips); err != nil {
		return err
	}
	var j routeJournal
	if data, readErr := os.ReadFile(path); readErr == nil {
		err = json.Unmarshal(data, &j)
	} else if !os.IsNotExist(readErr) {
		err = readErr
	}
	if err != nil {
		return errors.Join(err, recoverRoutes(path, windowsRoutes{}))
	}
	lease.owned = j.Missing
	if err = lease.verify(); err != nil {
		return errors.Join(err, recoverRoutes(path, windowsRoutes{}))
	}
	activeLease = lease
	lease.captured = make(chan struct{}, 1)
	capture.TunCapture.Store(&lease.captured)
	dialer.Forwarding.Store(&dialer.ForwardingEgress{Alias: link.Alias, Index: link.Index, Source: link.Source, Check: func(ip netip.Addr) bool {
		_, ok := slices.BinarySearchFunc(ips, ip, netip.Addr.Compare)
		return ok
	}, Verify: lease.verifyIP})
	// Retire any pooled sockets opened by provider health checks before the
	// TUN monitor was installed. Their replacements use the verified lease.
	resolver.ResetConnection()
	for _, provider := range cfg.Providers {
		for _, proxy := range provider.Proxies() {
			if closer, ok := proxy.Adapter().(constant.IdleCloser); ok {
				closer.CloseIdle(0)
			}
		}
	}
	tun.ProtectForwardingUplink(link.LUID)
	log.Infoln("[TUN] forwarding lease: interface=%s index=%d verified=%d temporary=%d", link.Alias, link.Index, len(ips), len(j.Missing))
	return nil
}
func (lease *windowsLease) verifyIP(ip netip.Addr) error {
	l := lease.link
	return tun.VerifyForwardingRoute(l.LUID, l.Gateway, l.Source, ip)
}
func (lease *windowsLease) verify() error {
	for _, ip := range lease.ips {
		if err := lease.verifyIP(ip); err != nil {
			return err
		}
	}
	return nil
}
func verifyWindowsRoutes() error {
	leaseMu.Lock()
	defer leaseMu.Unlock()
	l := activeLease
	if l == nil {
		return nil
	}
	if !tunListening() {
		return errors.New("TUN did not start with the forwarding lease")
	}
	if err := l.verify(); err != nil {
		return err
	}
	if !l.watching {
		l.watching = true
		go l.watch()
	}
	return nil
}
func (l *windowsLease) watch() {
	tick := time.NewTicker(5 * time.Second)
	defer tick.Stop()
	last := time.Now()
	captured := false
	for {
		select {
		case <-l.stop:
			return
		case <-tick.C:
		case <-l.captured:
			captured = true
		}
		configMu.Lock()
		select {
		case <-l.stop:
			configMu.Unlock()
			return
		default:
		}
		err := l.verify()
		if err == nil {
			err = tun.CheckForwardingIPv6()
		}
		if captured {
			err = errors.New("detected recursive TUN capture")
		}
		if err == nil && time.Since(last) > time.Minute {
			for _, ip := range l.owned {
				if err = tun.RenewForwardingRoute(l.link.LUID, l.link.Gateway, ip); err != nil {
					break
				}
			}
			last = time.Now()
		}
		if err != nil {
			logError("forwarding route check failed: %v", err)
			stopListeners()
			sendMessage(TunFailedMessage, nil)
		}
		configMu.Unlock()
		if err != nil {
			return
		}
	}
}
func endWindowsRoutes() error {
	leaseMu.Lock()
	defer leaseMu.Unlock()
	l := activeLease
	if l == nil {
		return nil
	}
	activeLease = nil
	close(l.stop)
	defer l.lock.Close()
	capture.TunCapture.Store(nil)
	tun.ProtectForwardingUplink(0)
	dialer.Forwarding.Store(nil)
	return recoverRoutes(l.path, windowsRoutes{})
}
