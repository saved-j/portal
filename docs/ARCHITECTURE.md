# Portal architecture, as built at v0.7.84

This describes the tree at `daca3a1` (`maintenance/consolidate-0.7.84`), not a target design.
Every statement below is traceable to the file named beside it. Build steps and host
requirements live in `docs/BUILDING.md`; the patch series is described only at its boundary.

## 1. Runtime shape

Portal is one Flutter application with three native parties: the Go engine, the Xray child,
and (on Windows/Linux) a Rust Helper service. There is no second UI process.

Boot order (`lib/main.dart:17-60`):

1. `RustLib.init()` loads the `rust_api` native library.
2. `system.init()` resolves paths and platform facts.
3. `bootstrap.init()` builds the Riverpod `ProviderContainer`
   (`lib/bootstrap.dart:41-141`): single-instance data-directory claim, stable-import
   settlement, profile-generation and rollback recovery, migration, boot guard.
4. `FlClashHttpOverrides.trustCoreRoots()` installs the pinned CA bundle, then `runApp`.

`lib/application.dart:24-60` composes the manager stack: `AppStateManager > CoreManager >
ConnectivityManager > VpnManager` on Android (or `WindowHeaderContainer` on desktop), wrapped by
`WindowManager > TrayManager > HotKeyManager > ProxyManager` on desktop, or
`AndroidManager > TileManager` on Android, then `AppEnv > Locale > Status > Theme`.
`globalState` (`lib/state.dart:14-141`) holds the container and the window/tray/navigation/
notification ports.

## 2. Layers and what each owns

| Layer | Location | Owns |
|---|---|---|
| Screens | `lib/pages/`, `lib/views/`, `lib/features/` | rendering, forms, profile editor, portal screens |
| Widgets/theme | `lib/widgets/`, `lib/ui/`, `lib/l10n/` | reusable UI, generated theme/localisation |
| State | `lib/providers/`, `lib/providers/state/`, `lib/providers/actions/` | Riverpod state, actions, portal rows/status |
| Persistence | `lib/database/` | Drift database, schema version 24 (`database.dart:56`) |
| Domain | `lib/core/` | profile generation/rollback, subscription handling, core driving |
| Platform bridge | `lib/plugins/`, `lib/manager/` | MethodChannels, Rust FFI, lifecycle managers |
| Android native | `android/app`, `android/service`, `android/common`, `android/core` | VpnService, portal coordinator, JNI, gomobile core |
| Desktop native | `services/helper`, `lib/core/desktop` | privileged process launch, TUN, Xray child |
| Go core | `core/` + `core/third_party/` | Prizrak-Core (mihomo fork) |
| Packaging | `setup.dart`, Gradle, Xcode project, `windows/packaging`, `linux/` | artifacts in `dist/` |

## 3. Two cores, one tunnel

The engine is **Prizrak-Core**, a vendored mihomo fork (`core/go.mod:10` replaces
`github.com/metacubex/mihomo` with `./third_party/prizrak-core`; `sing-tun` is also patched).
It is the only mihomo-line core; the network mode runs it.

It reaches the app in two different shapes:

- **Android**: the `:core` Gradle module runs `gomobile bind` over `core/` and renames the
  resulting `libgojni.so` to `libclash.so` (`android/core/build.gradle.kts:35-63,132-224`).
  It needs a Go toolchain on `PATH` and fails with a named error if absent.
- **Desktop**: the `setup` build hook compiles `./cmd/core` with `CGO_ENABLED=0` for the
  requested target and writes `libclash/<os>/FlClashCore` (`plugins/setup/setup_hooks/lib/src/go_builder.dart`,
  `target.dart`). The macOS Xcode target copies that file into the bundle and fails if a
  requested `ARCHS` slice is missing (`macos/Runner.xcodeproj/project.pbxproj:373`).

The child is **Xray**, retained for the simple portal:

- **Android**: `libxray.so` is a c-shared library loaded in-process with
  `System.loadLibrary("xray")`; `XrayPlugin.kt` declares `XrayStart/XrayStop/XrayVersion/
  XrayMeasure/XrayObservatory` as `external fun` (`android/app/src/main/kotlin/com/follow/
  clashx/plugins/XrayPlugin.kt:101-132`). This implementation passes the TUN descriptor
  to the in-process library. Historical native sources are in
  `pipeline/archive/1.03/lib/`; this tag does not include a complete library build
  recipe (see `docs/BUILDING.md` §6).
- **Desktop**: the child is a process, started from the bundle (or `PORTAL_XRAY_BIN`), listening
  on a loopback SOCKS inlet that the engine's tunnel feeds (`lib/core/desktop/xray_child.dart`).

## 4. Who owns portal state

`Mode` is `rule | global | direct` (`lib/enum/enum.dart:118`). A fresh profile opens in the
simple portal: `Mode.global` with `VpnOptions.xrayTun` set
(`lib/models/clash_config.dart:2148`, `lib/models/core.dart:100`); desktop proxy state keys off
that (`lib/providers/state/proxies.dart:87-104`).

Ownership is split deliberately:

- **Native transaction owner (Android)**: `PortalRuntimeCoordinator` serialises start, stop and
  switch under one lock, publishes `generation`, `phase`, `owner`, `fdEpoch`
  (`android/app/src/main/kotlin/com/follow/clashx/PortalRuntimeCoordinator.kt`).
  `PortalRuntime` and `PortalTelemetry` in `android/common/.../common/` hold the record and its
  logs; `XrayTun`/`XrayTunHolder` own descriptor duplication and the "no interface, no start"
  veto; `VpnService` establishes the tun (`android/service/.../VpnService.kt`).
