package core

import (
	"context"
	"crypto/rand"
	"encoding/json"
	"errors"
	"net"
	"net/netip"
	"net/url"
	"os"
	"slices"
	"strings"
	"sync"
	"time"

	"github.com/metacubex/mihomo/config"
)

type forwardingLink struct {
	Scope           string
	LUID            uint64
	Alias           string
	Index           int
	Gateway, Source netip.Addr
}

func authorizeForwarding(link forwardingLink, approved bool) (bool, error) {
	if link.Alias == "" {
		return false, nil
	}
	if link.Index <= 0 || !link.Gateway.Is4() || !link.Gateway.IsGlobalUnicast() || !link.Source.Is4() || !link.Source.IsGlobalUnicast() {
		return false, errors.New("no usable IPv4 forwarding gateway")
	}
	if !approved {
		return false, errors.New("PORTAL_FORWARDING_CONSENT:" + link.Alias)
	}
	return true, nil
}

// Only public proxy and resolver destinations get host routes. In particular,
// never turn an arbitrary DIRECT request into a system-wide exception.
func forwardingPlan(ctx context.Context, endpoints []string, lookup func(context.Context, string, string) ([]netip.Addr, error)) ([]netip.Addr, error) {
	seen := make(map[string]bool)
	var hosts []string
	for _, ep := range endpoints {
		if ep == "" {
			continue
		}
		host, _, err := net.SplitHostPort(ep)
		if strings.Contains(ep, "://") {
			u, e := url.Parse(ep)
			if e != nil || u.User != nil {
				return nil, errors.New("invalid resolver URL")
			}
			host, err = u.Hostname(), nil
		}
		if err != nil || host == "" {
			return nil, errors.New("invalid forwarding endpoint")
		}
		if !seen[host] {
			hosts = append(hosts, host)
			seen[host] = true
		}
	}
	if len(hosts) > 512 {
		return nil, errors.New("too many forwarding endpoints")
	}
	// One slow DNS response must not serialize the entire subscription. Bound
	// both outstanding lookups and the total duration using the caller's context.
	addresses := make([][]netip.Addr, len(hosts))
	var work sync.WaitGroup
	for i := range min(8, len(hosts)) {
		work.Go(func() {
			for n := i; n < len(hosts); n += 8 {
				if ctx.Err() != nil {
					return
				}
				ip, err := netip.ParseAddr(hosts[n])
				if err == nil {
					addresses[n] = []netip.Addr{ip}
					continue
				}
				if answers, e := lookup(ctx, "ip4", hosts[n]); e == nil {
					addresses[n] = answers
				}
			}
		})
	}
	work.Wait()
	var ips []netip.Addr
	for _, answers := range addresses {
		if len(answers) == 0 {
			return nil, errors.New("cannot resolve IPv4 forwarding endpoint before TUN")
		}
		for _, ip := range answers {
			ip = ip.Unmap()
			if ip.IsLoopback() || ip.IsPrivate() {
				continue
			}
			if !ip.Is4() || !ip.IsGlobalUnicast() || netip.MustParsePrefix("198.18.0.0/15").Contains(ip) {
				return nil, errors.New("unsafe or IPv6 forwarding endpoint")
			}
			ips = append(ips, ip)
		}
	}
	slices.SortFunc(ips, netip.Addr.Compare)
	ips = slices.Compact(ips)
	if len(ips) > 512 {
		return nil, errors.New("too many forwarding endpoints")
	}
	return ips, nil
}

type bypassState uint8

const (
	routeAbsent bypassState = iota
	routeExisting
	routeOwned
)

type forwardingTable interface {
	state(forwardingLink, netip.Addr) (bypassState, error)
	add(forwardingLink, netip.Addr) error
	remove(forwardingLink, netip.Addr) error
}

type routeJournal struct {
	Link    forwardingLink
	Missing []netip.Addr
}

