package probe_test

import (
	"context"
	"fmt"
	"io"
	"net"
	"net/url"
	"testing"
	"time"

	"github.com/xtls/xray-core/core"
	"github.com/xtls/xray-core/features/outbound"
	_ "github.com/xtls/xray-core/main/distro/all"
	"portal/xray/probe"
)

// The SOCKS server delays its CONNECT acknowledgement. A local dispatcher pipe
// would report immediately; a native TCP probe must wait for this response.
func TestNormalWaitsForOutboundConnect(t *testing.T) {
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()
	targets := make(chan string, 1)
	go func() {
		conn, err := listener.Accept()
		if err != nil {
			return
		}
		defer conn.Close()
		conn.SetDeadline(time.Now().Add(time.Second))
		head := make([]byte, 2)
		io.ReadFull(conn, head)
		methods := make([]byte, int(head[1]))
		io.ReadFull(conn, methods)
		conn.Write([]byte{5, 0})
		req := make([]byte, 5)
		io.ReadFull(conn, req)
		host := make([]byte, int(req[4]))
		io.ReadFull(conn, host)
		port := make([]byte, 2)
		io.ReadFull(conn, port)
		targets <- fmt.Sprintf("%s:%d", host, int(port[0])*256+int(port[1]))
		time.Sleep(80 * time.Millisecond)
		conn.Write([]byte{5, 0, 0, 1, 127, 0, 0, 1, 0, 80})
		payload := make([]byte, 1)
		if n, _ := conn.Read(payload); n > 0 {
			targets <- "unexpected payload"
		}
	}()
	port := listener.Addr().(*net.TCPAddr).Port
	config := fmt.Sprintf(`{"outbounds":[{"tag":"node","protocol":"socks","settings":{"servers":[{"address":"127.0.0.1","port":%d}]}}]}`, port)
	instance, err := core.StartInstance("json", []byte(config))
	if err != nil {
		t.Fatal(err)
	}
	defer instance.Close()
	ctx, cancel := context.WithTimeout(context.Background(), time.Second)
	defer cancel()
	request := "portal-ping://normal?url=" + url.QueryEscape("http://example.com:8080/")
	elapsed, err := probe.Measure(ctx, instance.GetFeature(outbound.ManagerType()).(outbound.Manager), request, "node", time.Second, func(context.Context, string) (time.Duration, error) {
		t.Error("unexpected native fallback")
		return 0, nil
	})
	if err != nil {
		t.Fatal(err)
	}
	if elapsed < 80*time.Millisecond {
		t.Fatalf("measured local channel: %s", elapsed)
	}
	if target := <-targets; target != "example.com:8080" {
		t.Fatal(target)
	}
}
