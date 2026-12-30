#!/usr/bin/env python3
"""RED/GREEN checks for the portable release driver.

Run: python3 pipeline/release/test_build_release.py
No network, no Flutter/Go invocation: git and zip are used against temp fixtures.
"""
import hashlib
import importlib.util
import io
import json
import os
import plistlib
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
import zipfile

HERE = Path(__file__).resolve().parent
sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location('build_release', HERE / 'build_release.py')
assert spec is not None and spec.loader is not None
build_release = importlib.util.module_from_spec(spec)
spec.loader.exec_module(build_release)


# ---- minimal binary AndroidManifest fixture (no SDK tools required) ----

def _string_pool(strings):
    offsets, data = [], b''
    for s in strings:
        raw = s.encode('utf-8')
        offsets.append(len(data))
        data += bytes([len(raw), len(s)]) + raw + b'\0'
    while len(data) % 4:
        data += b'\0'
    count = len(strings)
    size = 28 + 4 * count + len(data)
    header = struct.pack('<HHI', 0x0001, 28, size)
    header += struct.pack('<IIIII', count, 0, 0x00000100, 28 + 4 * count, 0)
    body = b''.join(struct.pack('<I', off) for off in offsets) + data
    return header + body


def _chunk(kind, header, body):
    return struct.pack('<HHI', kind, header, 8 + len(body)) + body


def encode_manifest(version_name='0.7.84', version_code=2026118286, package='io.portal.xfc'):
    """Encode the subset of binary AXML that the release guard reads."""
    strings = ['android', 'http://schemas.android.com/apk/res/android', 'manifest',
               'versionCode', 'versionName', 'package', package, version_name]
    idx = {s: i for i, s in enumerate(strings)}

    def attr(ns, name, dtype, data, raw=0xFFFFFFFF):
        ns = 0xFFFFFFFF if ns < 0 else ns
        return struct.pack('<IIIHBB', ns, idx[name], raw, 8, 0, dtype) + struct.pack('<I', data)

    attrs = b''.join([
        attr(-1, 'package', 0x03, idx[package]),
        attr(idx['android'], 'versionCode', 0x10, version_code),
        attr(idx['android'], 'versionName', 0x03, idx[version_name]),
    ])
    ext = struct.pack('<ii', 1, -1)
    ext += struct.pack('<i', -1) + struct.pack('<I', idx['manifest'])
    ext += struct.pack('<HHHHHH', 20, 20, 3, 0, 0, 0) + attrs
    start = _chunk(0x0102, 16, ext)
    end = _chunk(0x0103, 16, struct.pack('<iiII', 1, -1, 0xFFFFFFFF, idx['manifest']))
    ns_start = _chunk(0x0100, 16, struct.pack('<iiII', 1, -1, idx['android'], idx['http://schemas.android.com/apk/res/android']))
    # Resource map indexes attribute-name strings; empty map is legal for this reader.
    resmap = _chunk(0x0180, 8, b'')
    pool = _string_pool(strings)
    body = pool + resmap + ns_start + start + end
    return struct.pack('<HHI', 0x0003, 8, 8 + len(body)) + body


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def make_desktop_xray(directory, *, marker=True, machine=0x8664):
    binary = directory / 'xray.exe'
    data = bytearray(0x100)
    data[:2] = b'MZ'
    struct.pack_into('<I', data, 0x3c, 0x40)
    struct.pack_into('<I', data, 0x40, 0x00004550)
    struct.pack_into('<H', data, 0x44, machine)
    if marker:
        data += b'portal-xray-ping-v2'
    binary.write_bytes(data)
    recipe = build_release.desktop_xray_recipe()
    receipt = dict(recipe, toolchain=recipe['go'], goos='windows', goarch='amd64',
                   bytes=len(data), sha256=sha(binary))
    rpath = directory / 'receipt.json'
    rpath.write_text(json.dumps(receipt))
    return binary, rpath, receipt


def make_apk(path, abi, xray_bytes, version_name='0.7.84', version_code=2026118286,
             universal=False, package='io.portal.xfc'):
    abis = ['arm64-v8a', 'armeabi-v7a', 'x86_64'] if universal else [abi]
    with zipfile.ZipFile(path, 'w', zipfile.ZIP_DEFLATED) as z:
        z.writestr('AndroidManifest.xml', encode_manifest(version_name, version_code, package))
        z.writestr('classes.dex', b'dex\n035\0')
        for a in abis:
            z.writestr(f'lib/{a}/libxray.so', xray_bytes)
            z.writestr(f'lib/{a}/libclash.so', b'core-' + a.encode())
            z.writestr(f'lib/{a}/libapp.so', b'app-' + a.encode())
    return hashlib.sha256(xray_bytes).hexdigest()


