# Reproducible release build

`pipeline/release/build_release.py` builds the Portal 0.7.88 artifact matrix from a
clean Git checkout. It is a thin orchestrator around the recipes that were already
exercised in this repository; it does not replace `setup.dart` and does not modify the
product tree.

```text
android   Portal-android-arm64-v8a.apk
          Portal-android-armeabi-v7a.apk
          Portal-android-x86_64.apk
          Portal-android-universal.apk
macos     Portal-macos-arm64.dmg
          Portal-macos-amd64.dmg
windows   Portal-windows-amd64.zip
          Portal-windows-amd64-setup.exe
```

The published GitHub names are written beside each canonical artifact:
`Portal.apk`, `Portal_legacy.apk`, `Portal_x86-64.apk`, `Portal_universal.apk`,
`Portal_Mac_ARM.dmg`, `Portal_Mac_X86.dmg`, `Portal_Win_x64.zip`,
`Portal_Win_x64.exe`. Both names have the same measured SHA-256.

## Host matrix

| Target | Host | Required tools |
|---|---|---|
| Android four APKs | any host with the SDK/NDK | Flutter/Dart, JDK 17, Android SDK + NDK `28.2.13676358`, Go `1.27.4` |
| macOS ARM + Intel DMGs | macOS | Xcode, `create-dmg`, Flutter/Dart, Go `1.27.4` |
| Windows ZIP + installer | Windows | Flutter/Dart, Go `1.27.x` (1.27.0 host accepted for core/helper), Visual Studio 2022, Rust `1.99.0`, Inno Setup 6, externally built 1.27.4 `xray.exe` + receipt |

`dart setup.dart` has no desktop cross-compile path: the driver refuses a Windows build
on a non-Windows host and a macOS build on a non-macOS host.

## Inputs are explicit

Nothing in the public driver points at a builder's home directory. Every path below is
a flag; the equivalent environment variable is only inherited when it was already set
by the operator.

| Flag | Used for |
|---|---|
| `--repo` | Git checkout to archive (default: this repository) |
| `--work` | Unique run directory (default: `<repo>/.release-work`, git-ignored) |
| `--output` | New artifact directory; an existing path is refused |
| `--xray-source` | Clean local Xray-core checkout at `cb0b20ee851d7fd68a903756b0c6ae3cd6486349` (v26.12.22, pinned in `native/xray/go.mod`) |
| `--go` | Go `1.27.4` executable |
| `--dart`, `--flutter` | Dart/Flutter from the same SDK |
| `--ndk` | NDK `28.2.13676358` (Android) |
| `--java-home` | JDK 17 (Android) |
| `--android-home` | Android SDK root |
| `--android-user-home`, `--gradle-home`, `--pub-cache` | Caches; no shared cache is written by the driver itself |
| `--keystore`, `--signing-properties` | Android release signing inputs (paths only; passwords are never read or printed) |
| `--apksigner` | `apksigner` from the supplied Android build-tools; also found under `--android-home/build-tools` |
| `--desktop-xray-bin`, `--desktop-xray-receipt` | Windows only: cross-built pinned `xray.exe` and its build receipt, used instead of the local pinned CLI build |
| `--allow-debug-sign` | Explicit opt-in to a debug-signed, `.dev` Android build; published aliases are not written |
| `--apple-developer-id` | macOS Developer ID signing identity |
| `--allow-unsigned` | Explicit opt-in to an ad-hoc signed local DMG |
| `--expected-core-sha256` | Optional additional Windows core-hash gate |
| `--archs` | macOS architectures (default `arm64,amd64`) |
| `--allow-toolchain-drift` | Downgrade the Go/NDK/Flutter/JDK version gate to a warning |

### Preparing the Xray checkout on a new host

The driver never downloads it. Prepare a clean local checkout of
`https://github.com/XTLS/Xray-core` at the pinned commit:

```bash
git clone https://github.com/XTLS/Xray-core.git /path/to/xray-core
git -C /path/to/xray-core checkout cb0b20ee851d7fd68a903756b0c6ae3cd6486349
git -C /path/to/xray-core rev-parse HEAD   # must print cb0b20ee851d...
```

