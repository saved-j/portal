package process

import (
	"encoding/binary"
	"net/netip"
	"strconv"
	"strings"
	"sync/atomic"
	"syscall"
	"unsafe"

	"golang.org/x/sys/unix"
)

const (
	procpidpathinfo     = 0xb
	procpidpathinfosize = 1024
	proccallnumpidinfo  = 0x2
)

var darwinMajor = func() int64 {
	value, _ := syscall.Sysctl("kern.osrelease")
	major, _, _ := strings.Cut(value, ".")
	n, _ := strconv.ParseInt(major, 10, 64)
	return n
}()

func findProcessName(network string, ip netip.Addr, port int) (uint32, string, error) {
	var spath string
	switch network {
	case TCP:
		spath = "net.inet.tcp.pcblist_n"
	case UDP:
		spath = "net.inet.udp.pcblist_n"
	default:
		return 0, "", ErrInvalidNetwork
	}

	if darwinMajor >= 27 {
		pid := socketPID(network, ip, uint16(port))
		if pid == 0 {
			return 0, "", ErrNotFound
		}
		path, err := getExecPathFromPID(pid)
		return 0, path, err
	}
	value, err := unix.SysctlRaw(spath)
	if err != nil {
		return 0, "", err
	}

	buf := value
	isIPv4 := ip.Is4()
	// get_pcblist_n: xinpcb_n + xsocket_n + 2 xsockbuf_n + xsockstat_n,
	// each rounded up to 8 bytes.
	itemSize := 384
	if darwinMajor >= 22 {
		itemSize = 408
	}
	if network == TCP {
		// rup8(sizeof(xtcpcb_n))
		itemSize += 208
	}

	var fallbackUDPProcess string
	// skip the first xinpgen(24 bytes) block
	for i := 24; i+itemSize <= len(buf); i += itemSize {
		// offset of xinpcb_n and xsocket_n
		inp, so := i, i+104

		srcPort := binary.BigEndian.Uint16(buf[inp+18 : inp+20])
		if uint16(port) != srcPort {
			continue
		}

		// xinpcb_n.inp_vflag
		flag := buf[inp+44]

		var (
			srcIP     netip.Addr
			srcIsIPv4 bool
		)
		switch {
		case flag&0x1 > 0 && isIPv4:
			// ipv4
			srcIP, _ = netip.AddrFromSlice(buf[inp+76 : inp+80])
			srcIsIPv4 = true
		case flag&0x2 > 0 && !isIPv4:
			// ipv6
			srcIP, _ = netip.AddrFromSlice(buf[inp+64 : inp+80])
		default:
			continue
		}
		srcIP = srcIP.Unmap()

		if ip == srcIP {
			// xsocket_n.so_last_pid
			pid := readNativeUint32(buf[so+68 : so+72])
			pp, err := getExecPathFromPID(pid)
			return 0, pp, err
		}

		// udp packet connection may be not equal with srcIP
		if network == UDP && srcIP.IsUnspecified() && isIPv4 == srcIsIPv4 {
			fallbackUDPProcess, _ = getExecPathFromPID(readNativeUint32(buf[so+68 : so+72]))
		}
	}

	if network == UDP && fallbackUDPProcess != "" {
		return 0, fallbackUDPProcess, nil
	}

	return 0, "", ErrNotFound
}

func getExecPathFromPID(pid uint32) (string, error) {
	buf := make([]byte, procpidpathinfosize)
	_, _, errno := syscall.Syscall6(
		syscall.SYS_PROC_INFO,
		proccallnumpidinfo,
		uintptr(pid),
		procpidpathinfo,
		0,
		uintptr(unsafe.Pointer(&buf[0])),
		procpidpathinfosize)
	if errno != 0 {
		return "", errno
	}

	return unix.ByteSliceToString(buf), nil
}

func readNativeUint32(b []byte) uint32 {
	return *(*uint32)(unsafe.Pointer(&b[0]))
}

// Darwin 27 restricts pcblist_n to the caller's own sockets. Use the same
// proc_info API as proc_pidpath to inspect accessible socket descriptors.
// A PID is only a hint for bursts: always recheck the socket before routing.
var lastOwner atomic.Uint32

func socketPID(network string, ip netip.Addr, port uint16) uint32 {
	proto := uint32(unix.IPPROTO_TCP)
	if network == UDP {
		proto = unix.IPPROTO_UDP
	}
	var socket [792]byte // struct socket_fdinfo, <sys/proc_info.h>
	fds := make([]byte, 8192)
	owns := func(pid uint32) bool {
		fds = procList(proccallnumpidinfo, pid, 1, fds) // PROC_PIDLISTFDS
		for entries := fds; len(entries) >= 8; entries = entries[8:] {
			fd, kind := readNativeUint32(entries), readNativeUint32(entries[4:])
			if kind != 2 { // PROX_FDTYPE_SOCKET
				continue
			}
			if procInfo(3, pid, 3, fd, socket[:]) != len(socket) || // PROC_PIDFDSOCKETINFO
				readNativeUint32(socket[180:]) != proto || // soi_protocol
				binary.BigEndian.Uint16(socket[268:]) != port { // insi_lport
				continue
			}
			// insi_laddr is an in6_addr with IPv4 in the last four bytes.
			address := socket[312:328]
			if socket[288]&1 != 0 { // insi_vflag & INI_IPV4
				address = address[12:]
			}
			local, _ := netip.AddrFromSlice(address)
			if local.Unmap() == ip || (network == UDP && local.IsUnspecified() && local.Is4() == ip.Is4()) {
				return true
			}
		}
		return false
	}
	last := lastOwner.Load()
	if last != 0 && owns(last) {
		return last
	}
	pids := procList(1, 1, 0, make([]byte, 8192)) // PROC_ALL_PIDS
	for ; len(pids) >= 4; pids = pids[4:] {
		pid := readNativeUint32(pids)
		if pid != 0 && pid != last && owns(pid) {
			lastOwner.Store(pid)
			return pid
		}
	}
	return 0
}

// Reuse the descriptor buffer across processes, growing it on truncation.
func procList(call, pid, flavor uint32, buf []byte) []byte {
	buf = buf[:cap(buf)]
	for {
		n := procInfo(call, pid, flavor, 0, buf)
		if n < len(buf) {
			return buf[:n]
		}
		buf = make([]byte, len(buf)*2)
	}
}

func procInfo(call, pid, flavor, fd uint32, buf []byte) int {
	n, _, err := syscall.Syscall6(syscall.SYS_PROC_INFO, uintptr(call), uintptr(pid),
		uintptr(flavor), uintptr(fd), uintptr(unsafe.Pointer(&buf[0])), uintptr(len(buf)))
	if err != 0 {
		return 0
	}
	return int(n)
}
