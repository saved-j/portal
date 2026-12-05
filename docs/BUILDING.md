# Building Portal at v0.7.84

Commands below come from `setup.dart`, `build.sh`, Gradle and the release workflow at
`daca3a1`. A command present in source is wired, not proven to produce or run a binary.

The follow-up [rebuild verification](REBUILD_VERIFICATION.md) records executed
compilers, actual toolchain versions, explicit release inputs and payload mismatches.
Recovered native recipes are [here](../pipeline/0.7.84/native/README.md).

## 1. Three different gates

| Gate | What it proves | Command | Does not prove |
|---|---|---|---|
| Structural replay | patches reproduce the product tree | `./apply.sh <series> verify` | code compiles |
| Build | native inputs link and an artifact lands in `dist/` | `dart setup.dart <platform> --env stable` | the artifact installs or connects |
| Runtime | install, launch, tunnel, switch | device/desktop run + logs | reproducibility |

`apply.sh verify` compares tree hashes against `pipeline/<series>/REGISTRY.json` for the series
named in `pipeline/CURRENT` (base `5b4d0669`). "Build succeeded" means packaging finished.

## 2. Host matrix

`build.sh`'s `host_guard` refuses the wrong OS; `setup.dart` has no cross-compile path. There
is no iOS target: `build.sh ios` says why and exits 1.

| Target | Host | Artifact family |
|---|---|---|
| Android APK | any host with Flutter + SDK/NDK + Go | 3 ABI splits + universal APK |
| macOS DMG | macOS only (`xcodebuild` required) | `Portal-macos-<arch>.dmg` |
| Linux deb/rpm/AppImage | Linux only | `Portal-linux-<arch>.<fmt>` |
| Windows zip/setup.exe | Windows only | `Portal-windows-<arch>.zip`, `...-setup.exe` |

Linux also needs `ninja-build libgtk-3-dev libayatana-appindicator3-dev libsecret-1-dev`,
`rpm`/`patchelf`, `libfuse2` and `appimagetool` in `/usr/local/bin` (`_ensureLinuxDependencies`).

## 3. Toolchain pins (from this tree)

| Tool | Pin | Evidence |
|---|---|---|
| Flutter | **3.47.6** in the release workflow | `.github/workflows/build.yaml:17` |
| Dart | `>=3.10.0 <4.0.0` | `pubspec.yaml:6` |
| Go | module `go 1.27.0`; CI 1.27.1 | `core/go.mod:3`, `build.yaml:18` |
| Rust | 1.99.0 + 9 targets | `plugins/rust_api/rust/rust-toolchain.toml` |
| JDK | 17 | `android/app/build.gradle.kts:71-73` |
| Gradle | 9.8.0 | `android/gradle/wrapper/gradle-wrapper.properties` |
| AGP / Kotlin | 9.4.1 / 2.4.20 | `android/settings.gradle.kts:20-22` |
| Android SDK / NDK | compile 37 / target 37 / min 24; NDK 28.2.13676358 | `android/gradle/libs.versions.toml` |
| Xcode | 26.3, else 26.2 | `build.yaml:169,423` |
| Inno Setup 6 / create-dmg | installed by the build only with `PORTAL_INSTALL_DEPS=1` (create-dmg) or not at all (Inno) | `setup.dart:952-955,1443-1467` |

The archived original `BUILD.md` named Flutter 3.47.9 and a missing
`build/xray-lib.sh`. This table records source pins, not a proven receipt for every
published package; actual toolchains and native inputs must be recorded per build.

## 4. Environment

`build.sh` sets defaults, then everything can be overridden or supplied explicitly:

```bash
export JAVA_HOME=/path/to/jdk-17
export ANDROID_HOME=/path/to/android-sdk
export PATH="/path/to/flutter/bin:$HOME/.cargo/bin:/path/to/go/bin:$PATH"

./build.sh get        # flutter --version && flutter pub get
```

It defaults `ANDROID_USER_HOME`, `GRADLE_USER_HOME` and `PUB_CACHE` under `$HOME/.work`.
`PORTAL_CHINA_MIRRORS=1` sets engine/rustup mirrors only, not `PUB_HOSTED_URL`.
`setup.dart` writes `env.json` = `{"APP_ENV":"<env>"}`, then builds with
`--dart-define-from-file=env.json` plus `APP_VERSION` and `CORE_VERSION` defines
(`setup.dart:144-156,567-568`).

