package ping

import (
	"context"
	"errors"
	"os/exec"
	"runtime"
	"strings"
)

// PhysicalInterface reads the main default route, before VPN split/policy routes.
// Android excludes Portal's UID from its VPN; there binding is unnecessary.
// Desktop probes fail closed if the physical route cannot be identified.
func PhysicalInterface(ctx context.Context) (string, error) {
	var command string
	var args []string
	switch runtime.GOOS {
	case "android":
		return "", nil
	case "darwin":
		command = "/sbin/route"
		args = []string{"-n", "get", "default"}
	case "linux":
		command = "ip"
		args = []string{"-o", "route", "show", "table", "main", "default"}
	case "windows":
		command = "powershell.exe"
		args = []string{"-NoProfile", "-Command", "Get-NetRoute -DestinationPrefix '0.0.0.0/0' | Sort-Object RouteMetric | ForEach-Object { Get-NetAdapter -InterfaceIndex $_.InterfaceIndex } | Where-Object HardwareInterface | Select-Object -First 1 -ExpandProperty Name"}
	default:
		return "", errors.New("no physical route lookup for this platform")
	}
	output, err := exec.CommandContext(ctx, command, args...).Output()
	if err != nil {
		return "", err
	}
	if runtime.GOOS == "windows" {
		if name := strings.TrimSpace(string(output)); name != "" {
			return name, nil
		}
	}
	fields := strings.Fields(string(output))
	for i, field := range fields {
		if (field == "interface:" || field == "dev") && i+1 < len(fields) {
			name := fields[i+1]
			if strings.HasPrefix(name, "tun") || strings.HasPrefix(name, "utun") || strings.HasPrefix(name, "tap") {
				continue
			}
			return name, nil
		}
	}
	return "", errors.New("physical default interface unavailable")
}
