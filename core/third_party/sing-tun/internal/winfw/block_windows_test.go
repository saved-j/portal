package winfw

import (
	"os"
	"runtime"
	"testing"
)

// The listener can start on a thread where COM is already initialized.
// A second CoInitializeEx then returns S_FALSE, which is still success.
func TestMixedTCPPolicyInitializedThread(t *testing.T) {
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	u, policy, err := firewallAPIInit()
	if err != nil {
		t.Skipf("no Windows Firewall COM API: %v", err)
	}
	defer firewallAPIRelease(u, policy)
	exe, err := os.Executable()
	if err != nil {
		t.Fatal(err)
	}
	if _, err = MixedTCPBlocked(exe); err != nil {
		t.Fatal(err)
	}
}

// Read-only live check; run with two installed copies of the same program,
// only one of which has a Windows Firewall prompt denial.
func TestInstalledMixedTCPPolicy(t *testing.T) {
	blocked, allowed := os.Getenv("PORTAL_TEST_BLOCKED_EXE"), os.Getenv("PORTAL_TEST_ALLOWED_EXE")
	if blocked == "" || allowed == "" {
		t.Skip("set PORTAL_TEST_BLOCKED_EXE and PORTAL_TEST_ALLOWED_EXE")
	}
	for path, want := range map[string]bool{blocked: true, allowed: false} {
		got, err := MixedTCPBlocked(path)
		if err != nil || got != want {
			t.Errorf("%q block=%t error=%v; want %t", path, got, err, want)
		}
	}
}
