#!/usr/bin/env python3
"""The main dispatcher must verify the cumulative upstream + baseline + build fixes."""
from pathlib import Path
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]

class MainReplayTest(unittest.TestCase):
    def assert_replay(self, root):
        result = subprocess.run(['bash', 'apply.sh', 'main', 'verify'], cwd=root,
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn('MAIN REPLAY PASS', result.stdout)
        self.assertIn('DIFFERING_PATHS 0', result.stdout)

    def test_main_replay_matches_registered_product(self):
        self.assert_replay(ROOT)

    def test_fresh_autocrlf_checkout(self):
        with tempfile.TemporaryDirectory() as tmp:
            checkout = Path(tmp) / 'windows checkout'
            subprocess.run(['git', 'clone', '--quiet', '--shared', '-c', 'core.autocrlf=true',
                            str(ROOT), str(checkout)], check=True)
            # The frozen entry point also reads CURRENT in Bash, before Python runs.
            subprocess.run(['bash', 'apply.sh', 'check'], cwd=checkout, check=True)
            self.assert_replay(checkout)

if __name__ == '__main__':
    unittest.main(verbosity=2)
