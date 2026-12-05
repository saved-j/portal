# Rebuild verification against the published stable beta

## Verdict

All eight package outputs were built: four Android APKs, macOS ARM/Intel DMGs,
and Windows ZIP/installer. They are verification outputs, **not replacements for
published assets**. No installer or app was deployed, no tunnel/proxy was changed,
and no release/tag was rewritten.

The source-replay gate passes. Full-package SHA-256 equality does **not** pass.
Some executable differences are explained by build paths, version metadata,
compiler/toolchain choices and signatures; an equal function-name/size table alone
is NOT proof of equal machine code or runtime behavior. Do not summarize this as
all packages being binary-identical or fully runtime-equivalent.

## Independently checked by the parent

- Replayed product: 3,509 paths, zero source differences after local builds.
- Android split payloads: 720 entries each, 715 byte-identical, five differing `.so`
  libraries; universal: 742 entries, 727 identical, 15 differing libraries.
  No missing or extra payload entries. DEX, manifests, resources and other assets match.
- All rebuilt APKs: `io.portal.xfc`, `0.7.84`, versionCode `2026118286`, valid signatures,
  signing certificate SHA-256 `1b83e5307565bca063d5f472bc0345f168606d8f49bad4513e1273c44af134cb`.
- macOS ARM: 394 file/symlink paths, 387 identical, seven differing physical files.
- macOS Intel: 393 file/symlink paths, 385 identical, eight differing physical files.
  No missing/extra paths; version `0.7.84`, correct arm64 / x86_64 executable slices.
  These counts preserve symlinks as links and do not double-count their targets;
  they supersede worker totals using a different traversal convention.
- Windows: 337 payload files, 320 identical, 17 differing; no missing/extra files.
  Rebuilt custom `xray.exe` equals the published binary exactly:
  `7d453decf5066e8d959c949c39b29e513c65013010df4613f81c274242d0be92`.

Machine-readable inventories are in [pipeline/0.7.84/evidence](../pipeline/0.7.84/evidence/).
Checks compare actual package bytes, not filenames or prior completion messages.

## Approved Intel correction after the audit

The original comparison below remains historical evidence. The owner subsequently
approved rebuilding and publishing the Intel DMG with freshly compiled x86_64 Xray.
The corrected package SHA-256 is
`c1c3d6a6b8ba928315cf001ad64dec71f2a02837a0a772c3a17c71979abad17d`.
The mounted DMG passed architecture and ad-hoc signature verification. Its own Xray
executed a real loopback HTTP measurement under Rosetta; no tunnel or GUI was started.
See [release provenance](RELEASE.md) for the current asset and archived original.

A fresh ELF-section comparison also narrows the native-equivalence claim:
`libdartjni.so` differs only in build ID on all three Android ABIs; `libxray.so`
differs only in build IDs on ARM32/x86_64. Other libraries include instruction-byte
differences as well as paths, metadata and layout differences. No performance
benchmark or universal semantic-equivalence proof was performed.
See [section evidence](../pipeline/0.7.84/evidence/intel-xray-fix-android-elf-sections.json).

## Original audit findings (historical)

### Intel release lacks desktop Xray

The published `Portal_Mac_X86.dmg` has no `Contents/MacOS/xray`. The rebuilt Intel
package preserves that absence. The ARM release and rebuilt ARM package include it.
This is a packaging gap in the published Intel artifact; reproducing the omission
is not proof that the Simple Portal mode works. No Xray was silently added to the
release during this audit.

The Intel release's `AssetManifest.bin` also references `assets/images/.DS_Store`,
although that file is absent from the package. The clean-source rebuild omits this
dangling entry. It is a genuine asset-manifest difference, not signing noise.

### Windows uses a platform overlay and different native build recipe

The published Windows source variant includes the three Go edits preserved in
`pipeline/0.7.84/overlays/windows-stage.patch`. The tag alone does not include them.
The rebuild applies that overlay only to its Windows copy. Released Go core metadata
records Go 1.27.4 macOS cross-compilation; the Windows rebuild used Go 1.27.0 natively.
A matching source/control build is useful evidence, but does not make these two
packaged cores byte-identical. Helper and manifest hashes were regenerated as a pair.

### Native inputs must be versioned independently from generated binaries

The historical Android Xray wrappers are now retained under
`pipeline/0.7.84/native/xray-android/`, with pinned module files and a build driver.
The desktop CLI extension was recovered from original creation commands (session
`20261111_194415_0b9d721b`, messages 200418, 200420, 200422), not reimplemented from
an inferred behavior. It lives under `pipeline/0.7.84/native/xray-cli/` as a patch
against pinned Xray commit `676eaf66f8f05d4d558ee7a74b4736623d3feeb9`.

A claim that these sources were irretrievably lost was disproved by the history
lookup. Missing `StopMeasure` in a linked executable was dead-code elimination,
not proof of different source. The recovered Windows binary matches exactly;
the reusable driver was then executed independently by the parent from a fresh
clone and also produced that exact Windows hash. Its default empty local module
proxy avoids Go 1.27.4's special `GOPROXY=off` pseudo-version lookup behavior.
See `evidence/xray-cli-parent-rebuild.json` for the actual executed receipt.

## Release build inputs recovered

- APK: `PORTAL_PATCH=286`, `PORTAL_VERSION_NAME=0.7.84`, `--env stable`.
  Frozen source `PATCH` remains 285; the released value is an explicit environment input.
- Actual local rebuild: Flutter 3.47.9, Go 1.27.4, NDK 28.2.13676358 / API 26,
  JDK 17, Xcode 27.2; Windows Flutter 3.47.9 / Dart 3.13.7 / VS 2022 / Rust 1.99.0.
  Workflow pins are not automatically the toolchain used for published packages.
- ARM64 APK was built explicitly for one ABI; ARM32/x86_64 splits and universal
  reflect the multi-ABI build. `NativeAssetsManifest.json` depends on that choice.
- macOS Intel needs `FLUTTER_XCODE_ARCHS=x86_64` and a matching manually built core;
  `--arch amd64` alone is not evidence of compiler targeting.
- Signing inputs remain private. No keystore, password or raw build/device log is published.

## Limits

Exact package equality remains false. No new device acceptance was requested or run.
Do not promote the verification outputs to release assets. Repairing the Intel
payload or changing application behavior is a separate approved change, not cleanup.
