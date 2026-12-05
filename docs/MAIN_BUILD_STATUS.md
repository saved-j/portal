# Main build acceptance

## Actual build gate

The checked-in unified driver built and independently re-verified all eight
published platform outputs without installing or starting Portal:

- Android ARM64, ARM32, x86_64 and universal APKs: correct package/version/ABIs,
  fresh Xray libraries and the released signing certificate.
- macOS ARM64 and Intel DMGs: final images mounted read-only, app/core/Xray
  architectures, version and ad-hoc signatures checked.
- Windows x64 ZIP and Inno installer: real build on savedesktop, pinned custom
  Xray, matching native-file hashes and installer PE bootstrap checked. The
  parent downloaded the outputs and reran the driver's package verification.

[Local-platform receipt](../pipeline/main/LOCAL_BUILD_VERIFICATION.json) ·
[Windows receipt](../pipeline/main/WINDOWS_BUILD_VERIFICATION.json)

Compilation used product commit `6d0d496d101d2272585cd4131369183fee92dace`.
The Windows driver needed two checked-in host-compatibility corrections:
raw LF source archive and checksum-validated CRLF patch normalization. The
successful Windows workspace was `C:\p\w1`; a preflight now rejects excessively
long workspaces before MSBuild. Subsequent repository changes are build-driver,
Git-ignore, documentation and evidence changes, not runtime/UI/engine changes.

Tests: 58 Dart packaging tests; 34 release-driver tests; eight frozen-series
validator tests; cumulative main replay test. Main replay proves pristine
FlClashX plus the frozen series plus registered build corrections matches HEAD.

## Supported entry points

- `python3 pipeline/release/build_release.py plan`
- `python3 pipeline/release/build_release.py android ...`
- `python3 pipeline/release/build_release.py macos ...`
- `python pipeline/release/build_release.py windows ...`
- `python3 pipeline/release/build_release.py verify --output ...`
- `./apply.sh main verify`

Exact required flags, toolchain paths and signing inputs are documented in
[REPRODUCIBLE_BUILD.md](REPRODUCIBLE_BUILD.md). Private keys are external inputs,
not repository files. A clean computer must provision the documented toolchains
and dependency caches; a Git checkout alone is not an SDK installation.

The historical GitHub tag workflow is not the tested release-driver entry point.
It was not executed in this acceptance run. No tag or release assets were changed
by these verification builds. Device/TUN acceptance and bit-identical package
reproduction are not claimed.
