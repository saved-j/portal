#!/usr/bin/env python3
"""Preserve historical series and documents after successful source replay."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[2]
ARCHIVE = ROOT / 'pipeline/archive/pre-consolidation-0.7.84'


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    receipt = json.loads((ROOT/'pipeline/0.7.84/VERIFICATION.json').read_text())
    assert receipt['differing_paths'] == 0 and receipt['expected_tree'] == receipt['replayed_tree']
    assert not ARCHIVE.exists(), 'Archive exists; refuse to overwrite historical records'
    manifest = []
    def preserve(src, dest, retire=False):
        files = sorted(p for p in src.rglob('*') if p.is_file()) if src.is_dir() else [src]
        for original in files:
            rel = original.relative_to(src) if src.is_dir() else Path(original.name)
            target = dest/rel if src.is_dir() else dest
            target.parent.mkdir(parents=True, exist_ok=True)
            assert not target.exists()
            before = digest(original)
            shutil.copy2(original, target)
            assert digest(target) == before, str(original)
            manifest.append({'source': str(original), 'archive': str(target.relative_to(ROOT)),
                             'bytes': original.stat().st_size, 'sha256': before,
                             'source_retained': not retire})
        if retire:
            # Retire only this maintenance copy after all archive bytes were checked.
            # Trash is recoverable and is never emptied by this tool.
            subprocess.run(['trash', str(src)], check=True)
    preserve(ROOT/'pipeline/0.7.67', ARCHIVE/'published-series/0.7.67', retire=True)
    for src in sorted(ROOT.glob('*.patch')):
        preserve(src, ARCHIVE/'loose-patches'/src.name, retire=True)
    for rel in ['README.md', 'BUILD.md', 'apply.sh', 'docs/PIPELINE.md', 'docs/BACKLOG.md', 'docs/DPI.md']:
        preserve(ROOT/rel, ARCHIVE/'documents'/rel)
    local = Path('/Users/saved/.work/portal')
    for name in ['0.7.77', '0.7.78', 'overnight-20261130']:
        src = local/'pipeline'/name
        if src.exists():
            preserve(src, ARCHIVE/'local-only-series'/name)
    (ARCHIVE/'MANIFEST.json').write_text(json.dumps(manifest, indent=2)+'\n')
    (ARCHIVE/'README.md').write_text('''# Historical archive — not an active patch series

Retained after exact replay of the published v0.7.84 source passed.
Do not apply these patches on top of the new series: their accepted final state
is already represented, while local-only series may include unfinished work.

- `published-series/`: former active 0.7.67 series, preserved byte-for-byte.
- `loose-patches/`: historical root-level patch files.
- `documents/`: original release README, build guide, dispatcher and project notes.
- `local-only-series/`: copies from the older local checkout, not silently promoted.
- Retired duplicates from the maintenance copy went to Trash after verification.
- `MANIFEST.json`: exact source, archive path, size and SHA-256 for every copy.

The two original developer worktrees are untouched. Older archives alongside
this directory remain historical. This archive is evidence, not a supported
build recipe. Absolute source paths are local provenance, not build requirements.
''')
    for row in manifest:
        assert digest(ROOT/row['archive']) == row['sha256']
    print('ARCHIVE VERIFIED',len(manifest),'files',sum(x['bytes'] for x in manifest),'bytes')


if __name__ == '__main__':
    main()
