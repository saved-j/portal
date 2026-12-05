# Recovered native inputs for the published 0.7.84 variants

These are additional pinned source/build inputs, not prebuilt libraries and not
new application features. The main 15-patch series still reconstructs the unchanged
published Portal source tag. Native inputs are built separately and staged explicitly.

## Desktop Xray CLI

`xray-cli/portal-measure.patch` applies to Xray-core commit
`676eaf66f8f05d4d558ee7a74b4736623d3feeb9`. It adds the original `measure` subcommand.
`MANIFEST.json` pins source hashes, Go version, flags and the exact released Windows
binary hash. The build driver clones a supplied local checkout into a NEW output
directory; it does not edit the source checkout or install tools.

```bash
python3 pipeline/0.7.84/native/xray-cli/build.py \
  --source /path/to/pinned-Xray-checkout --output /path/to/new-cli-build \
  --goos windows --goarch amd64 --go /path/to/go1.27.4/bin/go
```

The Windows exact-match assertion is a stronger gate than successful compilation.
For macOS use `--goos darwin` and the desired architecture, then stage the binary
through `PORTAL_XRAY_BIN`. The published Intel DMG did not contain Xray; adding it
would be a packaging fix, not exact reproduction of that artifact.

## Android Xray JNI library

`xray-android/lib/` holds the four original Go/C wrapper files. ARM64 uses the
historical in-module layout; ARM32/x86_64 use the pinned standalone `go.mod` and
`go.sum`. All source files have a checksum in `MANIFEST.json`.

```bash
python3 pipeline/0.7.84/native/xray-android/build.py \
  --abi arm64-v8a --source /path/to/pinned-Xray-checkout \
  --output /path/to/new-arm64-build --ndk /path/to/ndk/28.2.13676358 \
  --go /path/to/go1.27.4/bin/go
```

Repeat for `armeabi-v7a` and `x86_64`, with a distinct output directory. Default NDK
host tag is `darwin-x86_64`; override `--host-tag` for another installed NDK host.
All three ABI driver invocations were actually executed by the parent on macOS.
Their receipts are in `../evidence/`; a built library is not automatically byte-equal
to its released counterpart.

Copy each newly built `libxray.so` into the replay tree's
`android/app/src/main/jniLibs/<abi>/libxray.so`. Supply all three ABIs for a universal
APK. Do not copy stale compiled libraries from an older working tree.

Use existing toolchains and cached dependencies by default. The Android driver
defaults to `GOPROXY=off`; the desktop CLI driver uses a fresh empty local proxy
instead, because Go 1.27.4 treats the literal `off` specially when resolving the
main module version from cached `.info` files. This difference changed the embedded
pseudo-version/build ID in a controlled test without changing source. The parent
executed the final CLI driver and reproduced the published Windows Xray hash exactly.
Use the CLI `--goproxy` option only for an explicitly approved dependency fetch.
Neither driver removes outputs or installs/updates toolchains; signing files remain external.

## Full package commands and limits

Use the [build guide](../../../docs/BUILDING.md) together with the
[executed comparison](../../../docs/REBUILD_VERIFICATION.md), not just workflow pins.
For Android export `PORTAL_PATCH=286`, `PORTAL_VERSION_NAME=0.7.84` and private signing
input paths. The asymmetric ARM64-vs-multi-ABI build choice is recorded in the report.
For Windows apply the declared `../overlays/windows-stage.patch` only in the Windows
copy, and record the Go host/version and helper/core hash pair.

These recipes close source-loss gaps. They do not promise byte-identical APK/DMG/EXE
packages across different build directories, compiler versions, caches or signers.
