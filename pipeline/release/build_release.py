#!/usr/bin/env python3
"""Portable release build driver for Portal 0.7.95.

Builds the published artifact matrix from a clean Git checkout:

  android  4 APKs  (arm64-v8a, armeabi-v7a, x86_64, universal)
  macos    2 DMGs  (arm64, amd64)
  windows  1 ZIP + 1 installer (amd64)

The driver is deliberately boring and explicit:

* every toolchain, the pinned Xray checkout, signing material and cache directory
  are command-line flags (or documented environment variables);
* no builder-home path is hard-coded;
* the build tree is a ``git archive HEAD`` copy, so the working checkout is never
  edited and a Windows overlay can only touch its isolated copy;
* outputs go to a new directory; an existing directory is refused;
* defaults are offline: ``GOPROXY=off`` for Go cores and Xray,
  ``CARGO_NET_OFFLINE=true`` for Rust;
* every package is inspected after it is built (ZIP entries, APK ABI set,
  Android versionCode/versionName, Xray hash, Windows core/helper hashes) and the
  receipt records the hashes that were actually measured.

Nothing is deleted: a run creates a unique directory below ``--work`` and a new
``--output`` directory. Re-running means choosing another pair of paths.

Usage:
  python3 pipeline/release/build_release.py plan --xray-source ...
  python3 pipeline/release/build_release.py android --output ... --xray-source ...
  python3 pipeline/release/build_release.py macos   --output ... --xray-source ...
  python3 pipeline/release/build_release.py windows --output ... --xray-source ...
  python3 pipeline/release/build_release.py all     --output ... --xray-source ...
  python3 pipeline/release/build_release.py verify  --output ...

See docs/REPRODUCIBLE_BUILD.md for the host matrix, inputs, signing flags and the
limits of the reproducibility claim.
"""
import argparse
import hashlib
import json
import os
import platform as host_platform
import re
import runpy
import shutil
import struct
import subprocess
import sys
import tarfile
import tempfile
import time
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
VERSION = '0.7.96'
PATCH = 308
ANDROID_ABIS = ('arm64-v8a', 'armeabi-v7a', 'x86_64')
ANDROID_TRIPLE = {
    'arm64-v8a': ('arm64', 'aarch64-linux-android'),
    'armeabi-v7a': ('arm', 'armv7a-linux-androideabi'),
    'x86_64': ('amd64', 'x86_64-linux-android'),
}
NATIVE_XRAY_CLI = ROOT / 'native/xray'
NATIVE_XRAY_ANDROID = ROOT / 'native/xray'
WINDOWS_OVERLAY = ROOT / 'pipeline/0.7.84/overlays/windows-stage.patch'
OVERLAY_REGISTRY = ROOT / 'pipeline/0.7.84/overlays/REGISTRY.json'
EXPECTED_GO = 'go1.27.4'
EXPECTED_NDK = '28.2.13676358'
EXPECTED_FLUTTER_SERIES = '3.47.'
EXPECTED_ANDROID_PACKAGE = 'io.portal.xfc'

LIMITS = [
    'Native package bytes are not asserted equal to the 0.7.84 GitHub assets: '
    'Go build IDs, embedded build paths, Dart AOT paths and code signatures differ.',
    'The macOS Intel DMG includes the custom Xray CLI. The published Intel DMG did '
    'not; carrying it is a packaging fix, not exact reproduction of that asset.',
    'Windows must be built on Windows (Flutter has no desktop cross-compile). '
    'The isolated source copy is the only tree that receives windows-stage.patch.',
    'The Windows installer is hashed and checked as a PE file but is never executed.',
    'Release signing material is supplied by path; the driver never prints or copies '
    'passwords or private key material.',
    'APK signing verification requires the SDK apksigner and a Java runtime; the '
    'Windows external Xray receipt is mandatory on a Go 1.27.0 host.',
]


class DriverError(RuntimeError):
    pass


# ---------------------------------------------------------------------------
# small utilities
# ---------------------------------------------------------------------------

def sha256_file(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(1 << 20), b''):
            h.update(chunk)
    return h.hexdigest()


def sha256_bytes(data):
    return hashlib.sha256(data).hexdigest()


def json_dump(path, value):
    Path(path).write_text(json.dumps(value, indent=2, sort_keys=True) + '\n')


def ensure_new_output(path):
    """Create the output directory; refuse anything that already exists."""
    path = Path(path).resolve()
    if path.exists():
        raise DriverError(f'output already exists: {path} (choose a new directory)')
    path.mkdir(parents=True)
    return path


def published_aliases():
    """Published GitHub asset name -> driver artifact name."""
    return {
        'Portal.apk': 'Portal-android-arm64-v8a.apk',
        'Portal_legacy.apk': 'Portal-android-armeabi-v7a.apk',
        'Portal_x86-64.apk': 'Portal-android-x86_64.apk',
        'Portal_universal.apk': 'Portal-android-universal.apk',
        'Portal_Mac_ARM.dmg': 'Portal-macos-arm64.dmg',
        'Portal_Mac_X86.dmg': 'Portal-macos-amd64.dmg',
        'Portal_Win_x64.zip': 'Portal-windows-amd64.zip',
        'Portal_Win_x64.exe': 'Portal-windows-amd64-setup.exe',
        # Updaters up to 0.7.92 look only for Portal.exe (plus Portal.exe.sha256).
        'Portal.exe': 'Portal-windows-amd64-setup.exe',
    }


def alias_for(canonical, enabled=True):
    if not enabled:
        return []
    return sorted(k for k, v in published_aliases().items() if v == canonical)


# ---------------------------------------------------------------------------
# source preparation
# ---------------------------------------------------------------------------

def _git(repo, *args, cwd=None):
    proc = subprocess.run(['git', '-C', str(repo), *args], cwd=cwd,
                          text=True, capture_output=True)
    if proc.returncode != 0:
        raise DriverError(f'git {" ".join(args)} failed: {proc.stderr.strip()}')
    return proc.stdout.strip()


def _extract_archive(repo, dest, archive):
    with archive.open('wb') as out:
        proc = subprocess.run(
            ['git', '-c', 'core.autocrlf=false', '-C', str(repo),
             'archive', '--format=tar', 'HEAD'],
            stdout=out, stderr=subprocess.PIPE, text=False)
    if proc.returncode != 0:
        raise DriverError('git archive HEAD failed: ' + proc.stderr.decode('utf-8', 'replace'))
    with tarfile.open(archive, 'r:') as tar:
        for member in tar.getmembers():
            parts = Path(member.name).parts
            if member.name.startswith('/') or '..' in parts:
                raise DriverError(f'unsafe path in git archive: {member.name}')
        tar.extractall(dest)


def _patch_paths(patch):
    paths = []
    for line in Path(patch).read_text(errors='replace').splitlines():
        if line.startswith('+++ b/'):
            rel = line[len('+++ b/'):].strip()
            if rel and rel != '/dev/null':
                paths.append(rel)
    return paths


