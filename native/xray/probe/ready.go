package probe

import (
	"context"
	"errors"
	"net"
	"sync"
	"time"

	"github.com/xtls/xray-core/app/proxyman"
	"github.com/xtls/xray-core/common/buf"
	xnet "github.com/xtls/xray-core/common/net"
	"github.com/xtls/xray-core/common/session"
	"github.com/xtls/xray-core/features/outbound"
	"github.com/xtls/xray-core/transport"
)

// The reader becomes usable after the outbound has connected and flushed its
// protocol header. Unlike core.Dial, this waits for network work. No test-host
// TLS or HTTP payload is sent. Protocols without a CONNECT acknowledgement
// expose outbound readiness, not proof of the remote host accepting TCP.
type readyReader struct {
	ctx   context.Context
	ready chan struct{}
	once  sync.Once
}

func (r *readyReader) ReadMultiBufferTimeout(time.Duration) (buf.MultiBuffer, error) {
	// Ask the outbound to flush its connection header without waiting for payload.
	return nil, buf.ErrReadTimeout
}
func (r *readyReader) ReadMultiBuffer() (buf.MultiBuffer, error) {
	r.once.Do(func() { close(r.ready) })
	<-r.ctx.Done()
	return nil, r.ctx.Err()
}
func (r *readyReader) Interrupt() {}

type discardWriter struct{}

func (discardWriter) WriteMultiBuffer(b buf.MultiBuffer) error { buf.ReleaseMulti(b); return nil }

func dialReady(ctx context.Context, manager outbound.Manager, tag string, dest xnet.Destination) (net.Conn, error) {
	handler := manager.GetHandler(tag)
	if handler == nil {
		return nil, errors.New("unknown outbound tag")
	}
	// A mux stream may consume its input before a physical connection exists.
	if sender := handler.SenderSettings(); sender != nil {
		config, err := sender.GetInstance()
		if err != nil {
			return nil, err
		}
		if config, ok := config.(*proxyman.SenderConfig); ok && config.MultiplexSettings != nil && config.MultiplexSettings.Enabled {
			return nil, errors.New("multiplexed TCP probe is unsupported")
		}
	}
	ctx, cancel := context.WithCancel(ctx)
	ctx = session.ContextWithOutbounds(ctx, []*session.Outbound{{Target: dest, Tag: tag}})
	ctx = session.ContextWithContent(ctx, &session.Content{SkipDNSResolve: true})
	r := &readyReader{ctx: ctx, ready: make(chan struct{})}
	done := make(chan struct{})
	go func() { defer close(done); handler.Dispatch(ctx, &transport.Link{Reader: r, Writer: discardWriter{}}) }()
	select {
	case <-r.ready:
		// The measurement only needs Close; no payload can be written accidentally.
		return &readyConn{cancel: cancel}, nil
	case <-done:
		cancel()
		return nil, errors.New("outbound failed before TCP became ready")
	case <-ctx.Done():
		cancel()
		return nil, ctx.Err()
	}
}

type readyConn struct{ cancel context.CancelFunc }

func (c *readyConn) Close() error                   { c.cancel(); return nil }
func (*readyConn) Read([]byte) (int, error)         { return 0, errors.New("probe connection") }
func (*readyConn) Write([]byte) (int, error)        { return 0, errors.New("probe connection") }
func (*readyConn) LocalAddr() net.Addr              { return nil }
func (*readyConn) RemoteAddr() net.Addr             { return nil }
func (*readyConn) SetDeadline(time.Time) error      { return nil }
func (*readyConn) SetReadDeadline(time.Time) error  { return nil }
func (*readyConn) SetWriteDeadline(time.Time) error { return nil }
