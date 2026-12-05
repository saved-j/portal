#!/usr/bin/env python3
"""Generate and verify Portal's immutable release-source patch series.

Verification uses an isolated Git index, never the owner's working tree/index.
Scratch indexes are retained for inspection; no files are permanently deleted.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
BASE = '5b4d0669cd0105a7eb41078b17c36944bde7f044'
TARGET = 'daca3a1e3600ff8bdebcef1550a2d7bbd076ffba'
SERIES = ROOT / 'pipeline' / '0.7.84'
GROUPS = {
    '10-vendored-engines': 'Pinned vendored engine and TUN sources',
    '11-go-integration': 'Go coordinator, native bridges and their tests',
    '20-android': 'Android runtime, VPN service, notification and packaging',
    '21-desktop-services': 'Desktop helper services and Dart IPC transport',
    '22-desktop-platforms': 'macOS, Windows and Linux platform integration',
    '30-profiles-subscriptions': 'Profile documents, subscriptions, refresh and rollback',
    '31-state-control': 'Application state, actions, models and lifecycle',
    '32-measurements': 'Measurement policy, histories and X-ray measurements',
    '40-dashboard': 'Dashboard controls and presentation',
    '41-tutorial': 'Tutorial screens and interaction',
    '42-interface': 'Remaining shared screens, widgets and UI primitives',
    '50-localization': 'ARB sources and generated localization catalogs',
    '51-assets-branding': 'Bundled assets, geodata, shaders and icon tooling',
    '60-tests': 'Cross-cutting Dart regression tests and fixtures',
    '70-build-support': 'Build scripts, plugins, dependency pins and repository support',
}


def git(*args, env=None, data=None):
    result = subprocess.run(['git', '-C', str(ROOT), *args], input=data,
                            capture_output=True, env=env)
    if result.returncode:
        raise RuntimeError(result.stderr.decode(errors='replace'))
    return result.stdout


def managed(path):
    return (path.startswith(('pipeline/', 'docs/')) or
            ('/' not in path and (path.endswith('.patch') or
             path in ('README.md', 'README_EN.md', 'README_ZH.md', 'BUILD.md', 'apply.sh'))))


def group(path):
    if path.startswith('core/third_party/'):
        return '10-vendored-engines'
    if path.startswith('core/'):
        return '11-go-integration'
    if path.startswith('android/'):
        return '20-android'
    if path.startswith(('services/', 'lib/core/desktop/')):
        return '21-desktop-services'
    if path.startswith(('macos/', 'windows/', 'linux/')):
        return '22-desktop-platforms'
    if path.startswith(('arb/', 'lib/l10n/')):
        return '50-localization'
    if path.startswith(('assets/', 'assets_source/', 'shaders/', 'tool/branding/')) or path in ('tool/gen_portal_icons.py', 'tool/portal_icons.py'):
        return '51-assets-branding'
    if path.startswith('lib/views/dashboard/'):
        return '40-dashboard'
    if path.startswith('lib/views/tutorial/'):
        return '41-tutorial'
    if path.startswith(('lib/views/profiles/', 'lib/pages/profiles/')):
        return '30-profiles-subscriptions'
    if path.startswith('lib/core/'):
        name = Path(path).name
        if name.startswith(('profile_', 'subscription_', 'refresh_', 'wireguard_', 'panel_api', 'portal_document', 'xray_subscription')):
            return '30-profiles-subscriptions'
        if name.startswith(('auto_ping_', 'delay_', 'sweep_', 'xray_measure', 'xray_ping')):
            return '32-measurements'
        return '31-state-control'
    if path.startswith(('lib/providers/', 'lib/models/', 'lib/manager/', 'lib/database/', 'lib/plugins/', 'lib/enum/')) or path in ('lib/bootstrap.dart', 'lib/main.dart'):
        return '31-state-control'
    if path.startswith('lib/'):
        return '42-interface'
    if path.startswith('test/'):
        return '60-tests'
    return '70-build-support'


def entries(ref):
    result = {}
    for record in git('ls-tree', '-r', '-z', ref).split(b'\0'):
        if record:
            meta, path = record.split(b'\t', 1)
            result[path.decode()] = meta
    return result


def fresh_index():
    scratch = Path(os.environ.get('TMPDIR', str(ROOT / '.verification')))
    scratch.mkdir(parents=True, exist_ok=True)
    folder = Path(tempfile.mkdtemp(prefix='portal-series-', dir=scratch))
    return dict(os.environ, GIT_INDEX_FILE=str(folder / 'index'))


def product_tree(ref):
    env = fresh_index()
    git('read-tree', ref, env=env)
    excluded = [p for p in entries(ref) if managed(p)]
    if excluded:
        git('update-index', '--force-remove', '-z', '--stdin', env=env,
            data=b''.join(p.encode() + b'\0' for p in excluded))
    return git('write-tree', env=env).decode().strip()


def changed_paths():
    return {p.decode() for p in git('diff', '--no-renames', '--name-only', '-z', BASE, TARGET).split(b'\0') if p and not managed(p.decode())}


def generate():
    if (SERIES / 'REGISTRY.json').exists():
        raise RuntimeError('Series already exists; retain/archive it before regeneration.')
    SERIES.mkdir(parents=True, exist_ok=True)
    paths = changed_paths()
    patches = []
    for key, title in GROUPS.items():
        owned = sorted(p for p in paths if group(p) == key)
        if not owned:
            continue
        payload = git('diff', '--binary', '--full-index', '--no-renames', '--no-ext-diff', BASE, TARGET, '--', *owned)
        filename = key + '.patch'
        (SERIES / filename).write_bytes(payload)
        patches.append(dict(file=filename, title=title, requirement=key,
                            sha256=hashlib.sha256(payload).hexdigest(), bytes=len(payload), paths=owned))
    registry = dict(series='0.7.84', state='candidate', kind='grouped', apply='git-apply',
                    base=dict(sha=BASE, name='FlClashX upstream v0.5.3'),
                    target_commit=TARGET, target_full_tree=git('rev-parse', TARGET+'^{tree}').decode().strip(),
                    tree=product_tree(TARGET), compare='product',
                    exclusions=['pipeline/**', 'docs/**', 'root *.patch', 'root README{,_EN,_ZH}.md', 'BUILD.md', 'apply.sh'],
                    groups=patches, changed_paths=len(paths),
                    scope='Exact published tag source; later platform build overlays are not silently included.')
    (SERIES / 'REGISTRY.json').write_text(json.dumps(registry, indent=2)+'\n')
    (SERIES / 'SHA256SUMS').write_text(''.join(f"{p['sha256']}  {p['file']}\n" for p in patches))
    lines = ['# Patch register', '', 'Each patch owns disjoint whole paths. These are final-state module groups,',
             'not independently buildable features. Apply the complete ordered series.',
             'Cross-cutting actions/models stay together in state-control; Dart tests stay in tests.',
             'The registry lists every owned path. Native tests remain next to their native source.', '',
             '| Group | Purpose | Changed paths | Bytes |', '|---|---|---:|---:|']
    lines += [f"| `{p['file']}` | {p['title']} | {len(p['paths'])} | {p['bytes']} |" for p in patches]
    lines += ['', 'Historical intermediate implementations are not reapplied. Their final result is',
              'already represented by the pinned target. Source replay does not prove runtime health.', '']
    (SERIES / 'PATCHES.md').write_text('\n'.join(lines))
    print(json.dumps(dict(groups=len(patches), changed_paths=len(paths), target=registry['tree'])))


def check(registry):
    if registry['base']['sha'] != BASE or registry['target_commit'] != TARGET:
        raise RuntimeError('Unexpected baseline identity')
    listed = [x['file'] for x in registry['groups']]
    if len(listed) != len(set(listed)):
        raise RuntimeError('Duplicate patch entries')
    if set(listed) != {p.name for p in SERIES.glob('*.patch')}:
        raise RuntimeError('Patch file/registry mismatch')
    coverage = set()
    sums = []
    for item in registry['groups']:
        path = SERIES / item['file']
        payload = path.read_bytes()
        if len(payload) != item['bytes'] or hashlib.sha256(payload).hexdigest() != item['sha256']:
            raise RuntimeError('Checksum mismatch: '+item['file'])
        actual = {row.split(b'\t', 2)[2].decode() for row in git('apply', '--numstat', '-z', str(path)).split(b'\0') if row}
        if actual != set(item['paths']):
            raise RuntimeError('Patch ownership mismatch: '+item['file'])
        if coverage & actual:
            raise RuntimeError('Overlapping patch paths')
        if any(managed(p) for p in actual):
            raise RuntimeError('Self-referential management path in series')
        coverage |= actual
        sums.append(f"{item['sha256']}  {item['file']}\n")
    if coverage != changed_paths() or len(coverage) != registry['changed_paths']:
        raise RuntimeError('Incomplete changed-path coverage')
    if (SERIES/'SHA256SUMS').read_text() != ''.join(sums):
        raise RuntimeError('Checksum manifest disagrees with registry')
    if registry['tree'] != product_tree(TARGET):
        raise RuntimeError('Declared target does not match pinned source')
    print(f'CHECK PASS: {len(listed)} patches; {len(coverage)} changed paths; complete disjoint coverage')


def verify(registry, destination=None):
    check(registry)
    env = fresh_index()
    git('read-tree', BASE, env=env)
    for item in registry['groups']:
        patch = str(SERIES / item['file'])
        git('apply', '--cached', '--check', '--whitespace=nowarn', patch, env=env)
        git('apply', '--cached', '--whitespace=nowarn', patch, env=env)
        print('APPLY PASS:', item['file'])
    raw_tree = git('write-tree', env=env).decode().strip()
    got = product_tree(raw_tree)
    expected = registry['tree']
    a, b = entries(got), entries(expected)
    differences = sorted(p for p in a.keys() | b.keys() if a.get(p) != b.get(p))
    print(f'EXPECTED {expected}\nREPLAYED {got}\nDIFFERING_PATHS {len(differences)}\nPRODUCT_PATHS {len(a)}')
    if differences or got != expected:
        raise RuntimeError('Replay mismatch: '+repr(differences))
    for item in reversed(registry['groups']):
        git('apply', '--cached', '--reverse', '--check', '--whitespace=nowarn', str(SERIES/item['file']), env=env)
        git('apply', '--cached', '--reverse', '--whitespace=nowarn', str(SERIES/item['file']), env=env)
    if git('write-tree', env=env).decode().strip() != git('rev-parse', BASE+'^{tree}').decode().strip():
        raise RuntimeError('Reverse replay failed to restore pristine upstream')
    print('REVERSE PASS: exact pristine upstream tree restored')
    if destination:
        dest = Path(destination).resolve()
        if dest.exists():
            raise RuntimeError('Destination already exists; refusing overwrite')
        dest.mkdir(parents=True)
        # Read raw Git blobs: checkout-index applies EOL/smudge filters and would
        # change gradlew.bat bytes even when the reconstructed Git tree is exact.
        tree_entries = entries(raw_tree)
        blob_ids = [meta.split()[2] for meta in tree_entries.values()]
        payload = git('cat-file', '--batch', data=b'\n'.join(blob_ids)+b'\n')
        offset = 0
        for path, meta in tree_entries.items():
            end = payload.index(b'\n', offset)
            object_id, kind, size = payload[offset:end].split()
            if kind != b'blob':
                raise RuntimeError('Unsupported non-blob entry: '+path)
            size = int(size)
            data = payload[end+1:end+1+size]
            offset = end+1+size+1
            target = dest/path
            target.parent.mkdir(parents=True, exist_ok=True)
            mode = meta.split()[0]
            if mode == b'120000':
                target.symlink_to(os.fsdecode(data))
            else:
                target.write_bytes(data)
                target.chmod(0o755 if mode == b'100755' else 0o644)
        print('MATERIALIZED', dest)
    return dict(base=BASE, target_commit=TARGET, expected_tree=expected,
                replayed_tree=got, differing_paths=len(differences), product_paths=len(a),
                patch_count=len(registry['groups']), reverse='pass',
                build='not run; source organization only', device_tests='not run; installed apps unchanged')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('command', choices=['generate', 'check', 'verify', 'apply', 'list'])
    parser.add_argument('destination', nargs='?')
    args = parser.parse_args()
    if args.command == 'generate':
        generate()
        return
    registry = json.loads((SERIES/'REGISTRY.json').read_text())
    if args.command == 'list':
        print('current:', (ROOT/'pipeline/CURRENT').read_text().strip())
        print('series:', registry['series'], 'state:', registry['state'])
        for item in registry['groups']:
            print(item['file'], len(item['paths']), item['bytes'])
    elif args.command == 'check':
        check(registry)
    else:
        if args.command == 'apply' and not args.destination:
            parser.error('apply requires a new destination directory')
        result = verify(registry, args.destination if args.command == 'apply' else None)
        if args.command == 'verify':
            (SERIES/'VERIFICATION.json').write_text(json.dumps(result, indent=2)+'\n')


if __name__ == '__main__':
    main()