def prepare_source(repo, dest, overlay=None, overlay_sha256=None):
    """Materialize ``git archive HEAD`` at *dest* and optionally apply an overlay.

    The product checkout is read-only here. An overlay is applied to the new
    directory only; it is never applied to *repo*. The archive itself is retained
    beside the source tree for audit (nothing is deleted).
    """
    repo = Path(repo).resolve()
    dest = Path(dest).resolve()
    if shutil.which('git') is None:
        raise DriverError('git is required to materialize the source checkout')
    if dest.exists():
        raise DriverError(f'source directory already exists: {dest}')
    base_commit = _git(repo, 'rev-parse', 'HEAD')
    dirty = bool(_git(repo, 'status', '--porcelain'))
    dest.mkdir(parents=True)
    archive = dest.parent / (dest.name + '.tar')
    if archive.exists():
        raise DriverError(f'archive already exists: {archive}')
    _extract_archive(repo, dest, archive)

    info = {
        'repo': str(repo),
        'base_commit': base_commit,
        'working_tree_dirty': dirty,
        'source_mode': 'git archive HEAD (tracked files only)',
        'archive': {'path': str(archive), 'bytes': archive.stat().st_size,
                    'sha256': sha256_file(archive)},
        'overlay': None,
    }
    if overlay is not None:
        overlay = Path(overlay).resolve()
        if not overlay.is_file():
            raise DriverError(f'overlay patch is missing: {overlay}')
        raw = overlay.read_bytes()
        digest = sha256_bytes(raw)
        apply_patch = overlay
        normalized = False
        if overlay_sha256 and digest != overlay_sha256 and b'\r\n' in raw:
            # A Windows checkout with core.autocrlf=true rewrites the patch's
            # line endings, but REGISTRY.json pins the digest of the LF blob.
            # Apply the normalized bytes instead of failing the overlay guard.
            lf = raw.replace(b'\r\n', b'\n')
            if sha256_bytes(lf) == overlay_sha256:
                digest = overlay_sha256
                apply_patch = dest.parent / (dest.name + '.overlay.patch')
                apply_patch.write_bytes(lf)
                normalized = True
        if overlay_sha256 and digest != overlay_sha256:
            raise DriverError(
                f'overlay digest mismatch: expected {overlay_sha256}, got {digest}')
        check = subprocess.run(
            ['git', '-c', 'core.autocrlf=false', 'apply', '--check', str(apply_patch)],
            cwd=dest, text=True, capture_output=True,
            env=dict(os.environ, GIT_CEILING_DIRECTORIES=str(dest.parent)))
        if check.returncode != 0:
            raise DriverError('overlay does not apply to the clean source: ' +
                              check.stderr.strip())
        applied = subprocess.run(
            ['git', '-c', 'core.autocrlf=false', 'apply', str(apply_patch)],
            cwd=dest, text=True, capture_output=True,
            env=dict(os.environ, GIT_CEILING_DIRECTORIES=str(dest.parent)))
        if applied.returncode != 0 or 'Skipped patch' in applied.stderr:
            raise DriverError('overlay application failed: ' +
                              (applied.stderr.strip() or f'rc={applied.returncode}'))
        files = []
        for rel in _patch_paths(overlay):
            target = dest / rel
            if not target.is_file():
                raise DriverError(f'overlay did not produce {rel}')
            files.append({'path': rel, 'bytes': target.stat().st_size,
                          'sha256': sha256_file(target)})
        info['overlay'] = {
            'path': str(overlay),
            'applied_patch': str(apply_patch),
            'sha256': digest,
            'bytes': apply_patch.stat().st_size,
            'worktree_bytes': overlay.stat().st_size,
            'normalized_line_endings': normalized,
            'files': files,
            'scope': 'isolated source copy only; the product checkout is unchanged',
        }
    return info


# ---------------------------------------------------------------------------
# Android binary manifest (AXML) reader
# ---------------------------------------------------------------------------

def _u16(data, off):
    if off + 2 > len(data):
        raise DriverError('truncated binary XML')
    return struct.unpack_from('<H', data, off)[0]


def _u32(data, off):
    if off + 4 > len(data):
        raise DriverError('truncated binary XML')
    return struct.unpack_from('<I', data, off)[0]


def _pool_strings(data, chunk, header_size):
    count = _u32(data, chunk + 8)
    flags = _u32(data, chunk + 16)
    start = chunk + _u32(data, chunk + 20)
    table = chunk + header_size
    utf8 = bool(flags & 0x100)
    out = []
    for i in range(count):
        off = start + _u32(data, table + 4 * i)
        if utf8:
            n = data[off]
            off += 1
            if n & 0x80:
                n = ((n & 0x7f) << 8) | data[off]
                off += 1
            # A UTF-8 pool string carries a second, UTF-16 length prefix.
            utf16_len = data[off]
            off += 1
            if utf16_len & 0x80:
                off += 1
            out.append(data[off:off + n].decode('utf-8', 'replace'))
        else:
            n = _u16(data, off)
            off += 2
            out.append(data[off:off + 2 * n].decode('utf-16-le', 'replace'))
    return out


def parse_axml_manifest(data):
    """Read package/versionCode/versionName from a binary AndroidManifest.xml."""
    if len(data) < 8 or _u16(data, 0) != 0x0003:
        raise DriverError('not a binary XML manifest')
    strings = []
    found = {}
    off = 8
    while off + 8 <= len(data):
        kind = _u16(data, off)
        header = _u16(data, off + 2)
        size = _u32(data, off + 4)
        if size < 8 or off + size > len(data):
            raise DriverError('invalid binary XML chunk size')
        if kind == 0x0001:
            strings = _pool_strings(data, off, header)
        elif kind == 0x0102 and strings:
            name_idx = _u32(data, off + 20)
            name = strings[name_idx] if name_idx < len(strings) else ''
            if name == 'manifest':
                attr_start = _u16(data, off + 24)
                attr_size = _u16(data, off + 26)
                attr_count = _u16(data, off + 28)
                base = off + 16 + attr_start
                for i in range(attr_count):
                    p = base + i * attr_size
                    if p + 20 > len(data):
                        raise DriverError('truncated binary XML attribute')
                    raw = _u32(data, p + 8)
                    dtype = data[p + 15]
                    value = _u32(data, p + 16)
                    if raw != 0xFFFFFFFF and raw < len(strings):
                        text = strings[raw]
                    elif dtype == 0x03 and value < len(strings):
                        text = strings[value]
                    elif dtype in (0x10, 0x11):
                        text = struct.unpack('<i', struct.pack('<I', value))[0] if dtype == 0x10 else value
                    else:
                        text = None
                    attr_name = strings[_u32(data, p + 4)] if _u32(data, p + 4) < len(strings) else ''
                    if attr_name in ('versionCode', 'versionName', 'package') and text is not None:
                        found[attr_name] = text
        off += size
    if 'versionCode' not in found or 'versionName' not in found:
        raise DriverError('binary XML manifest has no versionCode/versionName')
    return {
        'package': found.get('package'),
        'version_code': int(found['versionCode']),
        'version_name': found['versionName'],
    }


# ---------------------------------------------------------------------------
# executable header inspection (no lipo/file dependency)
# ---------------------------------------------------------------------------

def macho_or_pe_archs(data):
    """Return {'arm64','x64','arm','i386'} for known Mach-O or PE input."""
    archs = set()
    if len(data) >= 28 and struct.unpack_from('<I', data, 0)[0] == 0xfeedfacf:
        cpu = struct.unpack_from('<I', data, 4)[0]
        if cpu == 0x0100000c:
            archs.add('arm64')
        elif cpu == 0x01000007:
            archs.add('x64')
        elif cpu == 0x0000000c:
            archs.add('arm')
        # Unknown CPU types stay unknown; they must not be reported as x64.
        return archs
    if len(data) >= 8 and struct.unpack_from('>I', data, 0)[0] == 0xcafebabe:
        count = struct.unpack_from('>I', data, 4)[0]
        for i in range(min(count, 8)):
            cpu = struct.unpack_from('>I', data, 8 + 20 * i)[0] & 0xffffffff
            arm = cpu & 0x00ffffff
            if cpu & 0x01000000 and arm == 12:
                archs.add('arm64')
            elif cpu & 0x01000000 and arm == 7:
                archs.add('x64')
        return archs
    machine = pe_machine(data)
    if machine is not None:
        if machine == 0xaa64:
            archs.add('arm64')
        elif machine == 0x8664:
            archs.add('x64')
        elif machine == 0x01c4:
            archs.add('arm')
        elif machine == 0x014c:
            archs.add('i386')
    return archs


def pe_machine(data):
    """Return IMAGE_FILE_MACHINE from a PE file, or None."""
    if len(data) < 0x40 or data[:2] != b'MZ':
        return None
    pe = struct.unpack_from('<I', data, 0x3c)[0]
    if pe + 6 > len(data) or struct.unpack_from('<I', data, pe)[0] != 0x00004550:
        return None
    return struct.unpack_from('<H', data, pe + 4)[0]


def verify_windows_installer(path, allow_bootstrap=('i386', 'x64')):
    """Inno Setup's bootstrap is usually PE32 i386 even for an x64 payload."""
    path = Path(path)
    if not path.is_file():
        raise DriverError(f'installer is missing: {path}')
    data = path.read_bytes()
    machine = pe_machine(data)
    if machine is None:
        raise DriverError(f'{path.name}: not a PE file')
    names = {0x014c: 'i386', 0x8664: 'x64', 0xaa64: 'arm64'}
    name = names.get(machine)
    if name is None:
        raise DriverError(f'{path.name}: unknown PE machine {machine!r}')
    if name not in allow_bootstrap:
        raise DriverError(f'{path.name}: bootstrap {name} is not accepted; '
                          f'allowed {sorted(allow_bootstrap)}')
    return {'kind': 'windows-installer', 'sha256': sha256_file(path),
            'bootstrap_machine': name, 'machine': hex(machine),
            'note': 'hashed and PE-checked; never executed', 'status': 'verified'}


# ---------------------------------------------------------------------------
# package self-checks that call the supplied SDK tools
# ---------------------------------------------------------------------------

