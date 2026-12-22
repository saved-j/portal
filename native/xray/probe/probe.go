package probe

import (
	"context"
	"encoding/json"
	"errors"
	"net"
	"net/url"
	"time"

	xnet "github.com/xtls/xray-core/common/net"
	"github.com/xtls/xray-core/transport/internet"
	"portal/xray/ping"
)

// Packaging checks this marker so a core without the request handler cannot ship.
const Capability = "portal-xray-ping-v2"

// Measure handles alternative requests only. Both the manual sweep and burst
// observatory supply their unchanged native measurement as the last fallback.
// httping is Xray's burst HTTP client, with its own tagged outbound and no redirects.
func Measure(ctx context.Context, request, tag string, timeout time.Duration, httping, native func(context.Context, string) (time.Duration, error)) (time.Duration, error) {
	u, err := url.Parse(request)
	if err != nil || u.Scheme != "portal-ping" {
		return 0, errors.New(Capability + ": invalid Portal probe request")
	}
	target := u.Query().Get("url")
	return ping.FirstAnswer(ctx, u.Host, timeout, func(ctx context.Context, algorithm string) (time.Duration, error) {
		if algorithm == "normal" {
			plain, err := plainHTTP(target)
			if err != nil {
				return 0, err
			}
			return httping(ctx, plain)
		}
		// A missing/invalid direct endpoint only fails Beautiful. It must not
		// prevent Normal or native HTTPing from trying the actual outbound.
		endpoints := map[string]string{}
		if err := json.Unmarshal([]byte(u.Query().Get("endpoints")), &endpoints); err != nil {
			return 0, err
		}
		iface, err := ping.PhysicalInterface(ctx)
		if err != nil {
			return 0, err
		}
		direct := func(ctx context.Context, network, address string) (net.Conn, error) {
			dest, err := xnet.ParseDestination(network + ":" + address)
			if err != nil {
				return nil, err
			}
			return internet.DialSystem(ctx, dest, &internet.SocketConfig{Interface: iface})
		}
		echo := func(ctx context.Context, host string) (time.Duration, error) {
			return ping.SystemEcho(ctx, host, iface)
		}
		return ping.Beautiful(ctx, endpoints[tag], direct, echo)
	}, func(ctx context.Context) (time.Duration, error) { return native(ctx, target) })
}

// Normal checks a real HTTP response through the same core outbound, omitting
// only the test site's TLS. Keep explicit custom ports and the full path/query.
func plainHTTP(target string) (string, error) {
	u, err := url.Parse(target)
	if err != nil || u.Hostname() == "" || (u.Scheme != "http" && u.Scheme != "https") {
		return "", errors.New("invalid HTTP probe URL")
	}
	if u.Scheme == "https" && u.Port() == "443" {
		u.Host = net.JoinHostPort(u.Hostname(), "80")
	}
	u.Scheme = "http"
	return u.String(), nil
}
