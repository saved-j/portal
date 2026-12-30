package winfw

import "testing"

// A Windows prompt can leave both an allow rule and an overriding TCP
// block. Match the executable, not the display name or a sibling install.
func TestMixedTCPBlock(t *testing.T) {
	const exe = `C:\Program Files\Portal-dev\FlClashCore.exe`
	rule := map[string]any{
		"ApplicationName": `C:\program files\portal-dev\flclashcore.exe`,
		"Enabled":         true, "Action": int32(0), "Direction": int32(1),
		"Protocol": int32(6), "Profiles": int32(6), "ServiceName": "",
		"LocalPorts": "*", "RemotePorts": "*", "LocalAddresses": "*",
		"RemoteAddresses": "*", "InterfaceTypes": "All", "Interfaces": nil,
	}
	get := func(k string) any { return rule[k] }
	if !blocksMixedTCP(get, exe, 6) {
		t.Fatal("an app-wide inbound TCP deny leaves Mixed with working DNS but no TCP")
	}
	for key, value := range map[string]any{
		"ApplicationName": `C:\Program Files\Portal\FlClashCore.exe`,
		"Enabled":         false, "Action": int32(1), "Direction": int32(2),
		"Protocol": int32(17), "Profiles": int32(1), "ServiceName": "other",
		"LocalPorts": "443", "RemotePorts": "53", "LocalAddresses": "10.0.0.1",
		"RemoteAddresses": "LocalSubnet", "InterfaceTypes": "Wireless", "Interfaces": []string{"Wi-Fi"},
	} {
		old := rule[key]
		rule[key] = value
		if blocksMixedTCP(get, exe, 6) {
			t.Errorf("unrelated rule matched: %s=%v", key, value)
		}
		rule[key] = old
	}
}
