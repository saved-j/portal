#!/usr/bin/env python3
"""Stage/build Portal Xray from a local upstream checkout; archives stay read-only."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
ARCHIVE = ROOT / 'pipeline/0.7.84/native'


def replace(path, old, new):
    text = path.read_text()
    if old not in text:
        raise RuntimeError(f'Unsupported Xray source: {path.name}: {old[:70]}')
    path.write_text(text.replace(old, new, 1))


def instrument_measure(path):
    replace(path, '"context"', '''"context"
    "sync/atomic"
    "github.com/xtls/xray-core/app/observatory/burst"
    portalprobe "portal/xray/probe"''')
    replace(path, 'measureMutex    sync.Mutex', '''measureEpoch atomic.Uint64
    measureCancel context.CancelFunc
    measureContext = context.Background()
    measureMutex    sync.Mutex''')
    replace(path, 'if len(tags) == 0 {', 'epoch := measureEpoch.Load()\n if len(tags) == 0 {')
    replace(path, 'measureMutex.Lock()\n\tif measureInstance', '''measureMutex.Lock()
    if epoch != measureEpoch.Load() { measureMutex.Unlock(); return nil, context.Canceled }
    if measureCancel != nil { measureCancel() }
    measureContext, measureCancel = context.WithCancel(context.Background())
    sweepContext := measureContext
    if measureInstance''')
    replace(path, 'rows[index] = probeTag(inst, tag, url, timeoutMs)', 'rows[index] = probeTag(sweepContext, inst, tag, url, timeoutMs)')
    replace(path, 'func probeTag(inst *core.Instance,', 'func probeTag(parent context.Context, inst *core.Instance,')
    replace(path, 'timeout := time.Duration(timeoutMs) * time.Millisecond', '''timeout := time.Duration(timeoutMs) * time.Millisecond
    if strings.HasPrefix(url, "portal-ping:") {
        elapsed, err := portalprobe.Measure(parent, url, tag, timeout, func(ctx context.Context, target string) (time.Duration, error) {
            return burst.PortalHTTPing(ctx, inst, target, timeout, tag)
        }, func(ctx context.Context, target string) (time.Duration, error) {
            row := probeTag(ctx, inst, tag, target, timeoutMs)
            if row.Delay <= 0 { return 0, errors.New(row.Error) }
            return time.Duration(row.Delay) * time.Millisecond, nil
        })
        row := MeasureRow{Tag: tag, Delay: elapsed.Milliseconds()}
        if err != nil { row.NoAnswer(err) }
        return row
    }''')
    replace(path, 'context.WithTimeout(context.Background(), timeout)', 'context.WithTimeout(parent, timeout)')
    replace(path, 'func StopMeasure() {\n\tmeasureMutex.Lock()', '''func StopMeasure() {
    measureEpoch.Add(1)
    measureMutex.Lock()
    if measureCancel != nil { measureCancel() }''')


def stage(source, output, target):
    # New output only: never edit a checkout or shared module cache in place.
    if output.exists():
        raise RuntimeError('Output already exists')
    work = output / 'source'
    shutil.copytree(source, work, ignore=shutil.ignore_patterns('.git'))
    for path in work.rglob('*'):
        path.chmod(path.stat().st_mode | (0o700 if path.is_dir() else 0o200))
    work.chmod(work.stat().st_mode | 0o700)
    with (work / 'go.mod').open('a') as mod:
        mod.write(f'\nrequire portal/xray v0.0.0\nreplace portal/xray => {HERE}\n')
    burst = work / 'app/observatory/burst/ping.go'
    replace(burst, '"context"', '''"context"
        "strings"
        portalprobe "portal/xray/probe"''')
    replace(burst, 'type pingClient struct {', '''type pingClient struct {
        ctx context.Context
        dispatcher routing.Dispatcher
        handler string
        timeout time.Duration''')
    replace(burst, 'destination: destination,', 'ctx: ctx, dispatcher: dispatcher, handler: handler, timeout: timeout,\n destination: destination,')
    replace(burst, 'func (s *pingClient) MeasureDelay(httpMethod string) (time.Duration, error) {', '''func (s *pingClient) MeasureDelay(httpMethod string) (time.Duration, error) {
        if strings.HasPrefix(s.destination, "portal-ping:") {
            return portalprobe.Measure(s.ctx, s.destination, s.handler, s.timeout, func(ctx context.Context, target string) (time.Duration, error) {
                return newPingClient(ctx, s.dispatcher, target, s.timeout, s.handler).MeasureDelay(http.MethodHead)
            }, func(ctx context.Context, target string) (time.Duration, error) {
                return newPingClient(ctx, s.dispatcher, target, s.timeout, s.handler).MeasureDelay(httpMethod)
            })
        }''')
    replace(burst, 'req, err := http.NewRequest(httpMethod, s.destination, nil)', '\n'.join([
        'ctx := s.ctx', 'if ctx == nil { ctx = context.Background() }',
        'req, err := http.NewRequestWithContext(ctx, httpMethod, s.destination, nil)',
    ]))
    (work / 'app/observatory/burst/portal_algorithm.go').write_text('''package burst
import (
    "context"
    "net/http"
    "net/url"
    "time"
    "github.com/xtls/xray-core/common/net"
    "github.com/xtls/xray-core/common/session"
    "github.com/xtls/xray-core/core"
)
// CLI/JNI callers have no internal instance context. core.Dial supplies it via
// the supported API; HTTP timing, headers and redirects stay the burst client's.
func PortalHTTPing(ctx context.Context, inst *core.Instance, target string, timeout time.Duration, tag string) (time.Duration, error) {
    client := newPingClient(ctx, nil, target, timeout, tag)
    client.httpClient.Transport.(*http.Transport).DialContext = func(ctx context.Context, network, address string) (net.Conn, error) {
        dest, err := net.ParseDestination(network + ":" + address)
        if err != nil { return nil, err }
        ctx = session.SetForcedOutboundTagToContext(ctx, tag)
        return core.Dial(ctx, inst, dest)
    }
    return client.MeasureDelay(http.MethodHead)
}
func (o *Observer) PortalPingAlgorithm() string {
    if o.config.PingConfig == nil { return "" }
    u, err := url.Parse(o.config.PingConfig.Destination)
    if err != nil || u.Scheme != "portal-ping" { return "native" }
    return u.Host
}
''')
    replace(work / 'app/observatory/burst/burstobserver.go', 'LastTryTime:     0,', 'LastTryTime:     value.rtts[value.idx].time.UnixNano(),')
    # Pending observatory probes inherit the scheduler cancellation, including
    # direct TCP/ICMP that do not own an Xray dispatcher connection.
    health = work / 'app/observatory/burst/healthping.go'
    replace(health, 'client := newPingClient(\n\t\t\th.ctx,', 'client := newPingClient(\n\t\t\tctx,')
    if target == 'desktop':
        subprocess.run(['git', 'apply', str(ARCHIVE / 'xray-cli/portal-measure.patch')], cwd=work, check=True)
        instrument_measure(work / 'main/pmeasure.go')
        (work / 'main/portal_measure_test.go').write_text((HERE / 'integration/measure_test.go').read_text().replace('//go:build portal_xray_embed', ''))
        command = (HERE / 'desktop/observatory.go').read_text().replace('//go:build portal_xray_embed', '')
        (work / 'main/portal_observatory.go').write_text(command)
        replace(work / 'main/main.go', 'func main() {', 'func main() {\n if len(os.Args)>1 && os.Args[1]=="portal-observatory" { runPortalObservatory(os.Args[2:]); return }')
    else:
        lib = work / 'cmd/libxray'
        lib.mkdir(parents=True, exist_ok=True)
        for name in ['main.go', 'measure.go', 'observatory.go', 'jni_bridge.c']:
            shutil.copyfile(ARCHIVE / 'xray-android/lib' / name, lib / name)
        instrument_measure(lib / 'measure.go')
        replace(lib / 'observatory.go', '"context"', '"context"\n "strconv"')
        replace(lib / 'observatory.go', 'type observatoryRow struct {', 'type observatoryRow struct {\n RecordID string `json:"record-id"`')
        replace(lib / 'observatory.go', 'Tag:   status.OutboundTag,', 'Tag: status.OutboundTag, RecordID: strconv.FormatInt(status.LastTryTime,10),')
        replace(lib / 'observatory.go', 'type observatoryRows struct {', 'type observatoryRows struct {\n Algorithm string `json:"algorithm,omitempty"`')
        replace(lib / 'observatory.go', 'return observatoryJSON(observatoryRows{Rows: rows, Running: true})', 'return observatoryJSON(observatoryRows{Rows: rows, Running: true, Algorithm: observer.PortalPingAlgorithm()})')
        replace(lib / 'main.go', 'func XrayStop() {', 'func XrayStop() {\n StopMeasure()')
    (work / 'app/observatory/burst/portal_test.go').write_text((HERE / 'integration/burst/portal_test.go').read_text().replace('//go:build portal_xray_embed', ''))
    return work


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--target', choices=['desktop', 'android'], required=True)
    parser.add_argument('--stage-only', action='store_true')
    args = parser.parse_args()
    work = stage(args.source.resolve(), args.output.resolve(), args.target)
    if args.stage_only:
        print(work)
        return
    # Android cross compilation uses the caller's NDK CC/CXX and GOARCH.
    env = dict(os.environ)
    if args.target == 'android':
        env.update(GOOS='android', CGO_ENABLED='1')
        command = ['go', 'build', '-mod=mod', '-buildmode=c-shared', '-ldflags=-checklinkname=0 -s -w', '-o', str(args.output.resolve() / 'libxray.so'), './cmd/libxray']
    else:
        env['CGO_ENABLED'] = '0'
        command = ['go', 'build', '-mod=mod', '-o', str(args.output.resolve() / ('xray.exe' if env.get('GOOS') == 'windows' else 'xray')), './main']
    subprocess.run(command, cwd=work, env=env, check=True)


if __name__ == '__main__':
    main()