class TempRepo:
    def __init__(self, root: Path):
        self.root = root
        self.repo = root / 'repo'
        self.repo.mkdir()
        self.git('init', '-q', '-b', 'main')
        self.git('config', 'user.email', 't@example.invalid')
        self.git('config', 'user.name', 'Test')
        (self.repo / 'core').mkdir()
        (self.repo / 'core' / 'config.go').write_text('package core\n\nconst Mode = "base"\n')
        (self.repo / 'README.md').write_text('fixture\n')
        self.git('add', '.')
        self.git('commit', '-q', '-m', 'base')

    def git(self, *args):
        subprocess.run(['git', '-C', str(self.repo), *args], check=True,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

    def overlay(self, rel, old, new):
        target = self.repo / rel
        target.write_text(new)
        diff = subprocess.check_output(['git', '-C', str(self.repo), 'diff', '--', rel])
        target.write_text(old)
        patch = self.root / 'overlay.patch'
        patch.write_bytes(diff)
        return patch


class OutputChecks(unittest.TestCase):
    def test_refuses_existing_output(self):
        with tempfile.TemporaryDirectory() as t:
            out = Path(t) / 'out'
            out.mkdir()
            with self.assertRaisesRegex(build_release.DriverError, 'already exists'):
                build_release.ensure_new_output(out)
            (out / 'keep.txt').write_text('x')
            with self.assertRaisesRegex(build_release.DriverError, 'already exists'):
                build_release.ensure_new_output(out)

    def test_accepts_missing_output(self):
        with tempfile.TemporaryDirectory() as t:
            out = Path(t) / 'out'
            build_release.ensure_new_output(out)
            self.assertTrue(out.is_dir())

    def test_alias_map_is_published_matrix(self):
        m = build_release.published_aliases()
        self.assertEqual(m['Portal.apk'], 'Portal-android-arm64-v8a.apk')
        self.assertEqual(m['Portal_legacy.apk'], 'Portal-android-armeabi-v7a.apk')
        self.assertEqual(m['Portal_x86-64.apk'], 'Portal-android-x86_64.apk')
        self.assertEqual(m['Portal_universal.apk'], 'Portal-android-universal.apk')
        self.assertEqual(m['Portal_Mac_ARM.dmg'], 'Portal-macos-arm64.dmg')
        self.assertEqual(m['Portal_Mac_X86.dmg'], 'Portal-macos-amd64.dmg')
        self.assertEqual(m['Portal_Win_x64.zip'], 'Portal-windows-amd64.zip')
        self.assertEqual(m['Portal_Win_x64.exe'], 'Portal-windows-amd64-setup.exe')
        # Clients up to 0.7.92 look only for Portal.exe (plus its .sha256).
        # The published setup must carry that alias beside the Win_x64 name.
        self.assertEqual(m['Portal.exe'], 'Portal-windows-amd64-setup.exe')
        self.assertEqual(
            build_release.alias_for('Portal-windows-amd64-setup.exe'),
            ['Portal.exe', 'Portal_Win_x64.exe'])

    def test_receipt_hashes_and_checksums_are_real(self):
        with tempfile.TemporaryDirectory() as t:
            out = Path(t) / 'out'
            out.mkdir()
            a = out / 'Portal-android-arm64-v8a.apk'
            a.write_bytes(b'apk-bytes')
            (out / 'Portal.apk').write_bytes(a.read_bytes())
            receipt = {'schema': 1, 'artifacts': [
                {'name': a.name, 'aliases': ['Portal.apk'], 'sha256': sha(a),
                 'bytes': a.stat().st_size, 'verification': {'status': 'verified'}},
            ], 'aliases': {'Portal.apk': a.name}}
            build_release.write_receipt(out, receipt)
            loaded = json.loads((out / 'RECEIPTS.json').read_text())
            self.assertEqual(loaded['artifacts'][0]['sha256'], hashlib.sha256(b'apk-bytes').hexdigest())
            sums = (out / 'SHA256SUMS').read_text().strip().splitlines()
            self.assertTrue(any('Portal-android-arm64-v8a.apk' in line for line in sums))
            self.assertTrue(any('Portal.apk' in line for line in sums))
            build_release.verify_receipt(out)
            (out / 'Portal.apk').write_bytes(b'tampered')
            with self.assertRaisesRegex(build_release.DriverError, 'hash mismatch'):
                build_release.verify_receipt(out)


class SourceChecks(unittest.TestCase):
    def test_prepare_source_applies_overlay_only_to_copy(self):
        with tempfile.TemporaryDirectory() as t:
            tmp = Path(t)
            tr = TempRepo(tmp)
            patch = tr.overlay('core/config.go', 'package core\n\nconst Mode = "base"\n',
                               'package core\n\nconst Mode = "windows"\n')
            dest = tmp / 'work' / 'src'
            info = build_release.prepare_source(tr.repo, dest, overlay=patch)
            self.assertIn('windows', (dest / 'core' / 'config.go').read_text())
            self.assertIn('base', (tr.repo / 'core' / 'config.go').read_text())
            self.assertFalse((dest / '.git').exists())
            self.assertEqual(info['base_commit'], subprocess.check_output(
                ['git', '-C', str(tr.repo), 'rev-parse', 'HEAD'], text=True).strip())
            self.assertEqual(len(info['overlay']['files']), 1)
            self.assertEqual(info['overlay']['files'][0]['path'], 'core/config.go')
            self.assertEqual(info['overlay']['files'][0]['sha256'],
                             sha(dest / 'core' / 'config.go'))

    def test_prepare_source_without_overlay_keeps_base(self):
        with tempfile.TemporaryDirectory() as t:
            tr = TempRepo(Path(t))
            dest = Path(t) / 'src'
            info = build_release.prepare_source(tr.repo, dest)
            self.assertIsNone(info['overlay'])
            self.assertIn('base', (dest / 'core' / 'config.go').read_text())

    def test_prepare_source_overlay_inside_parent_repo(self):
        with tempfile.TemporaryDirectory() as t:
            tr = TempRepo(Path(t))
            patch = tr.overlay('core/config.go', 'package core\n\nconst Mode = "base"\n',
                               'package core\n\nconst Mode = "windows"\n')
            dest = tr.repo / '.work' / 'src'
            build_release.prepare_source(tr.repo, dest, overlay=patch)
            self.assertIn('windows', (dest / 'core' / 'config.go').read_text())
            self.assertIn('base', (tr.repo / 'core' / 'config.go').read_text())
            status = subprocess.check_output(
                ['git', '-C', str(tr.repo), 'status', '--porcelain'], text=True)
            self.assertNotIn('core/config.go', status)

    def test_archive_ignores_autocrlf_true(self):
        """A Windows clone with core.autocrlf=true must still archive LF blobs."""
        with tempfile.TemporaryDirectory() as t:
            tmp = Path(t)
            tr = TempRepo(tmp)
            tr.git('config', 'core.autocrlf', 'true')
            build_release.prepare_source(tr.repo, tmp / 'src')
            data = (tmp / 'src' / 'core' / 'config.go').read_bytes()
            self.assertNotIn(b'\r\n', data)
            self.assertEqual(data, b'package core\n\nconst Mode = "base"\n')

    def test_prepare_source_refuses_existing_dest(self):
        with tempfile.TemporaryDirectory() as t:
            tr = TempRepo(Path(t))
            dest = Path(t) / 'src'
            dest.mkdir()
            with self.assertRaisesRegex(build_release.DriverError, 'already exists'):
                build_release.prepare_source(tr.repo, dest)

    def test_overlay_digest_mismatch_is_rejected(self):
        with tempfile.TemporaryDirectory() as t:
            tmp = Path(t)
            tr = TempRepo(tmp)
            patch = tr.overlay('core/config.go', 'package core\n\nconst Mode = "base"\n',
                               'package core\n\nconst Mode = "windows"\n')
            patch.write_bytes(patch.read_bytes() + b'\n')
            with self.assertRaisesRegex(build_release.DriverError, 'digest'):
                build_release.prepare_source(tr.repo, tmp / 'src', overlay=patch,
                                             overlay_sha256='0' * 64)
    def test_crlf_overlay_is_normalized_to_the_pinned_digest(self):
        """A Windows core.autocrlf checkout must not fail the overlay guard."""
        with tempfile.TemporaryDirectory() as t:
            tmp = Path(t)
            tr = TempRepo(tmp)
            patch = tr.overlay('core/config.go', 'package core\n\nconst Mode = "base"\n',
                               'package core\n\nconst Mode = "windows"\n')
            lf = patch.read_bytes()
            pinned = hashlib.sha256(lf).hexdigest()
            patch.write_bytes(lf.replace(b'\n', b'\r\n'))
            info = build_release.prepare_source(
                tr.repo, tmp / 'src', overlay=patch, overlay_sha256=pinned)
            self.assertTrue(info['overlay']['normalized_line_endings'])
            self.assertEqual(info['overlay']['sha256'], pinned)
            self.assertEqual(info['overlay']['bytes'], len(lf))
            self.assertIn('windows', (tmp / 'src' / 'core' / 'config.go').read_text())


class ApkChecks(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)

    def test_accepts_matching_split(self):
        apk = self.root / 'split.apk'
        digest = make_apk(apk, 'arm64-v8a', b'xray-arm64')
        info = build_release.verify_apk(apk, abi='arm64-v8a', libxray_sha256=digest,
                                        version='0.7.84', patch=286)
        self.assertEqual(info['version_name'], '0.7.84')
        self.assertEqual(info['version_code'], 2026118286)
        self.assertEqual(info['abis'], ['arm64-v8a'])

    def test_accepts_matching_universal(self):
        apk = self.root / 'universal.apk'
        digest = make_apk(apk, 'arm64-v8a', b'xray-all', universal=True)
        info = build_release.verify_apk(apk, abi='universal', libxray_sha256=digest,
                                        version='0.7.84', patch=286)
        self.assertEqual(info['abis'], ['arm64-v8a', 'armeabi-v7a', 'x86_64'])

    def test_rejects_wrong_xray_hash(self):
        apk = self.root / 'split.apk'
        make_apk(apk, 'arm64-v8a', b'xray-arm64')
        with self.assertRaisesRegex(build_release.DriverError, 'libxray.*hash'):
            build_release.verify_apk(apk, abi='arm64-v8a', libxray_sha256='0' * 64,
                                     version='0.7.84', patch=286)

    def test_rejects_wrong_version_name(self):
        apk = self.root / 'split.apk'
        digest = make_apk(apk, 'arm64-v8a', b'xray-arm64', version_name='0.7.83')
        with self.assertRaisesRegex(build_release.DriverError, 'versionName'):
            build_release.verify_apk(apk, abi='arm64-v8a', libxray_sha256=digest,
                                     version='0.7.84', patch=286)

    def test_rejects_wrong_package_id(self):
        apk = self.root / 'split.apk'
        digest = make_apk(apk, 'arm64-v8a', b'xray-arm64', package='io.portal.other')
        with self.assertRaisesRegex(build_release.DriverError, 'package'):
            build_release.verify_apk(apk, abi='arm64-v8a', libxray_sha256=digest,
                                     version='0.7.84', patch=286)

    def test_rejects_wrong_patch_suffix(self):
        apk = self.root / 'split.apk'
        digest = make_apk(apk, 'arm64-v8a', b'xray-arm64', version_code=2026118285)
        with self.assertRaisesRegex(build_release.DriverError, 'patch'):
            build_release.verify_apk(apk, abi='arm64-v8a', libxray_sha256=digest,
                                     version='0.7.84', patch=286)

    def test_rejects_missing_split_abi(self):
        apk = self.root / 'split.apk'
        digest = make_apk(apk, 'arm64-v8a', b'xray-arm64')
        with self.assertRaisesRegex(build_release.DriverError, 'abi set'):
            build_release.verify_apk(apk, abi='x86_64', libxray_sha256=digest,
                                     version='0.7.84', patch=286)

    def test_verify_windows_zip_checks_native_hashes(self):
        path = self.root / 'bundle.zip'
        with zipfile.ZipFile(path, 'w') as z:
            z.writestr('xray.exe', b'xray')
            z.writestr('FlClashCore.exe', b'core')
        hashes = {'xray.exe': hashlib.sha256(b'xray').hexdigest(),
                  'FlClashCore.exe': hashlib.sha256(b'core').hexdigest()}
        self.assertEqual(build_release.verify_windows_zip(path, hashes)['status'], 'verified')
        hashes['xray.exe'] = '0' * 64
        with self.assertRaisesRegex(build_release.DriverError, 'hash'):
            build_release.verify_windows_zip(path, hashes)

    def test_parse_manifest_rejects_garbage(self):
        with self.assertRaisesRegex(build_release.DriverError, 'binary XML'):
            build_release.parse_axml_manifest(b'not-a-manifest')

    def test_verify_artifacts_repeats_apk_guard(self):
        apk = self.root / 'out' / 'Portal-android-arm64-v8a.apk'
        apk.parent.mkdir()
        digest = make_apk(apk, 'arm64-v8a', b'xray-arm64')
        out = apk.parent
        receipt = {'schema': 1, 'version': '0.7.84', 'patch': 286,
                   'artifacts': [{'name': apk.name, 'aliases': [], 'sha256': sha(apk),
                                  'bytes': apk.stat().st_size,
                                  'verification': {'kind': 'apk', 'abi': 'arm64-v8a',
                                                   'libxray_sha256': {'arm64-v8a': digest},
                                                   'signing_cert_sha256': 'aa' * 32}}]}
        cert = 'Signer #1 certificate SHA-256 digest: ' + ':'.join(['AA'] * 32)
        if os.name == 'nt':
            signer = self.root / 'apksigner.bat'
            signer.write_text(f'@echo {cert}\n', encoding='ascii')
        else:
            signer = self.root / 'apksigner'
            signer.write_text(f'#!/bin/sh\necho "{cert}"\n', encoding='ascii')
            signer.chmod(0o755)
        build_release.write_receipt(out, receipt)
        build_release.verify_receipt(out)
        self.assertEqual(build_release.verify_artifacts(out, apksigner=signer)['status'], 'verified')
        receipt['artifacts'][0]['verification']['libxray_sha256']['arm64-v8a'] = '0' * 64
        build_release.write_receipt(out, receipt)
        with self.assertRaisesRegex(build_release.DriverError, 'libxray.*hash'):
            build_release.verify_artifacts(out, apksigner=signer)


class BinaryAndSigningChecks(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name)

    def test_macho_unknown_cpu_is_rejected(self):
        # Thin Mach-O header with an unknown CPU family must not become x64.
        data = struct.pack('<II', 0xfeedfacf, 0x12345678) + b'\0' * 32
        self.assertEqual(build_release.macho_or_pe_archs(data), set())

    def test_pe_machine_reads_bootstrap(self):
        data = bytearray(0x100)
        data[:2] = b'MZ'
        struct.pack_into('<I', data, 0x3c, 0x40)
        struct.pack_into('<I', data, 0x40, 0x00004550)
        struct.pack_into('<H', data, 0x44, 0x014c)  # Inno Setup bootstrap, i386
        self.assertEqual(build_release.pe_machine(bytes(data)), 0x014c)

    def test_installer_accepts_i386_bootstrap(self):
        path = self.root / 'setup.exe'
        data = bytearray(0x100)
        data[:2] = b'MZ'
        struct.pack_into('<I', data, 0x3c, 0x40)
        struct.pack_into('<I', data, 0x40, 0x00004550)
        struct.pack_into('<H', data, 0x44, 0x014c)
        struct.pack_into('<H', data, 0x58, 0x010b)  # PE32 optional header
        path.write_bytes(data)
        info = build_release.verify_windows_installer(path)
        self.assertEqual(info['bootstrap_machine'], 'i386')
        info = build_release.verify_windows_installer(path, allow_bootstrap=('i386',))
        self.assertEqual(info['status'], 'verified')

    def test_batch_wrapper_for_windows_dart(self):
        self.assertEqual(build_release.wrap_batch('C:\\flutter\\bin\\dart.bat',
                                                  ['setup.dart'], True),
                         ['cmd', '/c', 'C:\\flutter\\bin\\dart.bat', 'setup.dart'])
        self.assertEqual(build_release.wrap_batch('dart', ['setup.dart'], False),
                         ['dart', 'setup.dart'])

    def test_apksigner_cert_parser(self):
        text = ('Verifies\nSigner #1 certificate DN: CN=Portal\n'
                'Signer #1 certificate SHA-256 digest: '
                '1B:83:E5:30:75:65:BC:A0:63:D5:F4:72:BC:03:45:F1:'
                '68:60:6D:8F:49:BA:D4:51:3E:12:73:C4:4A:F1:34:CB\n')
        self.assertEqual(build_release.parse_apksigner_certs(text),
                         '1b83e5307565bca063d5f472bc0345f168606d8f49bad4513e1273c44af134cb')

    def test_external_desktop_xray_receipt_is_validated(self):
        binary, rpath, receipt = make_desktop_xray(self.root)
        info = build_release.validate_desktop_xray_receipt(binary, rpath)
        self.assertEqual(info['sha256'], receipt['sha256'])
        self.assertEqual(info['recipe_sha256'], receipt['recipe_sha256'])
        for field, value, error in [
            ('sha256', '0' * 64, 'sha256/bytes'),
            ('bytes', 1, 'sha256/bytes'),
            ('upstream_commit', '0' * 40, 'commit'),
            ('patch_sha256', '0' * 64, 'patch'),
            ('recipe_sha256', '0' * 64, 'recipe_sha256'),
            ('builder', 'pipeline/0.7.84/native/xray-cli/build.py', 'builder'),
            ('upstream_version', 'old', 'upstream_version'),
            ('toolchain', 'go1.27.0', 'toolchain'),
            ('toolchain', None, 'toolchain'),
            ('goos', 'darwin', 'target'),
            ('goarch', 'arm64', 'target'),
        ]:
            with self.subTest(field=field, value=value):
                rpath.write_text(json.dumps(dict(receipt, **{field: value})))
                with self.assertRaisesRegex(build_release.DriverError, error):
                    build_release.validate_desktop_xray_receipt(binary, rpath)

    def test_external_desktop_xray_binary_must_match_capability_and_target(self):
        for kwargs, error in [({'marker': False}, 'HTTPing/fallback'),
                              ({'machine': 0xaa64}, 'PE executable')]:
            with self.subTest(kwargs=kwargs):
                binary, rpath, _ = make_desktop_xray(self.root, **kwargs)
                with self.assertRaisesRegex(build_release.DriverError, error):
                    build_release.validate_desktop_xray_receipt(binary, rpath)

    def test_historical_desktop_receipt_is_rejected(self):
        binary, rpath, receipt = make_desktop_xray(self.root)
        manifest = json.loads((build_release.ROOT /
            'pipeline/0.7.84/native/xray-cli/MANIFEST.json').read_text())
        receipt = {key: receipt[key] for key in ('goos', 'goarch', 'bytes', 'sha256')}
        receipt.update(upstream_commit=manifest['commit'],
                       patch_sha256=manifest['patch_sha256'], toolchain=manifest['go'])
        rpath.write_text(json.dumps(receipt))
        with self.assertRaisesRegex(build_release.DriverError, 'commit'):
            build_release.validate_desktop_xray_receipt(binary, rpath)

    def test_empty_receipt_is_rejected(self):
        out = self.root / 'out'
        out.mkdir()
        build_release.write_receipt(out, {'schema': 1, 'artifacts': []})
        with self.assertRaisesRegex(build_release.DriverError, 'no artifacts'):
            build_release.verify_receipt(out)

    def test_codesign_info_parser(self):
        info = build_release.parse_codesign_info(
            'Authority=Developer ID Application: Example\nSignature=adhoc\n'
            'TeamIdentifier=not set\n')
        self.assertEqual(info['signature'], 'adhoc')
        self.assertEqual(info['authorities'], ['Developer ID Application: Example'])

    @unittest.skipUnless(sys.platform == 'darwin' and shutil.which('hdiutil')
                         and shutil.which('codesign'), 'requires macOS hdiutil/codesign')
    def test_macos_dmg_is_mounted_readonly_and_checked(self):
        app = self.root / 'Portal.app' / 'Contents'
        macos = app / 'MacOS'
        macos.mkdir(parents=True)
        source = Path('/usr/bin/true')
        for name in ('Portal', 'FlClashCore', 'xray'):
            shutil.copyfile(source, macos / name)
            (macos / name).chmod(0o755)
        with open(app / 'Info.plist', 'wb') as f:
            plistlib.dump({'CFBundleShortVersionString': '0.7.84',
                           'CFBundleVersion': '0.7.84'}, f)
        subprocess.run(['codesign', '--force', '--deep', '--sign', '-', str(app.parent)],
                       check=True, capture_output=True)
        archs = build_release.macho_or_pe_archs(source.read_bytes())
        arch = 'arm64' if 'arm64' in archs else 'amd64'
        dmg = self.root / f'Portal-macos-{arch}.dmg'
        subprocess.run(['hdiutil', 'create', '-volname', 'Portal', '-srcfolder',
                        str(app.parent), '-format', 'UDZO', '-ov', str(dmg)],
                       check=True, capture_output=True)
        info = build_release.verify_macos_dmg(
            dmg, arch, '0.7.84', signature_mode='adhoc')
        self.assertEqual(info['status'], 'verified')
        self.assertEqual(info['signature'], 'adhoc')
        with self.assertRaisesRegex(build_release.DriverError, 'version'):
            build_release.verify_macos_dmg(
                dmg, arch, '0.7.83', signature_mode='adhoc')


class RecipeChecks(unittest.TestCase):
    def test_desktop_patch_applies_inside_parent_repo_without_touching_parent(self):
        native = build_release.runpy.run_path(str(build_release.NATIVE_XRAY_CLI / 'build.py'))
        with tempfile.TemporaryDirectory(prefix='portal-desktop-patch-') as temp:
            fixture = TempRepo(Path(temp))
            original = (fixture.repo / 'core/config.go').read_text()
            updated = original.replace('base', 'patched')
            patch = fixture.overlay('core/config.go', original, updated)
            work = fixture.repo / 'build/source'
            (work / 'core').mkdir(parents=True)
            (work / 'core/config.go').write_text(original)
            native['apply_desktop_patch'](work, patch)
            self.assertEqual((work / 'core/config.go').read_text(), updated)
            self.assertEqual((fixture.repo / 'core/config.go').read_text(), original)

    def test_desktop_receipt_requires_pinned_clean_source_and_go(self):
        from unittest import mock
        native = build_release.runpy.run_path(str(build_release.NATIVE_XRAY_CLI / 'build.py'))
        recipe = native['desktop_recipe']()
        target = dict(GOOS='windows', GOARCH='amd64', GOVERSION=recipe['go'])
        for outputs, error in [
            (['0' * 40], 'source commit'),
            ([recipe['upstream_commit'], ' M main/main.go'], 'clean Xray'),
            ([recipe['upstream_commit'], '', json.dumps(dict(target, GOVERSION='go1.27.0'))],
             'requires go1.27.4'),
        ]:
            with self.subTest(error=error), \
                    mock.patch.object(subprocess, 'check_output', side_effect=outputs):
                with self.assertRaisesRegex(RuntimeError, error):
                    native['desktop_build_info'](Path('/xray'), 'go', {})

    def test_workspace_normalization_does_not_resolve_virtual_drives(self):
        from unittest import mock
        with mock.patch.object(build_release.Path, 'resolve',
                               side_effect=AssertionError('workspace must not be resolved')):
            actual = build_release.absolute_work_path(Path('portal-work'))
        self.assertEqual(actual, Path(os.path.abspath('portal-work')))

    def test_windows_long_workspace_fails_before_build(self):
        from types import SimpleNamespace
        args = SimpleNamespace(work=Path(tempfile.mkdtemp(prefix='portal-path-gate-')) / ('long-workspace-' * 8), run_id='w1')
        with self.assertRaisesRegex(build_release.DriverError, 'short'):
            build_release.create_run(args, 'windows')

    def test_android_setup_two_passes_and_all_abis(self):
        plans = build_release.android_setup_invocations(Path('/repo/src'), Path('/dart'))
        self.assertEqual(len(plans), 2)
        self.assertEqual(plans[0]['arch'], None)
        self.assertEqual(plans[1]['arch'], 'arm64')
        self.assertEqual(build_release.ANDROID_ABIS,
                         ('arm64-v8a', 'armeabi-v7a', 'x86_64'))
        for abi in build_release.ANDROID_ABIS:
            cmd = build_release.libxray_invocation(abi, Path('/native'), Path('/ndk'),
                                                   Path('/xray'), Path('/out'), Path('/go'))
            self.assertEqual(cmd[cmd.index('--target') + 1], 'android')
            self.assertIn('--abi', cmd)
            self.assertIn(abi, cmd)
            self.assertIn('--ndk', cmd)
            self.assertIn('--source', cmd)

    def test_android_release_builds_product_xray_from_archived_source(self):
        from unittest import mock

        class NativeBuildReached(Exception):
            pass

        args = build_release.build_parser().parse_args([
            'android', '--xray-source', '/inputs/xray', '--ndk', '/inputs/ndk',
            '--allow-debug-sign', '--skip-pub-get',
        ])
        run = Path('/isolated/run')
        executor = mock.Mock()
        executor.run.side_effect = NativeBuildReached
        with mock.patch.object(build_release, 'find_apksigner'), \
                mock.patch.object(build_release, 'prepare_source'), \
                mock.patch.object(build_release, 'check_toolchain'), \
                mock.patch.object(build_release, '_log_env'):
            with self.assertRaises(NativeBuildReached):
                build_release.build_android(args, run, executor)
        cmd = executor.run.call_args.args[0]
        self.assertEqual(Path(cmd[1]), run / 'source/native/xray/build.py')
        self.assertEqual(cmd[cmd.index('--target') + 1], 'android')

    def test_plan_contains_no_host_scratch_paths(self):
        steps = build_release.plan_steps(platform='android', repo=Path('/checkout/portal'),
                                         work=Path('/checkout/portal/.release-work'),
                                         xray_source=Path('/inputs/xray-core'),
                                         ndk=Path('/inputs/ndk'), dart=Path('/tools/dart'))
        text = json.dumps(steps)
        self.assertNotIn('/Users/', text)
        self.assertNotIn('scratch', text)
        labels = [s['label'] for s in steps]
        self.assertIn('android.setup.multi-abi', labels)
        self.assertIn('android.setup.arm64-per-arch', labels)
        self.assertIn('android.verify', labels)

    def test_desktop_release_uses_archived_builder_and_target_environment(self):
        from unittest import mock

        class NativeBuildReached(Exception):
            pass

        for platform, arch, host, source_dir, goos in [
            ('macos', 'arm64', 'Darwin', 'source-arm64', 'darwin'),
            ('macos', 'amd64', 'Darwin', 'source-amd64', 'darwin'),
            ('windows', 'amd64', 'Windows', 'source-windows', 'windows'),
        ]:
            with self.subTest(platform=platform, arch=arch):
                args = build_release.build_parser().parse_args([
                    platform, '--xray-source', '/inputs/xray', '--archs', arch,
                    '--allow-unsigned', '--skip-pub-get',
                ])
                run = Path('/isolated/run')
                env = {'BUILD_ENV': 'preserved'}
                executor = mock.Mock()
                executor.run.side_effect = NativeBuildReached
                with mock.patch.object(build_release.host_platform, 'system', return_value=host), \
                        mock.patch.object(build_release, 'prepare_source'), \
                        mock.patch.object(build_release, 'check_toolchain'), \
                        mock.patch.object(build_release, '_log_env'), \
                        mock.patch.object(build_release, 'base_env', return_value=env):
                    with self.assertRaises(NativeBuildReached):
                        getattr(build_release, 'build_' + platform)(args, run, executor)
                cmd = executor.run.call_args.args[0]
                self.assertEqual(Path(cmd[1]), run / source_dir / 'native/xray/build.py')
                self.assertEqual(cmd[cmd.index('--target') + 1], 'desktop')
                self.assertIn('--receipt', cmd)
                self.assertNotIn('--goos', cmd)
                self.assertNotIn('--goarch', cmd)
                build_env = executor.run.call_args.kwargs['env']
                self.assertEqual(build_env['GOOS'], goos)
                self.assertEqual(build_env['GOARCH'], arch)
                self.assertEqual(build_env['BUILD_ENV'], 'preserved')
                self.assertNotIn('GOOS', env)
                self.assertNotIn('GOARCH', env)

    def test_windows_external_xray_is_passed_to_setup_without_rebuilding(self):
        from unittest import mock

        class SetupReached(Exception):
            pass

        with tempfile.TemporaryDirectory(prefix='portal-external-xray-') as temp:
            binary, rpath, receipt = make_desktop_xray(Path(temp))
            args = build_release.build_parser().parse_args([
                'windows', '--desktop-xray-bin', str(binary),
                '--desktop-xray-receipt', str(rpath), '--skip-pub-get',
            ])
            run = Path(temp) / 'run'
            executor = mock.Mock()
            executor.run.side_effect = SetupReached
            validate = build_release.validate_desktop_xray_receipt
            with mock.patch.object(build_release.host_platform, 'system', return_value='Windows'), \
                    mock.patch.object(build_release, 'prepare_source'), \
                    mock.patch.object(build_release, 'check_toolchain'), \
                    mock.patch.object(build_release, '_log_env'), \
                    mock.patch.object(build_release, 'desktop_xray_recipe',
                                      return_value=build_release.desktop_xray_recipe()), \
                    mock.patch.object(build_release, 'validate_desktop_xray_receipt',
                                      wraps=validate) as guard:
                with self.assertRaises(SetupReached):
                    build_release.build_windows(args, run, executor)
            guard.assert_called_once_with(binary, rpath, run / 'source-windows/native/xray')
            executor.run.assert_called_once()
            self.assertEqual(executor.run.call_args.kwargs['label'], 'windows.setup')
            self.assertEqual(executor.run.call_args.kwargs['env']['PORTAL_XRAY_BIN'], str(binary))

    def test_desktop_plan_names_product_builder(self):
        steps = build_release.plan_steps('all', '/repo', '/work', '/xray', '/ndk', '/dart')
        for step in steps:
            if step['label'].startswith(('macos.xray.', 'windows.xray.')):
                self.assertIn('native/xray/build.py --target desktop', step['detail'])

    def test_cli_verify_accepts_output(self):
        args = build_release.build_parser().parse_args(['verify', '--output', '/tmp/out'])
        self.assertEqual(args.command, 'verify')
        self.assertEqual(args.output, Path('/tmp/out'))


if __name__ == '__main__':
    unittest.main(verbosity=2)