def find_apksigner(args):
    explicit = getattr(args, 'apksigner', None)
    if explicit:
        if not Path(explicit).is_file():
            raise DriverError(f'apksigner is missing: {explicit}')
        return str(explicit)
    android_home = getattr(args, 'android_home', None) or os.environ.get('ANDROID_HOME')
    if android_home:
        build_tools = Path(android_home) / 'build-tools'
        if build_tools.is_dir():
            names = ('apksigner.bat', 'apksigner') if os.name == 'nt' else ('apksigner',)
            for version in sorted(build_tools.iterdir(), reverse=True):
                for name in names:
                    candidate = version / name
                    if candidate.is_file():
                        return str(candidate)
    found = shutil.which('apksigner')
    if found:
        return found
    raise DriverError('apksigner not found; pass --apksigner or --android-home with build-tools')


def parse_apksigner_certs(text):
    match = re.search(
        r'certificate SHA-256 digest:\s*([0-9A-Fa-f:]{64,})', text)
    if not match:
        raise DriverError('apksigner output has no Signer #1 certificate SHA-256 digest')
    return match.group(1).replace(':', '').lower()


def verify_apk_signature(path, apksigner, env=None):
    cmd = [str(apksigner), 'verify', '--print-certs', str(path)]
    if os.name == 'nt' and str(apksigner).lower().endswith(('.bat', '.cmd')):
        cmd = ['cmd', '/c', *cmd]
    proc = subprocess.run(cmd, text=True, capture_output=True, env=env)
    if proc.returncode != 0:
        raise DriverError(f'{Path(path).name}: apksigner verify failed: {proc.stderr.strip()}')
    return parse_apksigner_certs(proc.stdout + proc.stderr)


def desktop_xray_recipe(native_dir=NATIVE_XRAY_CLI):
    return runpy.run_path(str(Path(native_dir) / 'build.py'))['desktop_recipe']()


def validate_desktop_xray_receipt(binary, receipt_path, native_dir=NATIVE_XRAY_CLI):
    """Accept a cross-built Windows CLI only with a receipt for the pinned recipe."""
    binary = Path(binary)
    receipt_path = Path(receipt_path)
    if not binary.is_file() or not receipt_path.is_file():
        raise DriverError('both --desktop-xray-bin and --desktop-xray-receipt are required')
    recipe = desktop_xray_recipe(native_dir)
    receipt = json.loads(receipt_path.read_text())
    digest = sha256_file(binary)
    recorded_sha = (receipt.get('sha256') or receipt.get('output_sha256')
                    or receipt.get('binary_sha256'))
    recorded_bytes = (receipt.get('bytes') if receipt.get('bytes') is not None
                      else receipt.get('output_bytes'))
    if recorded_sha != digest or recorded_bytes != binary.stat().st_size:
        raise DriverError(
            f'external Xray receipt does not describe {binary.name}: '
            f'sha256/bytes mismatch')
    commit = (receipt.get('upstream_commit') or receipt.get('commit')
              or receipt.get('xray_commit'))
    if commit != recipe['upstream_commit']:
        raise DriverError(f'external Xray commit {commit} != pinned {recipe["upstream_commit"]}')
    patch = (receipt.get('patch_sha256')
             or receipt.get('portal_measure_patch_sha256'))
    if patch != recipe['patch_sha256']:
        raise DriverError('external Xray receipt patch digest does not match product recipe')
    for key in ('builder', 'upstream_version', 'recipe_sha256'):
        if receipt.get(key) != recipe[key]:
            raise DriverError(f'external Xray receipt {key} does not match product recipe')
    toolchain = receipt.get('toolchain')
    if recipe['go'] not in str(toolchain).split():
        raise DriverError(f'external Xray toolchain {toolchain} != {recipe["go"]}')
    target = receipt.get('target') if isinstance(receipt.get('target'), dict) else receipt
    goos = target.get('goos') or target.get('os')
    goarch = target.get('goarch') or target.get('arch')
    if (goos, goarch) != ('windows', 'amd64'):
        raise DriverError(f'external Xray target {goos}/{goarch} != windows/amd64')
    data = binary.read_bytes()
    if data[:2] != b'MZ' or macho_or_pe_archs(data) != {'x64'}:
        raise DriverError('external Xray binary is not a windows/amd64 PE executable')
    if b'portal-xray-ping-v2' not in data:
        raise DriverError('external Xray binary lacks Portal HTTPing/fallback support')
    return {'path': str(binary), 'sha256': digest, 'bytes': binary.stat().st_size,
            'upstream_commit': commit, 'patch_sha256': recipe['patch_sha256'],
            'recipe_sha256': recipe['recipe_sha256'], 'toolchain': toolchain,
            'goos': goos, 'goarch': goarch,
            'receipt': str(receipt_path),
            'receipt_sha256': sha256_file(receipt_path)}


def wrap_batch(executable, args, is_windows):
    exe = str(executable)
    if is_windows and exe.lower().endswith(('.bat', '.cmd')):
        return ['cmd', '/c', exe, *map(str, args)]
    return [exe, *map(str, args)]


def dart_argv(args, *tail):
    return wrap_batch(args.dart, tail, os.name == 'nt')


# ---------------------------------------------------------------------------
# package guards
# ---------------------------------------------------------------------------

def _libxray_expectation(libxray_sha256, abi):
    if isinstance(libxray_sha256, dict):
        return libxray_sha256[abi]
    return libxray_sha256


def verify_apk(path, abi, libxray_sha256, version, patch, allow_dev_package=False):
    """Validate ABI set, custom Xray hash and version identity of one APK."""
    path = Path(path)
    if not path.is_file():
        raise DriverError(f'APK is missing: {path}')
    try:
        with zipfile.ZipFile(path) as z:
            names = z.namelist()
            if 'AndroidManifest.xml' not in names:
                raise DriverError(f'{path.name}: AndroidManifest.xml is missing')
            if 'classes.dex' not in names:
                raise DriverError(f'{path.name}: classes.dex is missing')
            manifest = parse_axml_manifest(z.read('AndroidManifest.xml'))
            lib_dirs = sorted({n.split('/')[1] for n in names
                               if n.startswith('lib/') and len(n.split('/')) >= 3})
            expected = list(ANDROID_ABIS) if abi == 'universal' else [abi]
            if lib_dirs != sorted(expected):
                raise DriverError(f'{path.name}: abi set {lib_dirs} != {sorted(expected)}')
            hashes = {}
            for a in expected:
                member = f'lib/{a}/libxray.so'
                if member not in names:
                    raise DriverError(f'{path.name}: missing {member}')
                digest = sha256_bytes(z.read(member))
                want = _libxray_expectation(libxray_sha256, a)
                if digest != want:
                    raise DriverError(f'{path.name}: {member} hash {digest} != {want}')
                hashes[a] = digest
                for required in ('libapp.so', 'libclash.so'):
                    if f'lib/{a}/{required}' not in names:
                        raise DriverError(f'{path.name}: missing lib/{a}/{required}')
    except zipfile.BadZipFile as exc:
        raise DriverError(f'{path.name}: not a ZIP/APK: {exc}') from exc
    expected_package = EXPECTED_ANDROID_PACKAGE + ('.dev' if allow_dev_package else '')
    if manifest['package'] != expected_package:
        raise DriverError(
            f"{path.name}: package {manifest['package']} != {expected_package}")
    if manifest['version_name'] != version:
        raise DriverError(f"{path.name}: versionName {manifest['version_name']} != {version}")
    if manifest['version_code'] % 1000 != patch:
        raise DriverError(
            f"{path.name}: versionCode {manifest['version_code']} patch suffix "
            f"{manifest['version_code'] % 1000} != {patch}")
    return {'kind': 'apk', 'abi': abi, 'abis': expected,
            'version_name': manifest['version_name'],
            'version_code': manifest['version_code'],
            'package': manifest['package'],
            'libxray_sha256': hashes, 'status': 'verified'}