## 5. Commands and outputs

```bash
./build.sh apk                                   # all ABIs + universal
dart setup.dart android --env stable --arch arm64 # one ABI
APPLE_DEVELOPER_ID="Developer ID Application: …" ./build.sh macos
PORTAL_ALLOW_UNSIGNED=1 ./build.sh macos         # local-only image
dart setup.dart windows --env stable --targets zip,exe
dart setup.dart linux --env stable --targets deb   # deb|rpm|appimage
```

Artifact names are `Portal-<platform>-<arch><ext>` (`setup.dart:416-417`). Android splits are
`armeabi-v7a`, `arm64-v8a`, `x86_64` plus universal (`:25-29,598-625`); `--arch` picks one.

### Flag semantics, as implemented

| Flag / variable | Effect |
|---|---|
| `--env dev/pre/stable` | defaults to **`pre`**; `stable` is required for release identity. Gradle sees it through `APP_ENV` |
| `--arch arm/arm64/amd64` | Android: one ABI. Linux: `--target-platform=linux-x64/arm64`. Windows/macOS: **artifact name and build-directory lookup only** |
| `--targets` | comma list; defaults: android `apk`, linux `deb,appimage,rpm`, macos `dmg`, windows `exe,zip` |
| `PORTAL_VERSION_NAME` | overrides app version; stamps Android `versionName` and macOS `Info.plist` |
| `PORTAL_ALLOW_UNSIGNED` | `1` allows a macOS DMG without a Developer ID |
| `PORTAL_INSTALL_DEPS` | `1` lets the build install `create-dmg` / apt packages / appimagetool |
| `PORTAL_SIGNING_KEYSTORE_PATH`, `PORTAL_SIGNING_PROPERTIES_PATH` | alternate Android keystore and `local.properties` |
| `PORTAL_PATCH` / `PATCH` | Android `versionCode`/`versionName` suffix (file currently `285`) |

## 6. Native inputs: what builds itself, what must exist

| Input | Produced by | Needed for | Missing behaviour |
|---|---|---|---|
| `FlClashCore` (desktop) | `setup` hook `GoBuilder`, `CGO_ENABLED=0`, into `libclash/<os>/` | macOS/Linux/Windows engine | macOS Xcode phase fails; the hook errors on other hosts |
| `libclash.so` (Android) | `:core` Gradle module via `gomobile` | engine on Android | Gradle fails: "needs Go on PATH" |
| `FlClashXHelperService[.exe]` | setup hook `RustBuilder` (Windows/Linux only), embeds core SHA-256 | privileged TUN + process launch | packaging refuses: "has no … for the service the installer registers" |
| `libxray.so` | absent from the original tag build recipe; maintenance adds `pipeline/0.7.84/native/xray-android/build.py` | simple portal on Android | missing library prevents Xray mode; verify each packaged ABI |
| desktop `xray` binary | recovered `pipeline/0.7.84/native/xray-cli/build.py`; stage through `PORTAL_XRAY_BIN`, else `tool/cores/xray-<name>` | simple portal on desktop | missing core prevents this mode; published Intel DMG has this gap |
| Android keystore + 3 passwords | never committed | signed release APK | Gradle signs with debug key and appends `.dev` |
| macOS entitlements | `macos/Runner/Release.entitlements`, `Core.entitlements` | hardened-runtime signing | signing step fails |

Order is fixed: Go core, then Helper, then `manifest.json`
(`plugins/setup/setup_hooks/lib/src/build.dart:45-100`).

### The Xray library is the missing native input

`android/app/src/main/jniLibs/` and `build/xray-lib.sh` do not exist at this commit. The
sources that produced the shipped library are archived at `pipeline/archive/1.03/lib/`
(`main.go`, `measure.go`, `observatory.go`, `jni_bridge.c`); its README pins Xray
**v26.11.9**, NDK **28.2**, API **26**, `c-shared`, copied to
`android/app/src/main/jniLibs/<abi>/libxray.so`.

