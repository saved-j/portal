# Patch pipeline

## Authority

- Active series: `pipeline/CURRENT` -> `0.7.84`.
- Pristine upstream: FlClashX `5b4d0669cd0105a7eb41078b17c36944bde7f044`.
- Published source: Portal `daca3a1e3600ff8bdebcef1550a2d7bbd076ffba` (`v0.7.84`).
- Registry: [REGISTRY.json](../pipeline/0.7.84/REGISTRY.json).
- Scope: exact final release-source state, grouped by module, not replay of every historical experiment.

The release tag is immutable for this maintenance operation. Do not replace it
with a dirty developer checkout, rebuild/replace its packages, or silently fold
later Windows/Intel build overlays into the base. See [RELEASE.md](RELEASE.md).

## Commands

Run from the maintained repository, with Python 3 and Git available:

```bash
./apply.sh list
./apply.sh check
./apply.sh verify
./apply.sh 0.7.84 verify
./apply.sh apply /absolute/path/to/new-directory
```

`check` verifies SHA-256, patch inventory, manifest agreement and exact changed-path
coverage. `verify` starts from pristine upstream in an isolated Git index, applies
all patches with `git apply --cached`, compares the resulting product tree, and
reverses the complete series back to the exact upstream tree. It never resets,
stages, cleans or edits the developer's working source/index.

`apply` performs the same gates and then materializes the replay into a new directory.
The destination must not exist. Materialization writes raw Git blobs without
checkout EOL conversion, preserving the pinned bytes of `android/gradlew.bat`.
The materialized source is not itself a new release
and has no generated credentials, package caches or locally built native binaries.

Scratch indexes are retained under `TMPDIR` (or `.verification/` if unset), not
permanently deleted. No legacy dispatcher is executed: the archived script contains
obsolete behavior, including destructive temporary-directory cleanup.

## Product comparison boundary

All tracked release-source entries are compared by blob ID and file mode except:

- `pipeline/**` (series, archive, manifests and maintenance tooling);
- `docs/**`, root `README.md`, `README_EN.md`, `README_ZH.md`, `BUILD.md`;
- root loose `*.patch` files and `apply.sh`.

These are separately maintained documentation/series infrastructure, excluded on
both sides to avoid a patch containing itself. Root changelogs, dependency locks,
platform build scripts, tests, assets and vendored sources ARE included. The
excluded historical documents and patch files have their own archive checksum manifest.

The active series contains final-state, path-disjoint module patches. Shared state
files are not split into misleading independently buildable features. Every changed
product path belongs to exactly one group; tests spanning modules are in `60-tests`.
Apply all groups in registry order. Do not add an old patch on top of the new series.

## Future changes

1. Record the owner-approved behavior and its acceptance criteria before changing code.
2. Preserve the released series and packages; create a new versioned working series.
3. Edit one concern and recut its owning patch rather than stacking fix-of-fix diffs.
4. Register paths, dependencies, checksums, source tests, builds and device results separately.
5. Replay against the pinned base; require zero differing product paths.
6. Build and exercise the intended platforms before promoting a release.
7. Publishing branches, tags or packages is a separate owner-approved action.

The current command implementation intentionally supports only `0.7.84`.
A future series requires an explicit tool/registry update, not changing CURRENT alone.
No automatic upstream update, downloads, build or publication happens during replay.

## Archive

[Archive index](../pipeline/archive/README.md) separates published historical series,
loose root patches and local-only development series. Local worktrees are retained
unchanged; their uncommitted changes are not declared released. The archive does not
certify that each old series replays successfully.
