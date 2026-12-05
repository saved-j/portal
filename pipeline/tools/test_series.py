#!/usr/bin/env python3
"""Regression checks for the maintenance-only series validator."""
import copy
import importlib.util
import json
from pathlib import Path
import sys
import unittest

sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location('portal_series', Path(__file__).with_name('series.py'))
assert spec is not None and spec.loader is not None
series = importlib.util.module_from_spec(spec)
spec.loader.exec_module(series)


class SeriesChecks(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.original = json.loads((series.SERIES/'REGISTRY.json').read_text())

    def test_valid_manifest(self):
        series.check(copy.deepcopy(self.original))

    def test_reject_wrong_digest(self):
        r = copy.deepcopy(self.original)
        r['groups'][0]['sha256'] = '0'*64
        with self.assertRaisesRegex(RuntimeError, 'Checksum mismatch'):
            series.check(r)

    def test_reject_duplicate_patch(self):
        r = copy.deepcopy(self.original)
        r['groups'].append(copy.deepcopy(r['groups'][0]))
        with self.assertRaisesRegex(RuntimeError, 'Duplicate patch'):
            series.check(r)

    def test_reject_missing_patch_entry(self):
        r = copy.deepcopy(self.original)
        r['groups'].pop()
        with self.assertRaisesRegex(RuntimeError, 'file/registry mismatch'):
            series.check(r)

    def test_reject_wrong_ownership(self):
        r = copy.deepcopy(self.original)
        r['groups'][0]['paths'].append('unowned-path.dart')
        with self.assertRaisesRegex(RuntimeError, 'ownership mismatch'):
            series.check(r)

    def test_reject_wrong_base(self):
        r = copy.deepcopy(self.original)
        r['base']['sha'] = series.TARGET
        with self.assertRaisesRegex(RuntimeError, 'baseline identity'):
            series.check(r)

    def test_reject_wrong_target_tree(self):
        r = copy.deepcopy(self.original)
        r['tree'] = '0'*40
        with self.assertRaisesRegex(RuntimeError, 'Declared target'):
            series.check(r)

    def test_comparison_boundary(self):
        for p in ['README.md', 'BUILD.md', 'docs/PIPELINE.md', 'pipeline/archive/a.patch', 'old.patch', 'apply.sh']:
            self.assertTrue(series.managed(p), p)
        for p in ['core/go.mod', 'lib/main.dart', 'CHANGELOG.md', 'build.sh', 'test/setup_test.dart', 'assets/xray/geosite.dat']:
            self.assertFalse(series.managed(p), p)


if __name__ == '__main__':
    unittest.main(verbosity=2)
