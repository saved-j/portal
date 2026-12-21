//go:build darwin || windows

package core

import (
	"net"
	"net/netip"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/metacubex/mihomo/component/process"
)

// A same-process socket pair passes even on macOS versions where pcblist_n
// hides other applications. Hold a real client's request open during lookup.
func TestDesktopProxyClientProcess(t *testing.T) {
	listener, err := net.ListenTCP("tcp4", &net.TCPAddr{IP: net.IPv4(127, 0, 0, 1)})
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()
	client := exec.Command("curl", "-q", "--noproxy", "*", "--max-time", "5", "http://"+listener.Addr().String())
	if err := client.Start(); err != nil {
		t.Fatal(err)
	}
	defer client.Wait()
	listener.SetDeadline(time.Now().Add(5 * time.Second))
	conn, err := listener.AcceptTCP()
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close()
	src := conn.RemoteAddr().(*net.TCPAddr).AddrPort()
	_, path, err := process.FindProcessName(process.TCP, src.Addr().Unmap(), int(src.Port()))
	if err != nil || !strings.EqualFold(filepath.Base(path), filepath.Base(client.Path)) {
		t.Fatalf("socket owner of %s = %q, %v, want %s", src, path, err, client.Path)
	}
}

func TestDesktopWildcardUDPProcess(t *testing.T) {
	socket, err := net.ListenUDP("udp4", &net.UDPAddr{IP: net.IPv4zero})
	if err != nil {
		t.Fatal(err)
	}
	defer socket.Close()
	port := socket.LocalAddr().(*net.UDPAddr).Port
	_, path, err := process.FindProcessName(process.UDP, netip.MustParseAddr("127.0.0.1"), port)
	if err != nil || !strings.EqualFold(filepath.Base(path), filepath.Base(os.Args[0])) {
		t.Fatalf("UDP socket owner on port %d = %q, %v", port, path, err)
	}
}
