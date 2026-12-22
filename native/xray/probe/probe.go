package probe

import (
	"context"
	"encoding/json"
	"errors"
	"net"
	"net/url"
	"time"

	xnet "github.com/xtls/xray-core/common/net"
	"github.com/xtls/xray-core/features/outbound"
	"github.com/xtls/xray-core/transport/internet"
	"portal/xray/ping"
)

// Measure handles alternative requests only. Both the manual sweep and burst
// observatory supply their unchanged native measurement as the last fallback.
func Measure(ctx context.Context, manager outbound.Manager, request, tag string, timeout time.Duration, native func(context.Context, string) (time.Duration, error)) (time.Duration, error) {
	u, err := url.Parse(request)
	if err != nil || u.Scheme != "portal-ping" {
		return 0, errors.New("invalid Portal probe request")
	}
	endpoints := map[string]string{}
	if raw := u.Query().Get("endpoints"); raw != "" {
		if err := json.Unmarshal([]byte(raw), &endpoints); err != nil {
			return 0, err
		}
	}
	aliases := map[string]string{}
	if raw := u.Query().Get("tags"); raw != "" {
		if err := json.Unmarshal([]byte(raw), &aliases); err != nil {
			return 0, err
		}
	}
	probeTag := tag
	if alias := aliases[tag]; alias != "" {
		probeTag = alias
	}
	target := u.Query().Get("url")
	return ping.FirstAnswer(ctx, u.Host, timeout, func(ctx context.Context, algorithm string) (time.Duration, error) {
		iface := ""
		if algorithm == "beautiful" {
			iface, err = ping.PhysicalInterface(ctx)
			if err != nil {
				return 0, err
			}
		}
		direct := func(ctx context.Context, network, address string) (net.Conn, error) {
			dest, err := xnet.ParseDestination(network + ":" + address)
			if err != nil {
				return nil, err
			}
			return internet.DialSystem(ctx, dest, &internet.SocketConfig{Interface: iface})
		}
		tunnel := func(ctx context.Context, network, address string) (net.Conn, error) {
			dest, err := xnet.ParseDestination(network + ":" + address)
			if err != nil {
				return nil, err
			}
			return dialReady(ctx, manager, probeTag, dest)
		}
		echo := func(ctx context.Context, host string) (time.Duration, error) {
			return ping.SystemEcho(ctx, host, iface)
		}
		return ping.Measure(ctx, algorithm, endpoints[tag], target, direct, tunnel, echo)
	}, func(ctx context.Context) (time.Duration, error) { return native(ctx, target) })
}