`build.sh apk` guards only `jniLibs/arm64-v8a/libxray.so` (`build.sh:73,100-135`). With only
that slice, the other APKs build but fail at runtime; supply every ABI you publish.

## 7. Signing and versioning

**Android.** `android/app/build.gradle.kts:8-41` reads `storePassword`, `keyAlias`,
`keyPassword` from `local.properties` (or `PORTAL_SIGNING_PROPERTIES_PATH`) and the keystore
from `keystore.jks` (or `PORTAL_SIGNING_KEYSTORE_PATH`). No keys ⇒ debug signing and the
`.dev` application id, which installs beside a release build instead of upgrading it.
`versionName` = `PORTAL_VERSION_NAME`, else `<pubspec base>_<PATCH>a-portal-duo`;
`versionCode` = `(flutter.versionCode + 5000) / 100 * 100 + patchNumber`
(`build.gradle.kts:87-99`).

**macOS.** Without `APPLE_DEVELOPER_ID`, `setup.dart:627-641` refuses to cut a DMG unless
`PORTAL_ALLOW_UNSIGNED=1`; the app is then ad-hoc signed (identity `-`), but this does not guarantee
Gatekeeper acceptance on another machine. Signing is inside-out over
frameworks, login items and nested binaries (`setup.dart:719-742`). `PORTAL_VERSION_NAME`
rewrites both `CFBundle*Version` keys (`:744-753`). Only the tag workflow notarizes
(`build.yaml:489-517`).

**Version carried into the app.** `APP_VERSION` = `PORTAL_VERSION_NAME`, else a `v…` tag, else
the pubspec base (`setup.dart:159-168,447-453`); `CORE_VERSION` comes from
`build_config.yaml` (`v1.19.34`). Linux packages use the pubspec base version; rpm splits a
hyphenated version into `Version` + `Release` (`setup.dart:1250-1260`).

## 8. The historical Intel macOS command, checked

```bash
FLUTTER_XCODE_ARCHS=x86_64 PORTAL_ALLOW_UNSIGNED=1 PORTAL_VERSION_NAME=0.7.84 \
  dart setup.dart macos --env stable --arch amd64
```

- Portal reads `--env`, `PORTAL_ALLOW_UNSIGNED`, `PORTAL_VERSION_NAME` and `--arch`.
- **Flutter SDK** reads `FLUTTER_XCODE_*`: `packages/flutter_tools/lib/src/ios/xcodeproj.dart`,
  `environmentVariablesAsXcodeBuildSettings`, strips the prefix and passes build settings
  to Xcode. `src/macos/build_macos.dart` includes these settings in its invocation.
  Therefore absence of a Portal-side reader does not make the variable ineffective.
- `--arch amd64` alone is an output-label selection, not proof of Intel machine code.
  Check the actual xcodebuild command and every bundled Mach-O architecture.
- The Go hook can skip non-host slices; provide a matching darwin/amd64 core before
  the Xcode staging gate. A historical build used `GOOS=darwin GOARCH=amd64 CGO_ENABLED=0
  GOPROXY=off go build -tags=with_gvisor -o ../libclash/macos/FlClashCore ./cmd/core`
  from `core/`, with the release core version supplied through linker flags.

An Intel host is not categorically required for a macOS x86_64 build. The historical
Intel package was built on Apple Silicon; this maintenance pass did not rebuild it.
Runtime on any specific Intel/OCLP machine remains a separate gate. The Intel CI
Impeller setting is not proof of a deadlock or a universal compatibility fix.

## 9. Checks that exist in the tree

```bash
bash -n build.sh
flutter analyze lib/
dart run tool/test.dart
```

CI also runs the `dart`, `plugins`, `go` (wrapper + Android library), `android`, `rust` and
`windows-helper-test` jobs, including 75% coverage.

## 10. What this tree does not contain

- `libxray.so`/`build/xray-lib.sh` absent; `jniLibs/`, `build/`, `dist/`, `libclash/`,
  `tool/cores/` generated or absent; no keystore, certificate or signing keys.
- The original tag has no complete per-artifact provenance receipt. This maintenance
  copy adds the actual release-asset inventory in [RELEASE.md](RELEASE.md); do not
  infer published platforms or native-input provenance from the CI matrix alone.