def verify_windows_bundle(bundle, xray_sha256, expected_core_sha256=None):
    bundle = Path(bundle)
    core = bundle / 'FlClashCore.exe'
    helper = bundle / 'PortalHelperService.exe'
    xray = bundle / 'xray.exe'
    app = bundle / 'Portal.exe'
    for path in (app, core, helper, xray):
        if not path.is_file():
            raise DriverError(f'Windows bundle is missing {path.name}')
    core_sha = sha256_file(core)
    manifest = bundle / 'manifest.json'
    if not manifest.is_file():
        raise DriverError('Windows bundle is missing manifest.json')
    recorded = json.loads(manifest.read_text()).get('coreSha256')
    if recorded != core_sha:
        raise DriverError(f'manifest coreSha256 {recorded} != built core {core_sha}')
    if expected_core_sha256 and core_sha != expected_core_sha256:
        raise DriverError(f'core hash {core_sha} != expected {expected_core_sha256}')
    if sha256_file(xray) != xray_sha256:
        raise DriverError(f'xray.exe hash {sha256_file(xray)} != compiled {xray_sha256}')
    if 'x64' not in macho_or_pe_archs(core.read_bytes()):
        raise DriverError('FlClashCore.exe is not x86_64')
    if 'x64' not in macho_or_pe_archs(xray.read_bytes()):
        raise DriverError('xray.exe is not x86_64')
    return {'kind': 'windows-bundle', 'core_sha256': core_sha,
            'helper_sha256': sha256_file(helper), 'xray_sha256': xray_sha256,
            'manifest_core_sha256': recorded, 'status': 'verified'}


def verify_windows_zip(path, native_hashes):
    path = Path(path)
    try:
        with zipfile.ZipFile(path) as z:
            names = {n.replace('\\', '/') for n in z.namelist()}
            for member, digest in native_hashes.items():
                if member not in names:
                    raise DriverError(f'{path.name}: missing {member}')
                got = sha256_bytes(z.read(member))
                if got != digest:
                    raise DriverError(f'{path.name}: {member} hash {got} != {digest}')
    except zipfile.BadZipFile as exc:
        raise DriverError(f'{path.name}: not a ZIP: {exc}') from exc
    return {'kind': 'windows-zip', 'entries': sorted(native_hashes),
            'hashes': dict(native_hashes), 'status': 'verified'}


def verify_macos_bundle(src, arch, version, xray_sha256):
    products = Path(src) / 'build/macos/Build/Products/Release'
    apps = sorted(p for p in products.glob('*.app') if p.is_dir())
    if not apps:
        raise DriverError('macOS bundle was not produced')
    app = apps[0]
    info_plist = app / 'Contents/Info.plist'
    if not info_plist.is_file():
        raise DriverError('macOS bundle has no Info.plist')
    got_version = subprocess.check_output(
        ['plutil', '-extract', 'CFBundleShortVersionString', 'raw', str(info_plist)],
        text=True).strip()
    if got_version != version:
        raise DriverError(f'macOS bundle version {got_version} != {version}')
    xray = app / 'Contents/MacOS/xray'
    core = app / 'Contents/MacOS/FlClashCore'
    for path in (xray, core):
        if not path.is_file():
            raise DriverError(f'macOS bundle is missing {path.name}')
    want = 'arm64' if arch == 'arm64' else 'x64'
    if want not in macho_or_pe_archs(xray.read_bytes()):
        raise DriverError(f'bundled xray is not {want}')
    if want not in macho_or_pe_archs(core.read_bytes()):
        raise DriverError(f'bundled FlClashCore is not {want}')
    return {'kind': 'macos-app', 'app': str(app), 'version': got_version,
            'xray_sha256_at_build': xray_sha256,
            'xray_sha256_in_bundle': sha256_file(xray),
            'core_sha256_in_bundle': sha256_file(core),
            'note': 'ad-hoc signing rewrites the nested executable after this guard',
            'status': 'verified'}


def parse_codesign_info(text):
    info = {'authorities': [], 'signature': None, 'team': None}
    for line in text.splitlines():
        if line.startswith('Authority='):
            info['authorities'].append(line.split('=', 1)[1].strip())
        elif line.startswith('Signature='):
            info['signature'] = line.split('=', 1)[1].strip()
        elif line.startswith('TeamIdentifier='):
            info['team'] = line.split('=', 1)[1].strip()
    return info


def codesign_info(app):
    verify = subprocess.run(['codesign', '--verify', '--deep', '--strict', str(app)],
                            text=True, capture_output=True)
    if verify.returncode != 0:
        raise DriverError(f'{app}: codesign verification failed: {verify.stderr.strip()}')
    detail = subprocess.run(['codesign', '-dv', '--verbose=4', str(app)],
                            text=True, capture_output=True)
    text = (detail.stdout or '') + (detail.stderr or '')
    info = parse_codesign_info(text)
    if not info['signature'] and not info['authorities']:
        raise DriverError(f'{app}: codesign produced no signature information')
    return info


def verify_macos_dmg(path, arch, version, xray_sha256=None,
                     signature_mode=None, developer_id=None):
    """Mount the final DMG read-only and inspect the app that ships in it."""
    path = Path(path)
    if host_platform.system() != 'Darwin':
        raise DriverError('macOS DMG verification must run on macOS')
    if not path.is_file():
        raise DriverError(f'DMG is missing: {path}')
    mount = Path(tempfile.mkdtemp(prefix='portal-dmg-verify-'))
    attached = False
    try:
        proc = subprocess.run(['hdiutil', 'attach', '-readonly', '-nobrowse',
                               '-mountpoint', str(mount), str(path)],
                              text=True, capture_output=True)
        if proc.returncode != 0:
            raise DriverError(f'{path.name}: hdiutil attach failed: {proc.stderr.strip()}')
        attached = True
        apps = sorted(p for p in mount.glob('*.app') if p.is_dir())
        app = mount / 'Portal.app'
        if not app.is_dir():
            if not apps:
                raise DriverError(f'{path.name}: no .app in DMG')
            app = apps[0]
        plist = app / 'Contents/Info.plist'
        if not plist.is_file():
            raise DriverError(f'{path.name}: app has no Info.plist')
        got = subprocess.check_output(
            ['plutil', '-extract', 'CFBundleShortVersionString', 'raw', str(plist)],
            text=True).strip()
        if got != version:
            raise DriverError(f'{path.name}: app version {got} != {version}')
        want = 'arm64' if arch == 'arm64' else 'x64'
        macos = app / 'Contents/MacOS'
        binaries = {'Portal': macos / 'Portal', 'FlClashCore': macos / 'FlClashCore',
                    'xray': macos / 'xray'}
        for name, binary in binaries.items():
            if not binary.is_file():
                raise DriverError(f'{path.name}: app is missing Contents/MacOS/{name}')
            if want not in macho_or_pe_archs(binary.read_bytes()):
                raise DriverError(f'{path.name}: {name} is not {want}')
        info = codesign_info(app)
        if signature_mode == 'adhoc' and info['signature'] != 'adhoc':
            raise DriverError(f'{path.name}: expected ad-hoc signature, got {info}')
        if signature_mode == 'developer-id':
            if info['signature'] == 'adhoc' or not info['authorities']:
                raise DriverError(f'{path.name}: expected Developer ID signature, got {info}')
            if developer_id and not any(developer_id in a for a in info['authorities']):
                raise DriverError(f'{path.name}: Developer ID does not match {developer_id}')
        return {'kind': 'macos-dmg', 'arch': arch, 'version': got,
                'signature': info['signature'], 'authorities': info['authorities'],
                'signature_mode': signature_mode, 'developer_id': developer_id,
                'team': info['team'],
                'xray_sha256_at_build': xray_sha256,
                'xray_sha256_in_dmg': sha256_file(binaries['xray']),
                'status': 'verified'}
    finally:
        if attached:
            for _ in range(3):
                detach = subprocess.run(['hdiutil', 'detach', str(mount)],
                                        text=True, capture_output=True)
                if detach.returncode == 0:
                    break
                time.sleep(1)
            else:
                subprocess.run(['hdiutil', 'detach', '-force', str(mount)],
                               text=True, capture_output=True)


def verify_receipt(output):
    """Recompute every hash in RECEIPTS.json and every alias copy."""
    output = Path(output)
    receipt_file = output / 'RECEIPTS.json'
    if not receipt_file.is_file():
        raise DriverError(f'receipt is missing: {receipt_file}')
    receipt = json.loads(receipt_file.read_text())
    if not receipt.get('artifacts'):
        raise DriverError('receipt lists no artifacts; refusing to verify an empty build')
    sums = {}
    sums_file = output / 'SHA256SUMS'
    if not sums_file.is_file():
        raise DriverError(f'checksum file is missing: {sums_file}')
    for line in sums_file.read_text().splitlines():
        if line.strip():
            digest, name = line.split(None, 1)
            sums[name.strip()] = digest
    for artifact in receipt.get('artifacts', []):
        path = output / artifact['name']
        if not path.is_file():
            raise DriverError(f'artifact is missing: {artifact["name"]}')
        got = sha256_file(path)
        if got != artifact['sha256']:
            raise DriverError(
                f'hash mismatch for {artifact["name"]}: {got} != {artifact["sha256"]}')
        if sums.get(artifact['name']) != got:
            raise DriverError(f'SHA256SUMS mismatch for {artifact["name"]}')
        for alias in artifact.get('aliases', []):
            alias_path = output / alias
            if not alias_path.is_file():
                raise DriverError(f'alias is missing: {alias}')
            if sha256_file(alias_path) != artifact['sha256']:
                raise DriverError(f'hash mismatch for alias {alias}')
            if sums.get(alias) != artifact['sha256']:
                raise DriverError(f'SHA256SUMS mismatch for alias {alias}')
    return {'artifacts': len(receipt.get('artifacts', [])),
            'aliases': sum(len(a.get('aliases', [])) for a in receipt.get('artifacts', [])),
            'status': 'verified'}


