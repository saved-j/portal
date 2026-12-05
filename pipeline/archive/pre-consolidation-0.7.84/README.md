# Historical archive — not an active patch series

Retained after exact replay of the published v0.7.84 source passed.
Do not apply these patches on top of the new series: their accepted final state
is already represented, while local-only series may include unfinished work.

- `published-series/`: former active 0.7.67 series, preserved byte-for-byte.
- `loose-patches/`: historical root-level patch files.
- `documents/`: original release README, build guide, dispatcher and project notes.
- `local-only-series/`: copies from the older local checkout, not silently promoted.
- Retired duplicates from the maintenance copy went to Trash after verification.
- `MANIFEST.json`: exact source, archive path, size and SHA-256 for every copy.
  The `publication` field distinguishes included files from local-only raw logs
  and Finder metadata. All 151 copies are retained locally; 114 are published.
  Raw logs and `.DS_Store` are deliberately not forced past `.gitignore`.

The two original developer worktrees are untouched. Older archives alongside
this directory remain historical. This archive is evidence, not a supported
build recipe. Absolute source paths are local provenance, not build requirements.
