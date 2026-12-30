package dialer

import (
	"context"
	"encoding/binary"
	"fmt"
	"net"
	"net/netip"
	"syscall"
	"unsafe"

	"github.com/metacubex/mihomo/component/iface"
	"github.com/metacubex/mihomo/log"
)

const (
	IP_UNICAST_IF   = 31
	IPV6_UNICAST_IF = 31
)

func bind4(handle syscall.Handle, ifaceIdx int) error {
	var bytes [4]byte
	binary.BigEndian.PutUint32(bytes[:], uint32(ifaceIdx))
	idx := *(*uint32)(unsafe.Pointer(&bytes[0]))
	err := syscall.SetsockoptInt(handle, syscall.IPPROTO_IP, IP_UNICAST_IF, int(idx))
	if err != nil {
		err = fmt.Errorf("bind4: %w", err)
	}
	return err
}

func bind6(handle syscall.Handle, ifaceIdx int) error {
	err := syscall.SetsockoptInt(handle, syscall.IPPROTO_IPV6, IPV6_UNICAST_IF, ifaceIdx)
	if err != nil {
		err = fmt.Errorf("bind6: %w", err)
	}
	return err
}

func bindControl(ifaceName string, ifaceIdx int, rAddrPort netip.AddrPort) controlFn {
	return func(ctx context.Context, network, address string, c syscall.RawConn) (err error) {
		addrPort, _ := netip.ParseAddrPort(address)
		if !windowsShouldBind(addrPort.Addr(), rAddrPort.Addr()) {
			return
		}

		var innerErr error
		err = c.Control(func(fd uintptr) {
			handle := syscall.Handle(fd)
			bind6err := bind6(handle, ifaceIdx)
			bind4err := bind4(handle, ifaceIdx)
			lease := Forwarding.Load()
			if traceTun || lease != nil {
				idx, getErr := syscall.GetsockoptInt(handle, syscall.IPPROTO_IP, IP_UNICAST_IF)
				if lease != nil && (getErr != nil || idx != lease.Index || ifaceIdx != lease.Index) {
					innerErr = errUnprotected
					return
				}
				if traceTun {
					log.Infoln("[tun-dial] control=%s address=%s dst=%s iface=%q index=%d bind4=%v bind6=%v get4=%d err=%v", network, address, rAddrPort, ifaceName, ifaceIdx, bind4err, bind6err, uint32(idx), getErr)
				}
			}
			innerErr = windowsBindError(network, addrPort.Addr(), rAddrPort.Addr(), bind4err, bind6err)
		})

		if innerErr != nil {
			err = innerErr
		}

		return
	}
}

func bindIfaceToDialer(ifaceName string, dialer *net.Dialer, _ string, destination netip.Addr) error {
	ifaceObj, err := iface.ResolveInterface(ifaceName)
	if err != nil {
		return err
	}

	addControlToDialer(dialer, bindControl(ifaceName, ifaceObj.Index, netip.AddrPortFrom(destination, 0)))
	return nil
}

func bindIfaceToListenConfig(ifaceName string, lc *net.ListenConfig, _, address string, rAddrPort netip.AddrPort) (string, error) {
	ifaceObj, err := iface.ResolveInterface(ifaceName)
	if err != nil {
		return "", err
	}

	addControlToListenConfig(lc, bindControl(ifaceName, ifaceObj.Index, rAddrPort))
	return address, nil
}

func ParseNetwork(network string, addr netip.Addr) string {
	return network
}