def verify_artifacts(output, apksigner=None, env=None):
    """Re-run the platform guards recorded in the receipt, from the copies only."""
    output = Path(output)
    receipt = json.loads((output / 'RECEIPTS.json').read_text())
    if not receipt.get('artifacts'):
        raise DriverError('receipt lists no artifacts; refusing to verify an empty build')
    checked = []
    for artifact in receipt.get('artifacts', []):
        path = output / artifact['name']
        v = artifact.get('verification') or {}
        kind = v.get('kind')
        if kind == 'apk':
            verify_apk(path, abi=v['abi'], libxray_sha256=v['libxray_sha256'],
                       version=receipt['version'], patch=receipt['patch'],
                       allow_dev_package=bool(v.get('allow_dev_package')))
            expected = v.get('signing_cert_sha256')
            if not expected:
                raise DriverError(f'{path.name}: receipt has no signing certificate digest')
            if not apksigner:
                raise DriverError(f'{path.name}: apksigner is required to repeat the signing guard')
            got = verify_apk_signature(path, apksigner, env=env)
            if got != expected:
                raise DriverError(f'{path.name}: signing cert {got} != {expected}')
        elif kind == 'windows-zip':
            verify_windows_zip(path, v['hashes'])
        elif kind == 'windows-installer':
            verify_windows_installer(path)
        elif kind == 'macos-dmg':
            verify_macos_dmg(path, v['arch'], receipt['version'],
                             v.get('xray_sha256_at_build'),
                             signature_mode=v.get('signature_mode'),
                             developer_id=v.get('developer_id'))
        elif kind == 'macos-app':
            # The DMG is opaque without mounting it; its hash is checked separately.
            if path.stat().st_size == 0:
                raise DriverError(f'{path.name}: empty DMG')
        checked.append(artifact['name'])
    return {'artifacts': checked, 'status': 'verified'}


# ---------------------------------------------------------------------------
# command recipes
# ---------------------------------------------------------------------------

def libxray_invocation(abi, native_dir, ndk, source, output, go, python=None):
    driver = Path(native_dir) / 'build.py'
    return [python or sys.executable, str(driver), '--target', 'android', '--abi', abi,
            '--output', str(output), '--ndk', str(ndk),
            '--source', str(source), '--go', str(go)]


def desktop_xray_invocation(native_dir, source, output, go, python=None):
    driver = Path(native_dir) / 'build.py'
    return [python or sys.executable, str(driver), '--target', 'desktop',
            '--source', str(source), '--output', str(output), '--go', str(go),
            '--receipt']


def android_setup_invocations(src, dart):
    src = Path(src)
    base = [str(dart), str(src / 'setup.dart'), 'android', '--env', 'stable']
    return [
        {'label': 'android.setup.multi-abi', 'arch': None, 'cwd': str(src),
         'cmd': list(base)},
        {'label': 'android.setup.arm64-per-arch', 'arch': 'arm64', 'cwd': str(src),
         'cmd': list(base) + ['--arch', 'arm64']},
    ]


def plan_steps(platform, repo, work, xray_source, ndk, dart, archs=('arm64', 'amd64')):
    repo, work = Path(repo), Path(work)
    steps = [{'label': 'source.prepare', 'detail': 'git archive HEAD -> unique work copy'}]
    if platform in ('android', 'all'):
        steps += [{'label': f'android.libxray.{abi}', 'detail': 'native/xray/build.py --target android'}
                  for abi in ANDROID_ABIS]
        steps += [{'label': 'android.setup.multi-abi', 'detail': 'setup.dart android --env stable'},
                  {'label': 'android.setup.arm64-per-arch', 'detail': 'setup.dart android --env stable --arch arm64'}]
        steps += [{'label': 'android.verify', 'detail': 'APK ABI set, version, libxray hash'},
                  {'label': 'android.aliases', 'detail': 'Portal*.apk published names'}]
    if platform in ('macos', 'all'):
        for arch in archs:
            steps += [{'label': f'macos.xray.{arch}', 'detail': 'native/xray/build.py --target desktop (GOOS=darwin GOARCH=' + arch + ')'},
                      {'label': f'macos.core.{arch}', 'detail': 'cross-arch core when the hook skips'},
                      {'label': f'macos.setup.{arch}', 'detail': 'setup.dart macos --env stable --arch ' + arch},
                      {'label': f'macos.verify.{arch}', 'detail': 'Info.plist, Mach-O arch, xray presence'}]
    if platform in ('windows', 'all'):
        steps += [{'label': 'windows.source.overlay', 'detail': 'pipeline/0.7.84/overlays/windows-stage.patch only in isolated copy'},
                  {'label': 'windows.xray.amd64', 'detail': 'native/xray/build.py --target desktop (GOOS=windows GOARCH=amd64), or validated bin+receipt'},
                  {'label': 'windows.setup', 'detail': 'setup.dart windows --env stable --targets zip,exe'},
                  {'label': 'windows.verify', 'detail': 'core hash, manifest, helper, zip entries'},
                  {'label': 'windows.aliases', 'detail': 'Portal.exe, Portal_Win_x64.exe, Portal_Win_x64.zip'}]
    assert steps
    return steps


# ---------------------------------------------------------------------------
# execution context
# ---------------------------------------------------------------------------

class Executor:
    def __init__(self, log_path):
        self.log_path = Path(log_path)
        self.log_path.parent.mkdir(parents=True, exist_ok=True)
        self.n = 0

    def _open(self):
        return open(self.log_path, 'a', encoding='utf-8')

    def run(self, cmd, cwd=None, env=None, label=''):
        self.n += 1
        cmd = [str(x) for x in cmd]
        with self._open() as log:
            log.write(f'\n=== [{self.n}] {label}\n$ {" ".join(cmd)}\n')
            log.flush()
            try:
                proc = subprocess.run(cmd, cwd=str(cwd) if cwd else None, env=env,
                                      stdout=log, stderr=subprocess.STDOUT)
            except OSError as exc:
                raise DriverError(f'{label or cmd[0]} could not start: {exc}') from exc
            log.write(f'=== rc={proc.returncode}\n')
        if proc.returncode != 0:
            tail = '\n'.join(self.log_path.read_text(errors='replace').splitlines()[-30:])
            raise DriverError(f'{label or cmd[0]} failed (rc={proc.returncode}); log:\n{tail}')
        return proc.returncode

    def capture(self, cmd, cwd=None, env=None):
        try:
            proc = subprocess.run([str(x) for x in cmd], cwd=str(cwd) if cwd else None,
                                  env=env, text=True, capture_output=True)
        except OSError as exc:
            raise DriverError(f'{" ".join(map(str, cmd))} could not start: {exc}') from exc
        if proc.returncode != 0:
            raise DriverError(f'{" ".join(map(str, cmd))} failed: {proc.stderr.strip()}')
        return proc.stdout.strip()


def _prepend_path(env, *paths):
    values = [str(p) for p in paths if p]
    env['PATH'] = os.pathsep.join(values + [env.get('PATH', '')])