All release Xray builds use `native/xray/build.py` from the archived Portal source.
The desktop receipt mode verifies the upstream commit, clean checkout and exact Go
version before compiling. Its receipt records the Portal recipe digest, including
HTTPing/fallback, compatibility code and the archived base CLI patch. Cached Go
modules must already be present; the release driver does not fetch them.

## Commands

Show the recipe without touching anything:

```bash
python3 pipeline/release/build_release.py plan \
  --repo /path/to/portal \
  --xray-source /path/to/xray-core \
  --ndk /path/to/android-ndk/28.2.13676358
```

Android (four APKs):

```bash
python3 pipeline/release/build_release.py android \
  --repo /path/to/portal \
  --output /path/to/new-output/android \
  --xray-source /path/to/xray-core \
  --go /path/to/go1.27.4/bin/go \
  --dart /path/to/flutter/bin/dart \
  --flutter /path/to/flutter/bin/flutter \
  --ndk /path/to/android-ndk/28.2.13676358 \
  --java-home /path/to/jdk-17 \
  --android-home /path/to/android-sdk \
  --apksigner /path/to/android-sdk/build-tools/37.0.0/apksigner \
  --keystore /path/to/keystore.jks \
  --signing-properties /path/to/local.properties \
  --pub-cache /path/to/pub-cache \
  --gradle-home /path/to/gradle-home
```

The driver sets `PORTAL_PATCH=299` and `PORTAL_VERSION_NAME=0.7.88`, builds all three
`libxray.so` ABIs from the pinned Xray checkout, stages them in
`android/app/src/main/jniLibs/<abi>/`, and runs the two documented passes:

1. `setup.dart android --env stable` (three splits and the universal APK);
2. `setup.dart android --env stable --arch arm64` (the published arm64 split carries
   one ABI in its `NativeAssetsManifest.json`).

macOS (both architectures by default):

```bash
python3 pipeline/release/build_release.py macos \
  --repo /path/to/portal \
  --output /path/to/new-output/macos \
  --xray-source /path/to/xray-core \
  --go /path/to/go1.27.4/bin/go \
  --dart /path/to/flutter/bin/dart \
  --flutter /path/to/flutter/bin/flutter \
  --allow-unsigned
```

For a distributable image replace `--allow-unsigned` with
`--apple-developer-id "Developer ID Application: ..."`. The driver sets
`FLUTTER_XCODE_ARCHS=x86_64` for Intel and `arm64` for ARM. When the target differs
from the host, it builds the matching `darwin/<arch>` core before the hook runs, because
the Dart hook deliberately skips a non-host macOS slice.
Each Xray build uses `--target desktop --receipt` with `GOOS=darwin` and the
corresponding `GOARCH`. The resulting binary is passed to `setup.dart` through
`PORTAL_XRAY_BIN`; its architecture and Portal HTTPing/fallback guard still apply.

To build just the desktop Xray inputs (no app packaging), use a new output directory
for each target. For example, cross-build the Windows input on macOS:

```bash
GOOS=windows GOARCH=amd64 GOPROXY=off GOMAXPROCS=4 \
  python3 native/xray/build.py --target desktop --receipt \
  --source /path/to/xray-core --output /path/to/new-xray-windows-amd64 \
  --go /path/to/go1.27.4/bin/go
```

Use `GOOS=darwin GOARCH=arm64` or `GOOS=darwin GOARCH=amd64` for the Mac inputs.
The output contains `xray.exe` (Windows) or `xray` (macOS), plus `receipt.json`.
Copy the Windows binary and receipt together to the Windows builder. Use the same
Portal recipe there; a stale recipe digest is rejected.

Windows (on Windows):

```powershell
python pipeline\release\build_release.py windows `
  --repo C:\src\portal `
  --work C:\p --run-id w1 `
  --output C:\out\windows `
  --desktop-xray-bin C:\src\xray-cross\xray.exe `
  --desktop-xray-receipt C:\src\xray-cross\receipt.json `
  --go C:\dev\go\bin\go.exe `
  --dart C:\dev\flutter\bin\cache\dart-sdk\bin\dart.exe `
  --flutter C:\dev\flutter\bin\flutter.bat `
  --pub-cache C:\Users\me\AppData\Local\Pub\Cache
