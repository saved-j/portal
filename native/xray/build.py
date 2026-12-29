#!/usr/bin/env python3
"""Stage/build Portal Xray from a local upstream checkout; archives stay read-only."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import shutil
import subprocess

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
ARCHIVE = ROOT / 'pipeline/0.7.84/native'
UPSTREAM_COMMIT = 'cb0b20ee851d7fd68a903756b0c6ae3cd6486349'
ANDROID_ABI = {
    'arm64-v8a': ('arm64', 'aarch64-linux-android'),
    'armeabi-v7a': ('arm', 'armv7a-linux-androideabi'),
    'x86_64': ('amd64', 'x86_64-linux-android'),
}


def desktop_recipe():
    """Identify all Portal inputs, including the archived CLI base patch.

    Normalize text line endings so a Windows checkout and a Git archive agree.
    The historical MANIFEST describes a different upstream and is not this recipe.
    """
    mod = (HERE / 'go.mod').read_text()
    version = re.search(r'github.com/xtls/xray-core\s+(\S+)', mod).group(1)
    if not version.endswith('-' + UPSTREAM_COMMIT[:12]):
        raise RuntimeError('Desktop receipt commit must match native/xray/go.mod')
    patch = ARCHIVE / 'xray-cli/portal-measure.patch'
    inputs = [HERE / 'build.py', HERE / 'go.mod', HERE / 'go.sum', patch,
              *HERE.rglob('*.go')]
    hashes = {p.relative_to(ROOT).as_posix(): hashlib.sha256(
        p.read_bytes().replace(b'\r\n', b'\n')).hexdigest() for p in inputs}
    return {
        'builder': 'native/xray/build.py',
        'upstream_commit': UPSTREAM_COMMIT,
        'upstream_version': version,
        'go': 'go' + re.search(r'^go (\S+)', mod, re.M).group(1),
        'patch_sha256': hashes[patch.relative_to(ROOT).as_posix()],
        'recipe_sha256': hashlib.sha256(
            json.dumps(hashes, sort_keys=True).encode()).hexdigest(),
    }


def desktop_build_info(source, go, env):
    recipe = desktop_recipe()
    commit = subprocess.check_output(
        ['git', '-C', str(source), 'rev-parse', 'HEAD'], text=True).strip()
    if commit != recipe['upstream_commit']:
        raise RuntimeError(f'Xray source commit {commit} != pinned {recipe["upstream_commit"]}')
    dirty = subprocess.check_output(
        ['git', '-C', str(source), 'status', '--porcelain', '--untracked-files=all',
         '--ignored'], text=True).strip()
    if dirty:
        raise RuntimeError('Desktop release receipt requires a clean Xray checkout')
    target = json.loads(subprocess.check_output(
        [go, 'env', '-json', 'GOOS', 'GOARCH', 'GOVERSION'], cwd=HERE, env=env, text=True))
    if target['GOVERSION'] != recipe['go']:
        raise RuntimeError(f'Desktop release requires {recipe["go"]}; found {target["GOVERSION"]}')
    return dict(recipe, toolchain=target['GOVERSION'],
                goos=target['GOOS'], goarch=target['GOARCH'])


def android_env(abi, ndk, host_tag):
    env = dict(os.environ, GOOS='android', CGO_ENABLED='1')
    if abi is not None:
        goarch, triple = ANDROID_ABI[abi]
        host_tag = host_tag or {'Darwin': 'darwin-x86_64', 'Linux': 'linux-x86_64',
                                'Windows': 'windows-x86_64'}[platform.system()]
        tool = ndk.resolve() / 'toolchains/llvm/prebuilt' / host_tag / 'bin'
        suffix = '.cmd' if platform.system() == 'Windows' else ''
        cc = tool / (triple + '26-clang' + suffix)
        cxx = tool / (triple + '26-clang++' + suffix)
        if not cc.is_file() or not cxx.is_file():
            raise RuntimeError(f'NDK compiler missing: {cc} / {cxx}')
        env.update(GOARCH=goarch, CC=str(cc), CXX=str(cxx))
        if goarch == 'arm':
            env['GOARM'] = '7'
    return env


def replace(path, old, new):
    text = path.read_text()
    if old not in text:
        raise RuntimeError(f'Unsupported Xray source: {path.name}: {old[:70]}')
    path.write_text(text.replace(old, new, 1))


def apply_desktop_patch(work, patch):
    # A staged tree has no .git. Do not let git discover the enclosing Portal
    # checkout and silently skip patch paths outside its current subdirectory.
    subprocess.run(['git', '-c', 'core.autocrlf=false', 'apply', str(patch)],
                   cwd=work, check=True,
                   env=dict(os.environ, GIT_CEILING_DIRECTORIES=str(work.parent)))


def instrument_measure(path):
    replace(path, '\n\t"github.com/xtls/xray-core/features/outbound"', '')
    replace(path, 'manager, _ := inst.GetFeature(outbound.ManagerType()).(outbound.Manager)', 'manager := inst.Outbound')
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
    # Portal subscriptions may still use the pre-26.12 outbound shape. Adapt
    # at Build so JSON/YAML/TOML, CLI/JNI and manual probes share one boundary.
    config = work / 'infra/conf/xray.go'
    replace(config, '"encoding/json"', '"encoding/json"\n portalcompat "portal/xray/compat"')
    replace(config, 'rawConfig, err := outboundConfigLoader.LoadWithID(settings, c.Protocol)', '''settings, err := portalcompat.OutboundSettings(c.Protocol, settings, c.LegacyMux)
    if err != nil { return nil, err }
    rawConfig, err := outboundConfigLoader.LoadWithID(settings, c.Protocol)''')
    replace(config, 'if c.LegacyMux != nil {', 'if c.LegacyMux != nil && c.Protocol != "vless" && c.Protocol != "vmess" {')
    burst = work / 'app/observatory/burst/ping.go'
    replace(burst, '"context"', '''"context"
        "strings"
        portalprobe "portal/xray/probe"''')
    replace(burst, 'type pingClient struct {', '''type pingClient struct {
        dispatcher routing.Dispatcher
        handler string
        timeout time.Duration''')
    replace(burst, 'destination: destination,', 'dispatcher: dispatcher, handler: handler, timeout: timeout,\n destination: destination,')
    replace(burst, 'func (s *pingClient) MeasureDelay(ctx context.Context, httpMethod string) (time.Duration, error) {', '''func (s *pingClient) MeasureDelay(ctx context.Context, httpMethod string) (time.Duration, error) {
        if strings.HasPrefix(s.destination, "portal-ping:") {
            return portalprobe.Measure(ctx, s.destination, s.handler, s.timeout, func(ctx context.Context, target string) (time.Duration, error) {
                return newPingClient(s.dispatcher, target, s.timeout, s.handler).MeasureDelay(ctx, http.MethodHead)
            }, func(ctx context.Context, target string) (time.Duration, error) {
                return newPingClient(s.dispatcher, target, s.timeout, s.handler).MeasureDelay(ctx, httpMethod)
            })
        }''')
    (work / 'app/observatory/burst/portal_algorithm.go').write_text('''package burst
import (
    "context"
    "net/http"
    "net/url"
    "time"
    xruntime "github.com/xtls/xray-core/core/runtime"
)
// Mount the instance just as core.Dial does, keeping the caller's cancellation.
// HTTP timing, tagged dialing, headers and redirects stay the burst client's.
func PortalHTTPing(ctx context.Context, inst *xruntime.Instance, target string, timeout time.Duration, tag string) (time.Duration, error) {
    ctx = xruntime.ContextWithInstance(ctx, inst)
    return newPingClient(inst.Dispatcher, target, timeout, tag).MeasureDelay(ctx, http.MethodHead)
}
func (o *Observer) PortalPingAlgorithm() string {
    if o.config.PingConfig == nil { return "" }
    u, err := url.Parse(o.config.PingConfig.Destination)
    if err != nil || u.Scheme != "portal-ping" { return "native" }
    return u.Host
}
''')
    replace(work / 'app/observatory/burst/burstobserver.go', 'LastTryTime:     0,', 'LastTryTime:     value.rtts[value.idx].time.UnixNano(),')
    # Upstream now passes the scheduler context to MeasureDelay itself.
    if target == 'desktop':
        apply_desktop_patch(work, ARCHIVE / 'xray-cli/portal-measure.patch')
        # Keep the existing file CLI for other callers. Portal uses stdin only.
        command_file = work / 'main/measure_cmd.go'
        replace(command_file, 'import (', 'import (\n    "io"')
        replace(command_file, 'raw, err := os.ReadFile(args[0])', '''var raw []byte
    var err error
    if args[0] == "-" {
        const limit = 256 << 20
        raw, err = io.ReadAll(io.LimitReader(os.Stdin, limit+1))
        if len(raw) > limit {
            fmt.Fprint(os.Stdout, measureErrorJSON("configuration too large"))
            os.Exit(1)
        }
    } else {
        raw, err = os.ReadFile(args[0])
    }''')
        instrument_measure(work / 'main/pmeasure.go')
        (work / 'main/portal_measure_test.go').write_text((HERE / 'integration/measure_test.go').read_text().replace('//go:build portal_xray_embed', ''))
        for name in ['observatory', 'measure_serve']:
            command = (HERE / f'desktop/{name}.go').read_text().replace('//go:build portal_xray_embed', '')
            (work / f'main/portal_{name}.go').write_text(command)
        replace(work / 'main/main.go', 'func main() {', '''func main() {
    if len(os.Args) > 1 {
        switch os.Args[1] {
        case "portal-observatory": runPortalObservatory(os.Args[2:]); return
        case "measure-serve": runMeasureServe(); return
        }
    }''')
    else:
        lib = work / 'cmd/libxray'
        lib.mkdir(parents=True, exist_ok=True)
        for name in ['main.go', 'measure.go', 'observatory.go', 'jni_bridge.c']:
            shutil.copyfile(ARCHIVE / 'xray-android/lib' / name, lib / name)
        # JSON loading is registered in core itself since v26.12.
        replace(lib / 'main.go', '\n\t_ "github.com/xtls/xray-core/main/json"       // register the "json" config loader', '')
        instrument_measure(lib / 'measure.go')
        replace(lib / 'observatory.go', '\n\t"github.com/xtls/xray-core/features/extension"', '')
        replace(lib / 'observatory.go', 'instance.GetFeature(extension.ObservatoryType())', 'instance.Observatory')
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
    parser.add_argument('--source', type=Path, required=True,
                        help='Local Xray checkout matching native/xray/go.mod (v26.12.22)')
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--target', choices=['desktop', 'android'], required=True)
    parser.add_argument('--stage-only', action='store_true')
    parser.add_argument('--receipt', action='store_true',
                        help='Write desktop receipt.json; requires pinned clean Git source and Go')
    parser.add_argument('--go', default='go')
    parser.add_argument('--abi', choices=ANDROID_ABI,
                        help='Android ABI; use with --ndk instead of CC/CXX/GOARCH')
    parser.add_argument('--ndk', type=Path)
    parser.add_argument('--host-tag', help='NDK host directory (auto-detected by default)')
    args = parser.parse_args()
    if (args.abi is None) != (args.ndk is None):
        parser.error('--abi and --ndk must be supplied together')
    if args.target != 'android' and (args.abi or args.ndk or args.host_tag):
        parser.error('--abi, --ndk and --host-tag require --target android')
    if args.receipt and (args.target != 'desktop' or args.stage_only):
        parser.error('--receipt requires a desktop build (not --stage-only)')
    env = (android_env(args.abi, args.ndk, args.host_tag)
           if args.target == 'android' else dict(os.environ))
    if args.receipt:
        env.update(CGO_ENABLED='0', GOAMD64='v1', GOWORK='off', GOFLAGS='',
                   GOTOOLCHAIN='local')
    receipt = desktop_build_info(args.source.resolve(), args.go, env) if args.receipt else None
    work = stage(args.source.resolve(), args.output.resolve(), args.target)
    if args.stage_only:
        print(work)
        return
    # Existing callers can still supply NDK CC/CXX and GOARCH directly.
    if args.target == 'android':
        command = [args.go, 'build', '-mod=mod', '-buildmode=c-shared', '-trimpath', '-ldflags=-checklinkname=0 -s -w', '-o', str(args.output.resolve() / 'libxray.so'), './cmd/libxray']
    else:
        env['CGO_ENABLED'] = '0'
        goos = receipt['goos'] if receipt else env.get('GOOS', platform.system().lower())
        binary = args.output.resolve() / ('xray.exe' if goos == 'windows' else 'xray')
        # The staged source has no VCS metadata; do not stamp an enclosing
        # Portal worktree's commit into Xray. The receipt pins Xray's origin.
        command = [args.go, 'build', '-mod=mod', '-trimpath', '-buildvcs=false',
                   '-o', str(binary), './main']
    subprocess.run(command, cwd=work, env=env, check=True)
    if receipt is not None:
        data = binary.read_bytes()
        if b'portal-xray-ping-v2' not in data:
            raise RuntimeError('Built Xray lacks Portal HTTPing/fallback support')
        receipt.update(schema=1, command=command, output=str(binary),
                       bytes=len(data), sha256=hashlib.sha256(data).hexdigest())
        (args.output.resolve() / 'receipt.json').write_text(
            json.dumps(receipt, indent=2, sort_keys=True) + '\n')


if __name__ == '__main__':
    main()