def base_env(args, platform_name):
    env = os.environ.copy()
    go = Path(args.go)
    if go.parent != Path('.'):
        _prepend_path(env, go.parent)
    if args.flutter:
        _prepend_path(env, Path(args.flutter).parent)
    env['GOPROXY'] = 'off'
    env['GOTOOLCHAIN'] = 'local'
    env['GOWORK'] = 'off'
    env['GOFLAGS'] = ''
    env['CARGO_NET_OFFLINE'] = 'true'
    env['GOMAXPROCS'] = args.gomaxprocs
    env['PORTAL_PATCH'] = str(args.patch)
    env['PORTAL_VERSION_NAME'] = args.version
    if args.java_home:
        env['JAVA_HOME'] = str(args.java_home)
    if args.android_home:
        env['ANDROID_HOME'] = env['ANDROID_SDK_ROOT'] = str(args.android_home)
    if args.ndk:
        env['ANDROID_NDK_HOME'] = env['ANDROID_NDK_ROOT'] = str(args.ndk)
    if args.android_user_home:
        env['ANDROID_USER_HOME'] = str(args.android_user_home)
    if args.gradle_home:
        env['GRADLE_USER_HOME'] = str(args.gradle_home)
    if args.pub_cache:
        env['PUB_CACHE'] = str(args.pub_cache)
    env['GRADLE_OPTS'] = f'-Dorg.gradle.workers.max={args.gomaxprocs} -Dorg.gradle.parallel=false -Xmx4g'
    if platform_name == 'android':
        if args.allow_debug_sign:
            env.pop('PORTAL_SIGNING_KEYSTORE_PATH', None)
            env.pop('PORTAL_SIGNING_PROPERTIES_PATH', None)
        else:
            env['PORTAL_SIGNING_KEYSTORE_PATH'] = str(args.keystore)
            env['PORTAL_SIGNING_PROPERTIES_PATH'] = str(args.signing_properties)
    if platform_name == 'macos':
        env.pop('APPLE_DEVELOPER_ID', None)
        env.pop('PORTAL_ALLOW_UNSIGNED', None)
        if args.apple_developer_id:
            env['APPLE_DEVELOPER_ID'] = args.apple_developer_id
        if args.allow_unsigned:
            env['PORTAL_ALLOW_UNSIGNED'] = '1'
    return env


def flutter_argv(args, *tail):
    exe = str(args.flutter or 'flutter')
    if os.name == 'nt':
        return ['cmd', '/c', exe, *tail]
    return [exe, *tail]


def check_toolchain(args, executor, platform_name):
    versions = {}
    if platform_name in ('android', 'macos', 'windows') and not args.flutter:
        raise DriverError('Flutter executable not found; pass --flutter')
    go_line = executor.capture([args.go, 'version'])
    versions['go'] = go_line
    if EXPECTED_GO not in go_line:
        # The Windows host is documented with Go 1.27.0 (the module's own floor).
        # The Windows Xray binary is supplied separately with a 1.27.4 receipt.
        windows_ok = platform_name == 'windows' and 'go1.27.' in go_line
        msg = f'Go {EXPECTED_GO} is required; found: {go_line}'
        if not windows_ok:
            if not args.allow_toolchain_drift:
                raise DriverError(msg)
            print('warning: ' + msg)
    if args.flutter:
        try:
            flutter_json = json.loads(executor.capture(flutter_argv(args, '--version', '--machine')))
            versions['flutter'] = flutter_json.get('frameworkVersion') or flutter_json.get('flutterVersion')
        except (DriverError, ValueError):
            versions['flutter'] = executor.capture(flutter_argv(args, '--version')).splitlines()[0]
        if versions['flutter'] and not str(versions['flutter']).startswith(EXPECTED_FLUTTER_SERIES):
            msg = f"Flutter {EXPECTED_FLUTTER_SERIES}x is expected; found {versions['flutter']}"
            if not args.allow_toolchain_drift:
                raise DriverError(msg)
            print('warning: ' + msg)
    if args.ndk:
        props = Path(args.ndk) / 'source.properties'
        if not props.is_file():
            raise DriverError(f'NDK source.properties is missing: {props}')
        text = props.read_text(errors='replace')
        if f'Pkg.Revision = {EXPECTED_NDK}' not in text:
            msg = f'NDK {EXPECTED_NDK} is required; {props} does not declare it'
            if not args.allow_toolchain_drift:
                raise DriverError(msg)
            print('warning: ' + msg)
        versions['ndk'] = EXPECTED_NDK if f'Pkg.Revision = {EXPECTED_NDK}' in text else 'unknown'
    if args.java_home:
        java = Path(args.java_home) / 'bin/java'
        if java.is_file():
            out = subprocess.run([str(java), '-version'], text=True, capture_output=True)
            versions['java'] = (out.stderr or out.stdout).strip().splitlines()[0]
            if '17' not in versions['java'] and not args.allow_toolchain_drift:
                raise DriverError(f'JDK 17 is required; found {versions["java"]}')
    if platform_name == 'windows':
        try:
            rust = executor.capture(['rustc', '--version'])
        except DriverError:
            rust = ''
        versions['rust'] = rust
        if '1.99.0' not in rust and not args.allow_toolchain_drift:
            raise DriverError(f'Rust 1.99.0 is required for the Windows helper; found: {rust or "rustc not on PATH"}')
    return versions


def absolute_work_path(path):
    """Make a build workspace absolute without resolving SUBST/junction targets.

    Resolving a Windows virtual drive recreates the long physical path that the
    MSBuild path gate is meant to avoid. Other explicit inputs still use resolve().
    """
    return Path(os.path.abspath(os.fspath(path)))


def create_run(args, platform_name):
    work = absolute_work_path(args.work)
    run_id = args.run_id or f'{platform_name}-{time.strftime("%Y%m%d-%H%M%S")}-{os.getpid()}'
    run = work / run_id
    # MSBuild still emits MAX_PATH-limited plugin .tlog files even on systems
    # configured for long paths. Refuse a risky root before spending build time.
    if (platform_name == 'windows' or
            (platform_name == 'all' and host_platform.system() == 'Windows')):
        if len(str(run / 'source-windows')) > 40:
            raise DriverError(r'Windows needs a short workspace: use --work C:\p --run-id w1')
    work.mkdir(parents=True, exist_ok=True)
    if run.exists():
        raise DriverError(f'run directory already exists: {run} (choose --run-id)')
    run.mkdir(parents=True)
    return run


def normalize_args(args):
    """Resolve explicit tool/signing paths once; never invent a builder-home path."""
    args.repo = Path(args.repo).resolve()
    args.work = absolute_work_path(args.work)
    for name in ('xray_source', 'ndk', 'java_home', 'android_home',
                 'android_user_home', 'gradle_home', 'pub_cache', 'keystore',
                 'signing_properties', 'flutter', 'apksigner',
                 'desktop_xray_bin', 'desktop_xray_receipt'):
        value = getattr(args, name, None)
        if value:
            setattr(args, name, Path(value).resolve())
    if getattr(args, 'flutter', None) is None:
        found = shutil.which('flutter')
        if found:
            args.flutter = Path(found)
    if args.dart == 'dart' and args.flutter:
        candidate = Path(args.flutter).parent / ('dart.bat' if os.name == 'nt' else 'dart')
        if candidate.is_file():
            args.dart = str(candidate)
    if not shutil.which(args.dart) and not Path(args.dart).is_file():
        raise DriverError(f'Dart executable not found: {args.dart} (use --dart)')
    return args


def pub_get_offline(args, src, env, executor):
    if args.skip_pub_get:
        return
    executor.run(flutter_argv(args, 'pub', 'get', '--offline'), cwd=src, env=env,
                 label='source.pub-get.offline')


# ---------------------------------------------------------------------------
# artifact assembly
# ---------------------------------------------------------------------------

def _copy_artifact(output, source, canonical, aliases, verification):
    output = Path(output)
    source = Path(source)
    dest = output / canonical
    if dest.exists():
        raise DriverError(f'artifact already exists: {dest}')
    shutil.copy2(source, dest)
    digest = sha256_file(dest)
    size = dest.stat().st_size
    for alias in aliases:
        target = output / alias
        if target.exists():
            raise DriverError(f'alias already exists: {target}')
        shutil.copy2(source, target)
    record = {'name': canonical, 'aliases': list(aliases), 'sha256': digest,
              'bytes': size, 'verification': verification}
    return record


def write_receipt(output, receipt):
    output = Path(output)
    json_dump(output / 'RECEIPTS.json', receipt)
    lines = []
    for artifact in receipt.get('artifacts', []):
        lines.append(f'{artifact["sha256"]}  {artifact["name"]}')
        for alias in artifact.get('aliases', []):
            lines.append(f'{artifact["sha256"]}  {alias}')
    (output / 'SHA256SUMS').write_text('\n'.join(sorted(lines)) + '\n')