```

Windows requires a short workspace and short run ID: MSBuild plugin `.tlog`
paths can exceed MAX_PATH even when long paths are enabled in the OS. The driver
rejects source roots longer than 40 characters before compiling; choose a fresh
run ID such as `w1` below `C:\p`. Run from the Visual Studio Developer Command
Prompt, or call `VsDevCmd.bat -arch=amd64 -host_arch=amd64` first. Set
`RUSTUP_TOOLCHAIN=1.99.0-x86_64-pc-windows-msvc` when that installed toolchain is
used, avoiding unintended cross-target installation from a toolchain file.

The Windows host is allowed to use Go 1.27.0 for the app core and helper. The
desktop Xray CLI is built with Go 1.27.4 elsewhere (for example on the Mac) and
supplied as `--desktop-xray-bin` plus `--desktop-xray-receipt`; this path does not
need `--xray-source`. The driver validates the receipt against the archived
`native/xray/build.py` recipe: actual SHA-256/bytes, pinned upstream commit and
module version, base patch and full Portal recipe digests, Go version, and
`windows/amd64` target. It also checks the binary's PE architecture and
`portal-xray-ping-v2` capability. Historical 0.7.84 receipts are rejected.
If the pair is omitted, supply `--xray-source` and Go 1.27.4: the Windows driver
builds the same Portal recipe locally and validates its generated receipt.
`dart.bat` is invoked through `cmd /c`, never directly (Windows `WinError 193`).

`pipeline/0.7.84/overlays/windows-stage.patch` is applied only to the isolated
`--work` source copy. The product checkout never receives it. The driver verifies the
patch digest against `overlays/REGISTRY.json`, applies it with `core.autocrlf=false`,
then runs `setup.dart windows --env stable --targets zip,exe --arch amd64`. It checks the built
`FlClashCore.exe` against `manifest.json` (and against `--expected-core-sha256` if
given), the helper executable, the exact Windows Xray hash, and the ZIP entries before
copying the artifacts. The installer is hashed and PE-checked; it is never run.

Everything the host can build:

```bash
python3 pipeline/release/build_release.py all ...
```

Verify a finished directory from copies alone:

```bash
python3 pipeline/release/build_release.py verify --output /path/to/new-output/android
```

## Source preparation

Each platform run materializes `git archive HEAD` into a unique directory below
`--work`. Tracked files only, no `.git`, no untracked or ignored files. The archive is
kept beside the source tree. The overlay for Windows is applied to that copy with
`git apply`; a copy is never modified after its build starts and no file is deleted.

This means a build uses the commit, not whatever happened to be in the working tree.
The receipt records the commit and whether the original working tree was dirty. Commit
the release changes (including `setup.dart`) before invoking the driver; an uncommitted
edit is deliberately not copied into the build.

## Package guards

A build is not complete when `setup.dart` returns. The driver inspects packages and
fails the run on any mismatch:

- **APK**: valid ZIP, `AndroidManifest.xml` present, `classes.dex` present, package
  `io.portal.xfc`, exactly the expected ABI set (one ABI per split, all three for
  universal), `libxray.so` hash equal to the library just compiled for that ABI,
  `libapp.so`/`libclash.so` present, `versionName` equal to `--version`, and
  `versionCode` whose last three digits equal `--patch` (286 for the published build).
  `AndroidManifest.xml` is read directly as binary AXML; no `aapt`/SDK tool is required.
  Signing is checked with the supplied SDK's `apksigner verify --print-certs`; the
  driver records the certificate SHA-256 and refuses when the four variants carry
  different signers. A receipt without that digest is not accepted as verified.
- **macOS**: the final DMG is mounted read-only, the app version is read from the
  bundled `Info.plist`, and `Portal`, `FlClashCore` and `xray` are checked as Mach-O
  for the requested architecture. The app's code signature is verified with
  `codesign --verify --deep --strict` and the expected ad-hoc/Developer ID identity is
  asserted. The mount is detached in `finally`; the DMG hash is also verified.
- **Windows**: `Portal.exe`, `FlClashCore.exe`, `PortalHelperService.exe` and
  `xray.exe` exist; the core is x86-64; `manifest.json.coreSha256` equals the measured
  core; the helper is present; `xray.exe` equals the CLI just compiled or the externally
  supplied pinned binary whose receipt was validated; the ZIP contains those native
  files with those hashes. Inno Setup's bootstrap is accepted as PE32 i386 (the real
  published installer is `0x14c`) or x64; the payload executables are still x64.

`verify` recomputes every receipt hash, every alias hash and `SHA256SUMS`, then repeats
the APK/package/DMG/ZIP/PE guards from the copied files. An empty artifact list is
rejected. `verify` on macOS mounts and detaches the DMG again; on Android it requires
`apksigner` from the supplied SDK.

## Output receipt

`RECEIPTS.json` contains the source commit and archive hash, overlay hash and patched
file hashes, actual toolchain versions, signing mode, per-artifact byte size/SHA-256,
the guard result, and the alias map. `SHA256SUMS` lists canonical names and aliases.
No password, keystore content or private-key material is copied into the output.

## Offline and cache policy

- Go: `GOPROXY=off`, `GOTOOLCHAIN=local`, `GOWORK=off` for the core; the desktop Xray
  CLI driver uses a fresh empty local file proxy instead of the literal `off`, because
  Go 1.27.4's cached-module fallback can otherwise change the embedded main-module
  version. Both forms are offline.
- Rust: `CARGO_NET_OFFLINE=true`.
- Dart: the driver runs `flutter pub get --offline` before the build. If a package is
  missing from `PUB_CACHE`, the build fails instead of downloading it. `--skip-pub-get`
  is only for an already-provisioned `.dart_tool`.
- Flutter engine artifacts and Android Gradle dependencies are not fetched by this
  driver. A new host must have them cached/prefetched; otherwise the underlying
  `flutter`/Gradle invocation fails, and that failure is visible in the run log.

## Limits

- Packages are **not** asserted byte-identical to the 0.7.84 GitHub assets. Go build
  IDs, embedded build paths, Dart AOT paths and code signatures differ; the evidence
  in `pipeline/0.7.84/evidence/` explains the section/function-level comparisons.
- The published Intel DMG did not contain `xray`. This driver stages the matching
  Intel Xray binary in both DMGs. That is a packaging fix, not exact reproduction of
  the published Intel payload; the limitation is recorded in the receipt.
- The Windows helper embeds the hash of the core built in that run. The published
  helper was built against the published core (`b1983a…`); a rebuilt core has a
  different hash. `manifest.json` and the receipt record the actual pair.
- Android arm64 is built twice by design (multi-ABI pass, then an explicit arm64
  pass). This is what makes its `NativeAssetsManifest.json` match the published
  single-ABI split. It costs roughly one extra arm64 build.
- Signing inputs are external. Without release signing Android produces a `.dev`
  debug-signed APK only when `--allow-debug-sign` is explicit; macOS refuses to cut a
  DMG without a Developer ID unless `--allow-unsigned` is explicit.
- The Windows installer is not installed or executed by this driver.
- No claim is made about runtime behavior (TUN, routes, server connectivity) or
  Gatekeeper acceptance on another Mac.

## Tests

```bash
python3 pipeline/release/test_build_release.py
```

The tests use temporary Git repositories, synthetic APKs and, on macOS, a tiny
throwaway DMG. They do not invoke Go, Flutter, Gradle or the network. They cover output
refusal, isolated source/overlay handling, overlay digest rejection, real hash receipts
and alias verification, empty-receipt rejection, binary AXML package/version parsing,
APK ABI/Xray/version/signing guards, the two-pass Android recipe, Windows batch wrapping,
Inno i386 bootstrap acceptance, external Xray receipt validation, Mach-O unknown-CPU
rejection, read-only DMG mount/detach verification, and the absence of host-specific
paths in the plan.
