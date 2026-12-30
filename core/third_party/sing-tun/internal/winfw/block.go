// Copyright (c) 2018 Samuel Melrose
// SPDX-License-Identifier: MIT
// Constants from github.com/iamacarpet/go-win64api/firewall.go.

package winfw

import "strings"

// Firewall related API constants.
const (
	NET_FW_IP_PROTOCOL_TCP    = 6
	NET_FW_IP_PROTOCOL_UDP    = 17
	NET_FW_IP_PROTOCOL_ICMPv4 = 1
	NET_FW_IP_PROTOCOL_ICMPv6 = 58
	NET_FW_IP_PROTOCOL_ANY    = 256

	NET_FW_RULE_DIR_IN  = 1
	NET_FW_RULE_DIR_OUT = 2

	NET_FW_ACTION_BLOCK = 0
	NET_FW_ACTION_ALLOW = 1

	// NET_FW_PROFILE2_CURRENT is not real API constant, just helper used in FW functions.
	// It can mean one profile or multiple (even all) profiles. It depends on which profiles
	// are currently in use. Every active interface can have it's own profile. F.e.: Public for Wifi,
	// Domain for VPN, and Private for LAN. All at the same time.
	NET_FW_PROFILE2_CURRENT = 0
	NET_FW_PROFILE2_DOMAIN  = 1
	NET_FW_PROFILE2_PRIVATE = 2
	NET_FW_PROFILE2_PUBLIC  = 4
	NET_FW_PROFILE2_ALL     = 2147483647
)

// Mixed uses a native TCP listener for packets reinjected via the TUN.
// A Windows Firewall prompt denial takes precedence over sing-tun's allow
// rule. Only recognize an enabled, application-wide inbound TCP block;
// don't infer that a scoped policy for some other service or NIC applies.
func blocksMixedTCP(get func(string) any, exe string, profiles int32) bool {
	app, _ := get("ApplicationName").(string)
	if app == "" || !strings.EqualFold(app, exe) {
		return false
	}
	mask, _ := get("Profiles").(int32)
	return mask&profiles != 0 && get("Enabled") == true &&
		get("Action") == int32(NET_FW_ACTION_BLOCK) && get("Direction") == int32(NET_FW_RULE_DIR_IN) &&
		get("Protocol") == int32(NET_FW_IP_PROTOCOL_TCP) && get("ServiceName") == "" &&
		get("LocalPorts") == "*" && get("RemotePorts") == "*" &&
		get("LocalAddresses") == "*" && get("RemoteAddresses") == "*" &&
		get("InterfaceTypes") == "All" && get("Interfaces") == nil
}