def _receipt(args, platform_name, source_info, toolchain, artifacts, extra=None):
    receipt = {
        'schema': 1,
        'product': 'Portal',
        'version': args.version,
        'patch': args.patch,
        'platform': platform_name,
        'source': source_info,
        'toolchain': toolchain,
        'inputs': {
            'xray_source': str(Path(args.xray_source).resolve()) if args.xray_source else None,
            'desktop_xray_module': str(NATIVE_XRAY_CLI / 'go.mod'),
            'android_xray_module': str(NATIVE_XRAY_ANDROID / 'go.mod'),
            'signing': {
                'android_keystore_sha256': (sha256_file(args.keystore)
                                            if platform_name == 'android' and not args.allow_debug_sign else None),
                'android_mode': 'debug (not a published build)' if args.allow_debug_sign else 'release',
                'macos': 'developer-id' if args.apple_developer_id else ('adhoc' if args.allow_unsigned else None),
            },
        },
        'artifacts': artifacts,
        'aliases': {alias: a['name'] for a in artifacts for alias in a.get('aliases', [])},
        'limits': LIMITS,
    }
    if extra:
        receipt.update(extra)
    return receipt


def _log_env(executor, args, platform_name, env):
    lines = [f'platform={platform_name}', f'version={args.version}', f'patch={args.patch}']
    for name in ('GOPROXY', 'GOTOOLCHAIN', 'GOWORK', 'CARGO_NET_OFFLINE',
                 'PORTAL_PATCH', 'PORTAL_VERSION_NAME', 'PORTAL_ALLOW_UNSIGNED',
                 'FLUTTER_XCODE_ARCHS', 'ANDROID_NDK_HOME'):
        if name in env:
            lines.append(f'{name}={env[name]}')
    with open(executor.log_path, 'a', encoding='utf-8') as log:
        log.write('=== inputs ===\n' + '\n'.join(lines) + '\n')


# ---------------------------------------------------------------------------
# platform builds
# ---------------------------------------------------------------------------

def build_android(args, run, executor):
    if not args.xray_source or not args.ndk:
        raise DriverError('android requires --xray-source and --ndk')
    if not args.allow_debug_sign:
        for flag, path in (('--keystore', args.keystore),
                           ('--signing-properties', args.signing_properties)):
            if not path or not Path(path).is_file():
                raise DriverError(f'android release signing requires {flag} (or --allow-debug-sign)')
    apksigner = find_apksigner(args)
    src = run / 'source'
    source_info = prepare_source(args.repo, src)
    toolchain = check_toolchain(args, executor, 'android')
    env = base_env(args, 'android')
    _log_env(executor, args, 'android', env)
    pub_get_offline(args, src, env, executor)
    lib_hashes = {}
    for abi in ANDROID_ABIS:
        out = run / 'native' / f'libxray-{abi}'
        executor.run(libxray_invocation(
            abi, src / NATIVE_XRAY_ANDROID.relative_to(ROOT), Path(args.ndk).resolve(),
            Path(args.xray_source).resolve(), out, args.go),
            cwd=src, env=env, label=f'android.libxray.{abi}')
        binary = out / 'libxray.so'
        if not binary.is_file():
            raise DriverError(f'libxray driver produced no {binary}')
        lib_hashes[abi] = sha256_file(binary)
        target = src / 'android/app/src/main/jniLibs' / abi / 'libxray.so'
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(binary, target)
    for inv in android_setup_invocations(src, args.dart):
        executor.run(dart_argv(args, *inv['cmd'][1:]), cwd=src, env=env,
                     label=inv['label'])

    artifacts = []
    public = not args.allow_debug_sign
    certs = set()
    for abi in ANDROID_ABIS:
        canonical = f'Portal-android-{abi}.apk'
        path = src / 'dist' / canonical
        verification = verify_apk(path, abi=abi, libxray_sha256=lib_hashes[abi],
                                  version=args.version, patch=args.patch,
                                  allow_dev_package=args.allow_debug_sign)
        verification['allow_dev_package'] = bool(args.allow_debug_sign)
        cert = verify_apk_signature(path, apksigner, env=env)
        verification['signing_cert_sha256'] = cert
        certs.add(cert)
        artifacts.append(_copy_artifact(args.output, path, canonical,
                                        alias_for(canonical, public), verification))
    canonical = 'Portal-android-universal.apk'
    path = src / 'dist' / canonical
    verification = verify_apk(path, abi='universal', libxray_sha256=lib_hashes,
                              version=args.version, patch=args.patch,
                              allow_dev_package=args.allow_debug_sign)
    verification['allow_dev_package'] = bool(args.allow_debug_sign)
    cert = verify_apk_signature(path, apksigner, env=env)
    verification['signing_cert_sha256'] = cert
    certs.add(cert)
    artifacts.append(_copy_artifact(args.output, path, canonical,
                                    alias_for(canonical, public), verification))
    if len(certs) != 1:
        raise DriverError(f'APK signers differ across variants: {sorted(certs)}')
    receipt = _receipt(args, 'android', source_info, toolchain, artifacts,
                       {'android': {'libxray_sha256': lib_hashes,
                                    'recipe': 'multi-ABI pass + explicit arm64 pass',
                                    'signing_cert_sha256': next(iter(certs))}})
    write_receipt(args.output, receipt)
    return receipt


def build_desktop_core(src, goos, goarch, args, executor, env):
    out = Path(src) / 'libclash' / ('macos' if goos == 'darwin' else 'windows') / 'FlClashCore'
    out.parent.mkdir(parents=True, exist_ok=True)
    core_env = dict(env, GOOS=goos, GOARCH=goarch, CGO_ENABLED='0')
    cmd = [args.go, 'build', '-ldflags=-w -s -X '
           'github.com/metacubex/mihomo/constant.Version=v1.19.34',
           '-tags=with_gvisor', '-o', str(out), './cmd/core']
    executor.run(cmd, cwd=Path(src) / 'core', env=core_env,
                 label=f'core.{goos}.{goarch}')
    return {'path': str(out), 'sha256': sha256_file(out),
            'archs': sorted(macho_or_pe_archs(out.read_bytes()))}


def build_macos(args, run, executor):
    if not args.xray_source:
        raise DriverError('macos requires --xray-source')
    if host_platform.system() != 'Darwin':
        raise DriverError('macOS DMGs must be built on macOS (Xcode is required)')
    if not args.apple_developer_id and not args.allow_unsigned:
        raise DriverError('macOS signing requires --apple-developer-id or --allow-unsigned')
    archs = [a.strip() for a in args.archs.split(',') if a.strip()]
    for arch in archs:
        if arch not in ('arm64', 'amd64'):
            raise DriverError(f'unknown macOS arch: {arch}')
    artifacts = []
    sources = {}
    toolchain = check_toolchain(args, executor, 'macos')
    host_arch = 'arm64' if host_platform.machine() in ('arm64', 'aarch64') else 'amd64'
    for arch in archs:
        src = run / f'source-{arch}'
        sources[arch] = prepare_source(args.repo, src)
        env = base_env(args, 'macos')
        env['FLUTTER_XCODE_ARCHS'] = 'x86_64' if arch == 'amd64' else 'arm64'
        _log_env(executor, args, f'macos.{arch}', env)
        pub_get_offline(args, src, env, executor)
        xray_out = run / 'native' / f'xray-darwin-{arch}'
        executor.run(desktop_xray_invocation(
            src / NATIVE_XRAY_CLI.relative_to(ROOT), Path(args.xray_source).resolve(),
            xray_out, args.go), cwd=src, env=dict(env, GOOS='darwin', GOARCH=arch),
            label=f'macos.xray.{arch}')
        xray = xray_out / 'xray'
        if not xray.is_file():
            raise DriverError(f'Xray CLI was not produced: {xray}')
        xray_sha = sha256_file(xray)
        core = None
        if arch != host_arch:
            core = build_desktop_core(src, 'darwin', arch, args, executor, env)
        env['PORTAL_XRAY_BIN'] = str(xray)
        executor.run(dart_argv(args, str(src / 'setup.dart'), 'macos', '--env', 'stable',
                               '--arch', arch), cwd=src, env=env,
                     label=f'macos.setup.{arch}')
        dmg = src / 'dist' / f'Portal-macos-{arch}.dmg'
        mode = 'developer-id' if args.apple_developer_id else 'adhoc'
        verification = verify_macos_dmg(
            dmg, arch, args.version, xray_sha,
            signature_mode=mode, developer_id=args.apple_developer_id)
        verification['core_prebuilt'] = core
        artifacts.append(_copy_artifact(args.output, dmg, dmg.name,
                                        alias_for(dmg.name), verification))
    receipt = _receipt(args, 'macos', sources, toolchain, artifacts)
    write_receipt(args.output, receipt)
    return receipt