// Snapshot the inverse operation, never replace a route or flush an interface.
// A conflicting /32 is detected by the unconstrained best-route verification.
func installRoutes(path string, table forwardingTable, link forwardingLink, ips []netip.Addr) error {
	j := routeJournal{Link: link}
	for _, ip := range ips {
		state, err := table.state(link, ip)
		if err != nil {
			return err
		}
		if state == routeAbsent {
			j.Missing = append(j.Missing, ip)
		}
	}
	if len(j.Missing) == 0 {
		return nil
	}
	data, err := json.Marshal(j)
	if err != nil {
		return err
	}
	// Publish a complete, synced write-ahead record before the first OS change.
	tmp := path + ".tmp"
	file, err := os.OpenFile(tmp, os.O_CREATE|os.O_TRUNC|os.O_WRONLY, 0600)
	if err != nil {
		return err
	}
	_, err = file.Write(data)
	err = errors.Join(err, file.Sync(), file.Close())
	if err != nil {
		return err
	}
	if err = os.Rename(tmp, path); err != nil {
		return err
	}
	for i, ip := range j.Missing {
		if err := table.add(link, ip); err != nil {
			j.Missing = j.Missing[:i]
			return errors.Join(err, j.rollback(path, table))
		}
	}
	return nil
}

func recoverRoutes(path string, table forwardingTable) error {
	data, err := os.ReadFile(path)
	if os.IsNotExist(err) {
		return nil
	}
	if err != nil {
		return err
	}
	var j routeJournal
	if err = json.Unmarshal(data, &j); err != nil {
		return err
	}
	if ok, err := authorizeForwarding(j.Link, true); err != nil || !ok || len(j.Missing) > 512 {
		return errors.New("invalid forwarding journal")
	}
	for _, ip := range j.Missing {
		if !ip.Is4() || !ip.IsGlobalUnicast() || ip.IsPrivate() {
			return errors.New("invalid forwarding journal address")
		}
	}
	return j.rollback(path, table)
}

func (j routeJournal) rollback(path string, table forwardingTable) error {
	var result error
	for _, ip := range j.Missing {
		state, err := table.state(j.Link, ip)
		if err == nil && state == routeOwned {
			err = table.remove(j.Link, ip)
		}
		result = errors.Join(result, err)
	}
	if result != nil {
		return result
	} // Keep the journal for a retry.
	return os.Remove(path)
}

// Only prepareTun on this Core's local host connection can issue and consume
// a challenge. No profile key, server address or interface name is an action.
type forwardingGate struct {
	link    forwardingLink
	nonce   string
	expires time.Time
}

func (g *forwardingGate) prompt(link forwardingLink) string {
	*g = forwardingGate{link, rand.Text(), time.Now().Add(5 * time.Minute)}
	return g.nonce
}
func (g *forwardingGate) accept(link forwardingLink, choice, nonce string) bool {
	pending := *g
	*g = forwardingGate{}
	return nonce != "" && nonce == pending.nonce && pending.link == link && time.Now().Before(pending.expires) && (choice == "routes" || choice == "disable")
}

type tunDecision struct {
	Choice string `json:"choice"`
	Nonce  string `json:"nonce"`
}

// All permissions are local IPC state, never parsed from subscription YAML.
var (
	bridgeEndpoints      []string
	requirePreparedTun   bool
	pendingForwarding    forwardingGate
	approvedForwarding   forwardingLink
	detectForwarding     = func() (forwardingLink, error) { return forwardingLink{}, nil }
	disableSharing       = func(forwardingLink) error { return errors.New("elevated Windows Helper required") }
	initializeForwarding = func() error { return nil }
	beforeTun            = func(*config.Config) error { return nil }
	afterTun             = func() error { return nil }
	releaseForwarding    = func() error { return nil }
)

func prepareTun(decision tunDecision) (map[string]string, error) {
	configMu.Lock()
	defer configMu.Unlock()
	invalid := &MethodError{Code: "invalid_consent", Message: "missing, stale or invalid forwarding decision"}
	if !isInit.Load() || isRunning.Load() {
		return nil, invalid
	}
	link, err := detectForwarding()
	if err != nil {
		return nil, err
	}
	ready := map[string]string{"code": "ready"}
	if decision.Choice == "probe" {
		requirePreparedTun = link.Alias == ""
		approvedForwarding = forwardingLink{}
		pendingForwarding = forwardingGate{}
		if link.Alias == "" {
			return ready, nil
		}
		if _, err := authorizeForwarding(link, true); err != nil {
			return nil, err
		}
		return map[string]string{"code": "forwarding_consent", "interface": link.Alias, "scope": link.Scope, "nonce": pendingForwarding.prompt(link)}, nil
	}
	if !pendingForwarding.accept(link, decision.Choice, decision.Nonce) {
		return nil, invalid
	}
	if decision.Choice == "disable" {
		if err := disableSharing(link); err != nil {
			return nil, err
		}
	} else {
		approvedForwarding = link
	}
	requirePreparedTun = true
	return ready, nil
}
