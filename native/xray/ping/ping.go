// Package ping implements the measurement contract for Portal's alternative Xray probes.
package ping

import (
	"context"
	"errors"
	"fmt"
	"net"
	"net/url"
	"os"
	"os/exec"
	"regexp"
	"runtime"
	"strconv"
	"strings"
	"time"
)

type Dial func(context.Context, string, string) (net.Conn, error)
type Echo func(context.Context, string) (time.Duration, error)

// Measure implements only the two alternative probes. No TLS or HTTP payload is sent.
func Measure(ctx context.Context, algorithm, endpoint, target string, direct, tunnel Dial, echo Echo) (time.Duration, error) {
	switch algorithm {
	case "beautiful":
		host, _, err := net.SplitHostPort(endpoint)
		if err != nil {
			return 0, err
		}
		type result struct {
			elapsed time.Duration
			err     error
		}
		answers := make(chan result, 2)
		go func() { d, e := connect(ctx, direct, endpoint); answers <- result{d, e} }()
		go func() { d, e := echo(ctx, host); answers <- result{d, e} }()
		a, b := <-answers, <-answers
		if a.err == nil && a.elapsed > 0 && b.err == nil && b.elapsed > 0 {
			return (a.elapsed + b.elapsed) / 2, nil
		}
		if a.err == nil && a.elapsed > 0 {
			return a.elapsed, nil
		}
		if b.err == nil && b.elapsed > 0 {
			return b.elapsed, nil
		}
		return 0, errors.Join(a.err, b.err)
	case "normal":
		u, err := url.Parse(target)
		if err != nil || u.Hostname() == "" {
			return 0, fmt.Errorf("invalid test URL")
		}
		port := u.Port()
		if port == "" {
			if u.Scheme == "https" {
				port = "443"
			} else {
				port = "80"
			}
		}
		return connect(ctx, tunnel, net.JoinHostPort(u.Hostname(), port))
	default:
		return 0, fmt.Errorf("unknown ping algorithm %q", algorithm)
	}
}

func connect(ctx context.Context, dial Dial, address string) (time.Duration, error) {
	start := time.Now()
	conn, err := dial(ctx, "tcp", address)
	if err != nil {
		return 0, err
	}
	defer conn.Close()

	return time.Since(start), nil
}

var echoTime = regexp.MustCompile(`(?i)time[=<]\s*([0-9]+(?:[.,][0-9]+)?)\s*ms`)

func ParseEcho(output string) (time.Duration, error) {
	match := echoTime.FindStringSubmatch(output)
	if match == nil {
		return 0, errors.New("no ICMP echo reply")
	}
	ms, err := strconv.ParseFloat(strings.ReplaceAll(match[1], ",", "."), 64)
	return time.Duration(ms * float64(time.Millisecond)), err
}

// SystemEcho uses the OS ping utility, with no shell. On Android the app UID is
// excluded from its own VPN. Desktop callers bind it to the physical interface.
func SystemEcho(ctx context.Context, host, iface string) (time.Duration, error) {
	if host == "" || strings.HasPrefix(host, "-") || strings.ContainsAny(host, " \t\r\n") {
		return 0, errors.New("invalid echo host")
	}
	command, args := "ping", []string{"-n", "-c", "1"}
	switch runtime.GOOS {
	case "android":
		command = "/system/bin/ping"
	case "darwin":
		command = "/sbin/ping"
		if ip := net.ParseIP(host); ip != nil && ip.To4() == nil {
			command = "/sbin/ping6"
		}
		if iface != "" {
			if command == "/sbin/ping6" {
				args = append(args, "-I", iface)
			} else {
				args = append(args, "-b", iface)
			}
		}
	case "windows":
		// Windows ping cannot bind an IPv4 echo to an interface. Never let an
		// unbound echo enter the VPN and masquerade as the direct measurement;
		// beautiful can still use its interface-bound TCP result.
		return 0, errors.New("interface-bound ICMP is unavailable on Windows")
	}
	if iface != "" && (runtime.GOOS == "linux" || runtime.GOOS == "android") {
		args = append(args, "-I", iface)
	}
	cmd := exec.CommandContext(ctx, command, append(args, host)...)
	cmd.Env = append(os.Environ(), "LC_ALL=C")
	output, err := cmd.Output()
	if err != nil {
		return 0, err
	}
	return ParseEcho(string(output))
}