- **Dart mirror**: `lib/plugins/portal_runtime.dart` defines `PortalOwner`,
  `PortalRuntimeStatus` and the `portalRuntime` channel; `lib/providers/state/portal_status.dart`
  turns it into state, and clears a running clock when an `Active` record loses its owner.
- **Row ownership**: `lib/providers/state/portal_rows.dart` keeps engine rows and child rows in
  separate notifiers. A row set is shown only when owner and mode agree; `held`, `cache`,
  `profile` and `servers` are explicit fallbacks, never another owner's live list.
- **Desktop**: `lib/core/desktop/lifecycle.dart` drives the core through
  `DesktopCoreLauncherResolver`. Windows/Linux use the Helper; macOS runs the core directly,
  preferring an elevated copy when one matches the bundle byte-for-byte
  (`lib/common/system.dart:171-190`, `lib/common/path.dart:66`).

## 5. Desktop privilege split

The Rust Helper (`services/helper`) exists so the engine can open a TUN without the UI running
as root. `main.rs` dispatches to the Windows service, the Linux unit, or a plain async runtime.
Its HTTP surface is local-only (loopback TCP or, on Linux, a Unix socket, plus a host-header
check): `GET /ping`, `POST /start`, `POST /stop`, `GET /logs`
(`services/helper/src/service/hub.rs:808-855`), and requests with an `Origin` header or a
non-local `Host` are rejected. Names follow the binary (`PortalHelperService` /
`PortalPreHelperService`, `service/identity.rs:24-73`), so renaming the file at packaging
time would orphan the service.

Dart's `HelperClient` (`lib/core/desktop/helper_client.dart`) speaks to that surface — a Unix
socket on Linux (the URL host is a placeholder), a registry-published localhost port on
Windows — and checks the core's SHA-256 against the bundled `manifest.json` before trusting the
Helper. `launch_policy.dart` maps Windows policy errors (225, 577, 1260) to a distinct failure
instead of a generic crash.

## 6. Android module map

| Module | Contents |
|---|---|
| `:app` | `MainActivity`, `ServiceController`/`ServiceStateMachine`, `PortalRuntimeCoordinator`, plugins (`ServicePlugin`, `XrayPlugin`, `PortalRuntimePlugin`, `TilePlugin`, `BatteryPlugin`) |
| `:service` | `VpnService`, `ProxyService`, notification modules, `NetworkObserver` |
| `:common` | `PortalRuntime`, `PortalTelemetry`, `XrayTun`, `RequestCodes`, `RunIntentArbiter`, `BroadcastLease` |
| `:core` | `Core.kt` binding `Mobile.startTun/updateDns/forceGC` for the gomobile library |

Telemetry is written to the app's external files directory as `portal-status.log`,
`portal-transitions.log` and `xray.log` (`android/common/.../PortalTelemetry.kt`); that is the
runtime evidence surface, not a control path.

## 7. Profiles, subscriptions, persistence

Profiles are files on disk plus rows in Drift. Their lifecycle is explicit:

- `lib/core/profile_generation.dart` writes a generation and its private path
  (`profile_private_path.dart`); `profile_restore.dart` recovers at boot; `profile_rollback*.dart`
  rotates and restores previous generations.
- Every accepted subscription download, including the first or an unchanged
  response, is sealed in a private `.rollback.download.*` snapshot. These
  receipts are retained independently of the previous working restore slots.
  Only a successful core start records a working verdict for the captured
  config identity and connection time; a download or parser success does not.
  Manual restore parses the candidate bytes (and builds the Xray child
  document) before opening the file/metadata transaction. Invalid candidates
  leave the current files, metadata and route intact and report restore failure.
- Subscriptions have one parser per format (`subscription_formats.dart`,
  `xray_subscription.dart`, `wireguard_import.dart`), a health/availability ledger
  (`subscription_health.dart`, `subscription_availability.dart`, `subscription_refresh_failures.dart`)
  and a generation counter for refreshes (`refresh_generation.dart`).
- Panel and measurement helpers are `panel_api.dart`, `xray_measure.dart`, `xray_ping.dart`.

Screens go through providers and actions rather than reading these files.

## 8. Plugins and platform surfaces

| Package | Role |
|---|---|
| `plugins/rust_api` | flutter_rust_bridge surface: `api`, `editor` (syntax/format), `hotkey`, `ipc`, `script`; built by its own hook |
| `plugins/proxy` | desktop system-proxy control |
| `plugins/window` | window chrome, sizing, close-to-tray |
| `plugins/tray` | tray icon/menu on macOS/Linux/Windows |
| `plugins/wifi_ssid` | current SSID on Android/macOS/Windows/Linux |
| `plugins/code_forge` | in-app code editor support |
| `plugins/setup` | the Go/Rust build hook described above |

Updates read GitHub releases of `saved-j/portal` (`lib/common/constant.dart:133`) and accept only
Portal's published names (`lib/features/update/asset.dart:61-117`); nothing from another project
is accepted under any name.

## 9. Boundary with the patch pipeline

This tree is the product; the grouped series named by `pipeline/CURRENT` reproduces it from
FlClashX `5b4d0669` (`pipeline/<series>/REGISTRY.json`). `./apply.sh <series> verify` compares
tree hashes, which proves **structural replay only** — it does not compile, sign, install or
run anything. Build and runtime gates are separate and are documented in `docs/BUILDING.md`.
