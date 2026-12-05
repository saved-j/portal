#!/usr/bin/env python3
"""Verify the frozen upstream series plus registered main build-system patches.

No worktree changes, downloads or deletes. The expected current product is HEAD.
Historical release replay remains available through `./apply.sh 0.7.84 verify`.
"""
import hashlib
import importlib.util
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('baseline_series', ROOT/'pipeline/tools/series.py')
assert spec is not None and spec.loader is not None
base = importlib.util.module_from_spec(spec)
spec.loader.exec_module(base)


def main():
    manifest = json.loads((ROOT/'pipeline/main/REGISTRY.json').read_text())
    baseline = json.loads((ROOT/'pipeline/0.7.84/REGISTRY.json').read_text())
    if manifest['base_commit'] != base.TARGET:
        raise RuntimeError('Main baseline does not match the frozen release')
    base.verify(baseline)
    env = base.fresh_index()
    base.git('read-tree', base.TARGET, env=env)
    for item in manifest['patches']:
        path = ROOT/'pipeline/main'/item['file']
        if hashlib.sha256(path.read_bytes()).hexdigest() != item['sha256']:
            raise RuntimeError('Main patch checksum mismatch: '+item['file'])
        base.git('apply', '--cached', '--check', '--whitespace=nowarn', str(path), env=env)
        base.git('apply', '--cached', '--whitespace=nowarn', str(path), env=env)
    tree = base.git('write-tree', env=env).decode().strip()
    got = base.product_tree(tree)
    current = base.product_tree('HEAD')
    if got != manifest['product_tree']:
        raise RuntimeError('Main replay does not match its registry')
    a, b = base.entries(got), base.entries(current)
    differences = sorted(p for p in a.keys() | b.keys() if a.get(p) != b.get(p))
    print('EXPECTED', manifest['product_tree'])
    print('REPLAYED', got)
    print('HEAD_PRODUCT', current)
    print('DIFFERING_PATHS', len(differences))
    if differences:
        raise RuntimeError('Main HEAD differs from its patches: '+repr(differences))
    for item in reversed(manifest['patches']):
        base.git('apply', '--cached', '--reverse', '--check', '--whitespace=nowarn', str(ROOT/'pipeline/main'/item['file']), env=env)
        base.git('apply', '--cached', '--reverse', '--whitespace=nowarn', str(ROOT/'pipeline/main'/item['file']), env=env)
    if base.git('write-tree', env=env) != base.git('rev-parse', base.TARGET+'^{tree}'):
        raise RuntimeError('Main patches are not exactly reversible')
    print('MAIN REPLAY PASS: upstream + frozen release + build corrections; reverse PASS')


if __name__ == '__main__':
    if sys.argv[1:] not in ([], ['verify'], ['check']):
        raise SystemExit('Usage: ./apply.sh main verify|check')
    main()
