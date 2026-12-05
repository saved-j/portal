"""Replay every patch on a clean worktree and compare staged product trees."""
import hashlib
import pathlib
import subprocess
import sys

root = pathlib.Path(__file__).resolve().parents[2]
base = pathlib.Path(sys.argv[1]).resolve()

def git(*args, cwd=root):
    return subprocess.check_output(['git', *args], cwd=cwd, text=True).strip()

def product(cwd):
    tree = git('write-tree', cwd=cwd)
    rows = git('ls-tree', '-r', tree, cwd=cwd).splitlines()
    return '\n'.join(row for row in rows if not row.split('\t', 1)[1].startswith('pipeline/'))

assert git('rev-parse', '--short=8', 'HEAD', cwd=base) == '446af127'
assert not git('status', '--porcelain', '--untracked-files=no', cwd=base), 'Baseline must be clean'
patches = sorted((pathlib.Path(__file__).parent / 'patches').glob('*.patch'))
for patch in patches:
    subprocess.run(['git', 'apply', '--index', str(patch)], cwd=base, check=True)
    print('PASS', patch.name, flush=True)
actual, replayed = product(root), product(base)
if actual != replayed:
    actual_rows, replay_rows = set(actual.splitlines()), set(replayed.splitlines())
    print('ONLY_WORKING', sorted(actual_rows - replay_rows))
    print('ONLY_REPLAY', sorted(replay_rows - actual_rows))
    raise SystemExit('Product trees differ')
print('PATCH_COUNT', len(patches))
print('PRODUCT_MATCH', hashlib.sha256(actual.encode()).hexdigest())
