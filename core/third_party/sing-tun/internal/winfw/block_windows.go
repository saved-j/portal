package winfw

import (
	"errors"
	"runtime"

	"github.com/go-ole/go-ole"
	"github.com/go-ole/go-ole/oleutil"
)

// MixedTCPBlocked checks the current application's inbound rules without
// changing Windows Firewall. Run once per listener, never on a dial path.
func MixedTCPBlocked(exe string) (bool, error) {
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	u, policy, err := firewallAPIInit()
	if err != nil {
		return false, err
	}
	defer firewallAPIRelease(u, policy)
	current, err := policy.GetProperty("CurrentProfileTypes")
	if err != nil {
		return false, err
	}
	defer current.Clear()
	profiles, _ := current.Value().(int32)
	for _, profile := range []int32{NET_FW_PROFILE2_DOMAIN, NET_FW_PROFILE2_PRIVATE, NET_FW_PROFILE2_PUBLIC} {
		if profiles&profile == 0 {
			continue
		}
		enabled, err := policy.GetProperty("FirewallEnabled", profile)
		if err != nil {
			return false, err
		}
		if enabled.Value() != true {
			profiles &^= profile
		}
		enabled.Clear()
	}
	if profiles == 0 {
		return false, nil
	}
	rules, err := policy.GetProperty("Rules")
	if err != nil {
		return false, err
	}
	defer rules.Clear()
	found := errors.New("matched TCP block")
	err = oleutil.ForEach(rules.ToIDispatch(), func(v *ole.VARIANT) error {
		defer v.Clear()
		rule := v.ToIDispatch()
		if rule == nil {
			return nil
		}
		get := func(key string) any {
			value, err := rule.GetProperty(key)
			if err != nil {
				return err
			}
			defer value.Clear()
			if key == "Interfaces" && value.VT != ole.VT_EMPTY && value.VT != ole.VT_NULL {
				return true // an interface-scoped rule, not a blanket denial
			}
			return value.Value()
		}
		if blocksMixedTCP(get, exe, profiles) {
			return found
		}
		return nil
	})
	if err == found {
		return true, nil
	}
	return false, err
}
