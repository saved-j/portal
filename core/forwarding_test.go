package core

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/netip"
	"os"
	"path/filepath"
	"testing"

	"github.com/metacubex/mihomo/config"
	"github.com/metacubex/mihomo/constant"
	LC "github.com/metacubex/mihomo/listener/config"
)

func TestForwardingChoice(t *testing.T) {
	wan := forwardingLink{Alias: "WAN", Index: 13, Gateway: netip.MustParseAddr("192.168.2.1"), Source: netip.MustParseAddr("192.168.2.2")}
	if _, err := authorizeForwarding(wan, false); err == nil || err.Error() != "PORTAL_FORWARDING_CONSENT:WAN" {
		t.Fatalf("unapproved: %v", err)
	}
	if ok, err := authorizeForwarding(wan, true); !ok || err != nil {
		t.Fatalf("approved: %v", err)
	}
	if ok, err := authorizeForwarding(forwardingLink{}, false); ok || err != nil {
		t.Fatalf("ordinary uplink: %v", err)
	}
	wan.Gateway = netip.Addr{}
	if ok, err := authorizeForwarding(wan, true); ok || err == nil {
		t.Fatal("ICS LAN with no usable gateway")
	}
}

func TestForwardingPlan(t *testing.T) {
	lookup := func(_ context.Context, network, host string) ([]netip.Addr, error) {
		if host != "dns.test" || network != "ip4" {
			t.Fatalf("unexpected lookup %s %s", network, host)
		}
		return []netip.Addr{netip.MustParseAddr("9.9.9.9")}, nil
	}
	got, err := forwardingPlan(context.Background(), []string{"203.0.113.1:443", "203.0.113.1:80", "https://dns.test/dns-query", "https://dns.test:443/dns-query", "127.0.0.1:3333", "192.168.2.1:53"}, lookup)
	if err != nil || fmt.Sprint(got) != "[9.9.9.9 203.0.113.1]" {
		t.Fatalf("plan %v %v", got, err)
	}
	for _, ep := range []string{"[2001:db8::1]:443", "0.0.0.0:1", "198.18.0.2:53", "224.0.0.1:53"} {
		if _, err := forwardingPlan(context.Background(), []string{ep}, lookup); err == nil {
			t.Errorf("accepted %s", ep)
		}
	}
}

type fakeRoutes struct {
	status        map[netip.Addr]bypassState
	fail, altered netip.Addr
}

func (r fakeRoutes) state(_ forwardingLink, ip netip.Addr) (bypassState, error) {
	return r.status[ip], nil
}
func (r fakeRoutes) add(_ forwardingLink, ip netip.Addr) error {
	if ip == r.fail {
		return errors.New("test create failed")
	}
	r.status[ip] = routeOwned
	return nil
}
func (r fakeRoutes) remove(_ forwardingLink, ip netip.Addr) error {
	if ip == r.altered {
		return errors.New("test delete failed")
	}
	delete(r.status, ip)
	return nil
}
func TestForwardingRollback(t *testing.T) {
	link := forwardingLink{Alias: "WAN", Index: 13, Gateway: netip.MustParseAddr("192.168.2.1"), Source: netip.MustParseAddr("192.168.2.2")}
	a, b, c := netip.MustParseAddr("1.1.1.1"), netip.MustParseAddr("8.8.8.8"), netip.MustParseAddr("9.9.9.9")
	path := filepath.Join(t.TempDir(), "routes.json")
	table := fakeRoutes{status: map[netip.Addr]bypassState{a: routeExisting}, fail: c}
	if err := installRoutes(path, table, link, []netip.Addr{a, b, c}); err == nil || len(table.status) != 1 || table.status[a] != routeExisting {
		t.Fatalf("partial apply: %v %v", err, table.status)
	}
	table.fail = netip.Addr{}
	if err := installRoutes(path, table, link, []netip.Addr{a, b, c}); err != nil {
		t.Fatal(err)
	}
	// Restart with no in-memory state, a replaced route and one failing delete.
	table.status[c] = routeExisting
	table.altered = b
	if err := recoverRoutes(path, table); err == nil {
		t.Fatal("lost cleanup failure")
	}
	table.altered = netip.Addr{}
	if err := recoverRoutes(path, table); err != nil || len(table.status) != 2 || table.status[a] != routeExisting || table.status[c] != routeExisting {
		t.Fatalf("recovery: %v %v", err, table.status)
	}
	if _, err := os.Stat(path); !os.IsNotExist(err) {
		t.Fatal("stale journal")
	}
	if err := recoverRoutes(path, table); err != nil {
		t.Fatal(err)
	}
}

func TestForwardingConsentBoundToProbe(t *testing.T) {
	link := forwardingLink{Alias: "WAN", Index: 13, LUID: 13, Gateway: netip.MustParseAddr("192.168.2.1"), Source: netip.MustParseAddr("192.168.2.2")}
	var gate forwardingGate
	if gate.accept(link, "disable", "") {
		t.Fatal("accepted unsolicited disable")
	}
	token := gate.prompt(link)
	other := link
	other.LUID++
	if gate.accept(other, "disable", token) || gate.accept(link, "disable", token) {
		t.Fatal("stale probe")
	}
	token = gate.prompt(link)
	if !gate.accept(link, "disable", token) || gate.accept(link, "disable", token) {
		t.Fatal("one-shot disable")
	}
	if gate.accept(link, "other", gate.prompt(link)) {
		t.Fatal("unknown action")
	}
}

func TestForwardingRPC(t *testing.T) {
	data := handleMethodCall(&MethodCall{Method: "prepareTun", Arguments: []byte(`{"choice":"disable","nonce":"not-from-this-session"}`)})
	var res MethodResponse
	if err := json.Unmarshal(data, &res); err != nil || res.Error == nil || res.Error.Code != "invalid_consent" {
		t.Fatalf("unsolicited disable: %s %v", data, err)
	}
}

func TestForwardingStartupFailureRollsBack(t *testing.T) {
	runningApplies(t)
	oldBefore, oldAfter, oldRelease, oldOpen, oldListening := beforeTun, afterTun, releaseForwarding, openTun, tunListening
	defer func() {
		beforeTun, afterTun, releaseForwarding, openTun, tunListening = oldBefore, oldAfter, oldRelease, oldOpen, oldListening
	}()
	var order []string
	beforeTun = func(*config.Config) error { order = append(order, "plan"); return nil }
	openTun = func(conf LC.Tun, _ constant.Tunnel) { order = append(order, fmt.Sprint(conf.Enable)) }
	tunListening = func() bool { return true }
	afterTun = func() error { order = append(order, "verify"); return errors.New("goes to TUN") }
	releaseForwarding = func() error { order = append(order, "rollback"); return nil }
	updateListeners(parsedConfig(t, func(raw *config.RawConfig) { raw.Tun.Enable = true }))
	if fmt.Sprint(order) != "[plan true verify false rollback]" {
		t.Fatal(order)
	}
}

func TestForwardingRequiresActualTun(t *testing.T) {
	runningApplies(t)
	old := tunListening
	defer func() { tunListening = old }()
	tunListening = func() bool { return false }
	prev := currentConfig
	defer func() { currentConfig = prev; requirePreparedTun = false }()
	requirePreparedTun = true
	currentConfig = parsedConfig(t, func(*config.RawConfig) {})
	if !handleGetTunFailed() {
		t.Fatal("a prepared Windows connection cannot fall back to proxy-only")
	}
}
