#!/usr/bin/env python3
"""Rebuild the recovered Portal Xray CLI from a pinned local upstream checkout.

No source downloads, toolchain installs, deletes, or edits of the supplied checkout.
Uses cached Go dependencies by default. Output directory must not already exist.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess

HERE = Path(__file__).resolve().parent


def run(args, cwd=None, env=None):
    subprocess.run(args, cwd=cwd, env=env, check=True)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--source', type=Path, required=True, help='Local Xray Git checkout containing pinned commit')
    p.add_argument('--output', type=Path, required=True, help='New directory for isolated source and binary')
    p.add_argument('--goos', choices=['windows', 'darwin', 'linux'], required=True)
    p.add_argument('--goarch', choices=['amd64', 'arm64'], required=True)
    p.add_argument('--go', default='go', help='Go 1.27.4 executable')
    p.add_argument('--goproxy', help='Explicit module proxy; default is a new empty local directory')
    a = p.parse_args()
    m = json.loads((HERE/'MANIFEST.json').read_text())
    patch = HERE/'portal-measure.patch'
    assert hashlib.sha256(patch.read_bytes()).hexdigest() == m['patch_sha256'], 'Patch digest mismatch'
    version = subprocess.check_output([a.go, 'version'], text=True).strip()
    if version.split()[2] != m['go']:
        p.error('Exact-recipe gate requires '+m['go']+'; found '+version)
    source = a.source.resolve()
    subprocess.run(['git', '-C', str(source), 'cat-file', '-e', m['commit']+'^{commit}'], check=True)
    out = a.output.resolve()
    if out.exists():
        p.error('Output already exists; refusing overwrite')
    out.mkdir(parents=True)
    work = out/'source'
    # Go embeds a module version derived from reachable Git tags. The released
    # CLI was built from a tagless checkout; inheriting modern local tags changes
    # its pseudo-version and build ID even when every source byte matches.
    run(['git', 'clone', '--no-local', '--no-tags', '--no-checkout', str(source), str(work)])
    run(['git', 'checkout', '--detach', m['commit']], cwd=work)
    run(['git', 'apply', '--check', str(patch)], cwd=work)
    run(['git', 'apply', str(patch)], cwd=work)
    for rel, digest in m['patched_files_sha256'].items():
        assert hashlib.sha256((work/rel).read_bytes()).hexdigest() == digest, rel
    env = dict(os.environ, GOOS=a.goos, GOARCH=a.goarch, CGO_ENABLED='0', GOMAXPROCS='2')
    # Literal GOPROXY=off activates Go's readDiskStatByHash fallback, which can
    # stamp the highest cached pseudo-version into the main module. An empty
    # local proxy stays offline without that fallback. Never mutate shared caches.
    offline_proxy = out/'offline-proxy'
    offline_proxy.mkdir()
    env['GOPROXY'] = a.goproxy or offline_proxy.as_uri()
    env['GOWORK'] = 'off'
    if a.goarch == 'amd64':
        env['GOAMD64'] = 'v1'
    env['GOTOOLCHAIN'] = 'local'
    env['GOFLAGS'] = ''
    binary = out/('xray.exe' if a.goos == 'windows' else 'xray')
    command = [a.go, 'build', '-trimpath', '-ldflags=-s -w', '-o', str(binary), './main']
    run(command, cwd=work, env=env)
    digest = hashlib.sha256(binary.read_bytes()).hexdigest()
    exact = None
    if (a.goos, a.goarch) == ('windows', 'amd64'):
        exact = digest == m['windows_amd64_sha256'] and binary.stat().st_size == m['windows_amd64_bytes']
    receipt = dict(upstream_commit=m['commit'], patch_sha256=m['patch_sha256'],
                   toolchain=version, goos=a.goos, goarch=a.goarch, command=command,
                   output=str(binary), bytes=binary.stat().st_size, sha256=digest,
                   published_windows_byte_identical=exact)
    (out/'receipt.json').write_text(json.dumps(receipt, indent=2)+'\n')
    print(json.dumps(receipt, indent=2))
    if exact is False:
        raise SystemExit('Binary was built but does not match the published Windows Xray digest')


if __name__ == '__main__':
    main()
