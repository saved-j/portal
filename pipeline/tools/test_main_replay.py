#!/usr/bin/env python3
"""The main dispatcher must verify the cumulative upstream + baseline + build fixes."""
from pathlib import Path
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[2]

class MainReplayTest(unittest.TestCase):
    def test_main_replay_matches_registered_product(self):
        result = subprocess.run(['bash', str(ROOT/'apply.sh'), 'main', 'verify'], cwd=ROOT, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout+result.stderr)
        self.assertIn('MAIN REPLAY PASS', result.stdout)
        self.assertIn('DIFFERING_PATHS 0', result.stdout)

if __name__ == '__main__':
    unittest.main(verbosity=2)
