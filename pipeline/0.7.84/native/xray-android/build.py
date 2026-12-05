#!/usr/bin/env python3
"""Rebuild a Portal Android Xray ABI into a new isolated directory, from source."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess

HERE = Path(__file__).resolve().parent
ABI = {'arm64-v8a': ('arm64', 'aarch64-linux-android'),
       'armeabi-v7a': ('arm', 'armv7a-linux-androideabi'),
       'x86_64': ('amd64', 'x86_64-linux-android')}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--abi', choices=ABI, required=True)
    p.add_argument('--output', type=Path, required=True)
    p.add_argument('--ndk', type=Path, required=True)
    p.add_argument('--source', type=Path, help='Pinned upstream Git checkout; required for arm64')
    p.add_argument('--host-tag', default='darwin-x86_64')
    p.add_argument('--go', default='go')
    a = p.parse_args()
    m = json.loads((HERE/'MANIFEST.json').read_text())
    for name, digest in m['inputs'].items():
        assert hashlib.sha256((HERE/name).read_bytes()).hexdigest() == digest, name
    version = subprocess.check_output([a.go, 'version'], text=True).strip()
    if version.split()[2] != m['go']:
        p.error('Requires '+m['go'])
    if 'Pkg.Revision = '+m['ndk'] not in (a.ndk/'source.properties').read_text():
        p.error('Unexpected NDK version')
    goarch, triple = ABI[a.abi]
    tool = a.ndk.resolve()/'toolchains/llvm/prebuilt'/a.host_tag/'bin'
    cc = tool/(triple+str(m['api'])+'-clang')
    cxx = tool/(triple+str(m['api'])+'-clang++')
    if not cc.is_file() or not cxx.is_file():
        p.error('NDK compiler missing')
    out = a.output.resolve()
    if out.exists():
        p.error('Output exists; refusing overwrite')
    if a.abi == 'arm64-v8a' and a.source is None:
        p.error('arm64 requires --source for the historical in-module recipe')
    out.mkdir(parents=True)
    work = out/'source'
    if a.abi == 'arm64-v8a':
        subprocess.run(['git', 'clone', '--no-local', '--no-tags', '--no-checkout', str(a.source.resolve()), str(work)], check=True)
        subprocess.run(['git', 'checkout', '--detach', m['upstream_commit']], cwd=work, check=True)
    else:
        work.mkdir()
        for name in ['go.mod', 'go.sum']:
            shutil.copy2(HERE/name, work/name)
    lib = work/'cmd/libxray'
    lib.mkdir(parents=True, exist_ok=True)
    for name in ['main.go', 'measure.go', 'observatory.go', 'jni_bridge.c']:
        shutil.copy2(HERE/'lib'/name, lib/name)
    env = dict(os.environ, GOOS='android', GOARCH=goarch, CGO_ENABLED='1',
               CC=str(cc), CXX=str(cxx), GOMAXPROCS='2', GOFLAGS='', GOTOOLCHAIN='local')
    if goarch == 'arm':
        env['GOARM'] = '7'
    env.setdefault('GOPROXY', 'off')
    binary = out/'libxray.so'
    command = [a.go, 'build', '-mod=readonly', '-buildmode=c-shared', '-trimpath',
               '-ldflags=-checklinkname=0 -s -w', '-o', str(binary), './cmd/libxray']
    subprocess.run(command, cwd=work, env=env, check=True)
    receipt = dict(abi=a.abi, go=version, ndk=m['ndk'], command=command,
                   output=str(binary), bytes=binary.stat().st_size,
                   sha256=hashlib.sha256(binary.read_bytes()).hexdigest(),
                   binary_equivalence='not asserted; compare package contents separately')
    (out/'receipt.json').write_text(json.dumps(receipt, indent=2)+'\n')
    print(json.dumps(receipt, indent=2))


if __name__ == '__main__':
    main()