def build_windows(args, run, executor):
    if host_platform.system() != 'Windows':
        raise DriverError('Windows ZIP/installer must be built on Windows')
    if not args.xray_source and not (args.desktop_xray_bin and args.desktop_xray_receipt):
        raise DriverError('windows requires --xray-source or an external pinned Xray bin+receipt')
    overlay_sha = None
    if OVERLAY_REGISTRY.is_file():
        overlay_sha = json.loads(OVERLAY_REGISTRY.read_text()).get('sha256')
    src = run / 'source-windows'
    source_info = prepare_source(args.repo, src, overlay=WINDOWS_OVERLAY,
                                 overlay_sha256=overlay_sha)
    toolchain = check_toolchain(args, executor, 'windows')
    env = base_env(args, 'windows')
    _log_env(executor, args, 'windows', env)
    pub_get_offline(args, src, env, executor)
    external = None
    if args.desktop_xray_bin or args.desktop_xray_receipt:
        if not (args.desktop_xray_bin and args.desktop_xray_receipt):
            raise DriverError('--desktop-xray-bin and --desktop-xray-receipt must be used together')
        external = validate_desktop_xray_receipt(args.desktop_xray_bin,
                                                 args.desktop_xray_receipt,
                                                 src / NATIVE_XRAY_CLI.relative_to(ROOT))
        xray = Path(external['path'])
        xray_sha = external['sha256']
    else:
        xray_out = run / 'native' / 'xray-windows-amd64'
        executor.run(desktop_xray_invocation(
            src / NATIVE_XRAY_CLI.relative_to(ROOT), Path(args.xray_source).resolve(),
            xray_out, args.go), cwd=src, env=dict(env, GOOS='windows', GOARCH='amd64'),
            label='windows.xray.amd64')
        xray = xray_out / 'xray.exe'
        if not xray.is_file():
            raise DriverError(f'Xray CLI was not produced: {xray}')
        xray_sha = validate_desktop_xray_receipt(
            xray, xray_out / 'receipt.json',
            src / NATIVE_XRAY_CLI.relative_to(ROOT))['sha256']
    env['PORTAL_XRAY_BIN'] = str(xray)
    executor.run(dart_argv(args, str(src / 'setup.dart'), 'windows', '--env', 'stable',
                           '--targets', 'zip,exe', '--arch', 'amd64'),
                 cwd=src, env=env, label='windows.setup')
    bundle = src / 'build/windows/x64/runner/Release'
    bundle_check = verify_windows_bundle(bundle, xray_sha, args.expected_core_sha256)
    native = {'xray.exe': xray_sha,
              'FlClashCore.exe': bundle_check['core_sha256'],
              'PortalHelperService.exe': bundle_check['helper_sha256']}
    artifacts = []
    zpath = src / 'dist/Portal-windows-amd64.zip'
    zcheck = verify_windows_zip(zpath, native)
    artifacts.append(_copy_artifact(args.output, zpath, zpath.name,
                                    alias_for(zpath.name), zcheck))
    epath = src / 'dist/Portal-windows-amd64-setup.exe'
    echeck = verify_windows_installer(epath)
    artifacts.append(_copy_artifact(args.output, epath, epath.name,
                                    alias_for(epath.name), echeck))
    receipt = _receipt(args, 'windows', source_info, toolchain, artifacts,
                       {'windows': {'bundle': bundle_check, 'xray_sha256': xray_sha,
                                    'native_zip_hashes': native,
                                    'external_xray': external}})
    write_receipt(args.output, receipt)
    return receipt


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------

def add_common(p):
    p.add_argument('--repo', type=Path, default=ROOT)
    p.add_argument('--work', type=Path, default=ROOT / '.release-work')
    p.add_argument('--run-id')
    p.add_argument('--version', default=VERSION)
    p.add_argument('--patch', type=int, default=PATCH)
    p.add_argument('--xray-source', type=Path)
    p.add_argument('--go', default='go')
    p.add_argument('--dart', default='dart')
    p.add_argument('--flutter')
    p.add_argument('--ndk', type=Path)
    p.add_argument('--java-home', type=Path)
    p.add_argument('--android-home', type=Path)
    p.add_argument('--android-user-home', type=Path)
    p.add_argument('--gradle-home', type=Path)
    p.add_argument('--pub-cache', type=Path)
    p.add_argument('--keystore', type=Path)
    p.add_argument('--signing-properties', type=Path)
    p.add_argument('--apksigner', type=Path,
                   help='apksigner from the supplied Android build-tools')
    p.add_argument('--desktop-xray-bin', type=Path,
                   help='Windows only: cross-built pinned xray.exe')
    p.add_argument('--desktop-xray-receipt', type=Path,
                   help='Windows only: receipt.json from native/xray/build.py --target desktop --receipt')
    p.add_argument('--allow-debug-sign', action='store_true',
                   help='Android only: build .dev debug-signed APKs, no published aliases')
    p.add_argument('--apple-developer-id')
    p.add_argument('--allow-unsigned', action='store_true')
    p.add_argument('--allow-toolchain-drift', action='store_true')
    p.add_argument('--skip-pub-get', action='store_true',
                   help='skip the offline flutter pub get (only for a provisioned .dart_tool)')
    p.add_argument('--gomaxprocs', default='4')
    p.add_argument('--expected-core-sha256')
    p.add_argument('--archs', default='arm64,amd64')


def build_parser():
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sub = p.add_subparsers(dest='command', required=True)
    for name in ('plan', 'prepare', 'android', 'macos', 'windows', 'all', 'verify'):
        sp = sub.add_parser(name)
        add_common(sp)
        sp.add_argument('--output', type=Path)
        if name != 'verify':
            sp.add_argument('--overlay', type=Path)
    return p


def _require_output(args):
    if not args.output:
        raise DriverError('--output is required (a new directory)')
    return ensure_new_output(args.output)


def main(argv=None):
    args = build_parser().parse_args(argv)
    if args.command == 'plan':
        steps = plan_steps('all', args.repo, args.work, args.xray_source, args.ndk,
                           args.dart, tuple(a.strip() for a in args.archs.split(',')))
        print(json.dumps({'product': 'Portal', 'version': args.version,
                          'patch': args.patch, 'steps': steps}, indent=2))
        return 0
    if args.command == 'prepare':
        out = _require_output(args)
        run = create_run(args, 'prepare')
        overlay = args.overlay
        if overlay is None and host_platform.system() == 'Windows':
            overlay = WINDOWS_OVERLAY
        info = prepare_source(args.repo, run / 'source', overlay=overlay)
        json_dump(out / 'SOURCE.json', info)
        print(json.dumps(info, indent=2))
        return 0
    if args.command == 'verify':
        if not args.output or not Path(args.output).is_dir():
            raise DriverError('verify requires --output pointing to a built directory')
        result = verify_receipt(args.output)
        try:
            apksigner = find_apksigner(args)
        except DriverError:
            apksigner = None
        verify_env = os.environ.copy()
        if args.java_home:
            verify_env['JAVA_HOME'] = str(args.java_home)
        result['guards'] = verify_artifacts(args.output, apksigner=apksigner,
                                            env=verify_env)
        print(json.dumps(result, indent=2))
        return 0

    args = normalize_args(args)
    out = _require_output(args)
    run = create_run(args, args.command)
    executor = Executor(run / 'build.log')
    if args.command == 'android':
        receipt = build_android(args, run, executor)
    elif args.command == 'macos':
        receipt = build_macos(args, run, executor)
    elif args.command == 'windows':
        receipt = build_windows(args, run, executor)
    elif args.command == 'all':
        systems = host_platform.system()
        merged, sources, results = [], {}, []
        if systems == 'Darwin':
            order = ('android', 'macos')
        elif systems == 'Windows':
            order = ('android', 'windows')
        else:
            order = ('android',)
        for platform_name in order:
            builder = {'android': build_android, 'macos': build_macos,
                       'windows': build_windows}[platform_name]
            result = builder(args, run, executor)
            results.append(result)
            merged += result['artifacts']
            sources[platform_name] = result['source']
        receipt = {'schema': 1, 'product': 'Portal', 'version': args.version,
                   'patch': args.patch, 'platform': 'all',
                   'source': sources,
                   'toolchain': results[-1]['toolchain'],
                   'inputs': results[-1]['inputs'],
                   'artifacts': merged,
                   'aliases': {a: art['name'] for art in merged
                               for a in art.get('aliases', [])},
                   'limits': LIMITS}
        write_receipt(out, receipt)
    else:
        raise DriverError(f'unknown command {args.command}')
    print(json.dumps({'output': str(out), 'run': str(run),
                      'artifacts': [a['name'] for a in receipt['artifacts']]}, indent=2))
    return 0


if __name__ == '__main__':
    try:
        sys.exit(main())
    except DriverError as exc:
        print(f'error: {exc}', file=sys.stderr)
        sys.exit(2)
