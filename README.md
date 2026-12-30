<p align="center">
  <img src="docs/assets/portal-logo.png" alt="Portal Duo logo" width="220" />
</p>

<h1 align="center">Portal Duo</h1>

<p align="center">
  <a href="https://github.com/saved-j/portal/releases">Download</a> ·
  <a href="https://github.com/saved-j/portal/discussions">Discussions</a> ·
  <a href="https://github.com/saved-j/portal/issues">Report a bug</a> ·
  <a href="https://4pda.to/forum/index.php?showtopic=1130403">4PDA</a>
</p>

Portal Duo is an open-source, cross-platform VPN client based on FlClashX, powered by Prizrak (Mihomo) and Xray. It combines rule-based routing for individual services with a connection through one selected server.

**Status:** stable beta. **License:** [GPL-3.0](LICENSE).

## How it works

Portal Duo combines two operating modes in one application: rule-based routing for individual services and a connection through one selected server. Each mode has its own settings, server lists and latency measurements. You can switch between modes without restarting the application.

### Portal Network — Prizrak (Mihomo)

Traffic follows the rules in your subscription: different websites and services can use different servers or a direct connection. You can change routes without restarting the application.

### Simple Portal — Xray

A conventional connection through a selected server. The routing settings in the configuration determine which traffic bypasses the tunnel.

Both modes share the same subscription list. Portal Duo supports Clash/Mihomo YAML configurations, server-link lists, including Base64-encoded lists, and Xray JSON. The available modes depend on the format and contents of the configuration: if a subscription is compatible with only one core, the other mode is unavailable for it. The project's own subscription is designed for both modes.

Portal Duo is based on FlClashX, with an interface written in Flutter. Its source code is available under the GPL-3.0 license.

## Features

- Switch modes and servers without restarting the application.
- Rule-based routing and split tunneling.
- Latency measurements performed by the core used for the selected mode.
- Measure an individual server with a long press; Android retains the three most recent results.
- Android application allowlists and blocklists.
- Background subscription updates and use of a previously downloaded configuration when its source is unavailable.
- Android Quick Settings tile control and a notification showing traffic, connection time and server information.
- Dark theme, multilingual interface and a first-launch tutorial.

## Subscriptions and configurations

- Clash/Mihomo YAML.
- Server-link lists, including Base64-encoded lists.
- Xray JSON, including formats used by Happ, Incy and v2rayN.

Compatibility depends on the actual configuration, not just its filename or the application that exported it. A subscription does not automatically provide both modes. You need a compatible subscription or configuration to connect.

## Download and install

The current stable-beta release is **[0.8.10](https://github.com/saved-j/portal/releases/tag/v0.8.10)**.
Choose the package for your operating system and CPU architecture:

- **Android ARM64:** [Portal.apk](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal.apk) · [SHA-256](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal.apk.sha256).
- **Android ARM32:** [Portal_legacy.apk](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal_legacy.apk) · [SHA-256](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal_legacy.apk.sha256).
- **Android x86-64:** [Portal_x86-64.apk](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal_x86-64.apk) · [SHA-256](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal_x86-64.apk.sha256).
- **Android universal:** [Portal_universal.apk](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal_universal.apk) · [SHA-256](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal_universal.apk.sha256).
- **macOS Apple Silicon:** [Portal_Mac_ARM.dmg](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal_Mac_ARM.dmg) · [SHA-256](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal_Mac_ARM.dmg.sha256).
- **macOS Intel:** [Portal_Mac_X86.dmg](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal_Mac_X86.dmg) · [SHA-256](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal_Mac_X86.dmg.sha256).
- **Windows x64 installer:** [Portal_Win_x64.exe](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal_Win_x64.exe) · [SHA-256](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal_Win_x64.exe.sha256).
- **Windows x64 portable:** [Portal_Win_x64.zip](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal_Win_x64.zip) · [SHA-256](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal_Win_x64.zip.sha256).
- **Linux x64 AppImage:** [Portal_Linux_x64.AppImage](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal_Linux_x64.AppImage) · [SHA-256](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal_Linux_x64.AppImage.sha256).
- **Linux x64 deb:** [Portal_Linux_x64.deb](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal_Linux_x64.deb) · [SHA-256](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal_Linux_x64.deb.sha256).
- **Linux x64 rpm:** [Portal_Linux_x64.rpm](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal_Linux_x64.rpm) · [SHA-256](https://github.com/saved-j/portal/releases/download/v0.8.10/Portal_Linux_x64.rpm.sha256).

On Android, install the APK for your architecture, or use the universal APK if you
are unsure. On macOS, open the DMG and copy Portal to Applications. On Windows,
use the installer or extract the complete portable ZIP before launching Portal.
Add a compatible subscription or configuration and choose an available mode.

The macOS packages are ad-hoc signed, not Developer ID notarized. Do not assume
Windows packages have a verified publisher signature. Read system security
prompts before proceeding and check the download's SHA-256 against its sidecar.

Linux packages are published as an AppImage, a deb and an rpm.
iOS is planned; no iOS release is available. Archived packages are not the current
recommended downloads. See [all releases](https://github.com/saved-j/portal/releases)
for earlier builds and release notes.

This is beta software. See [known limitations](docs/BACKLOG.md) and
[platform verification notes](docs/RELEASE.md), including the limitations of Intel
Mac testing. A successful build is not a guarantee of compatibility with every device.

## Privacy

The project maintainer states that the client has no advertising, registration or telemetry. This statement is not an independent security audit or a guarantee of anonymity.

## Feedback and contributions

- Use [Discussions](https://github.com/saved-j/portal/discussions) for questions,
  ideas and general discussion.
- Use [Issues](https://github.com/saved-j/portal/issues) for reproducible bugs and
  concrete feature requests.
- To contribute code, fork the repository, work from `main` and open a pull request.
  Describe the change, affected platforms and checks you actually ran.

For bug reports, include the Portal version, device, OS version, operating mode,
subscription format and steps to reproduce the problem. Remove passwords, keys
and personal subscription URLs from logs and screenshots before posting.

## Build and development

Start with [the release build guide](docs/REPRODUCIBLE_BUILD.md). The supported
package builder is `pipeline/release/build_release.py`; toolchains, native inputs
and private signing material are explicit prerequisites.

```bash
git clone https://github.com/saved-j/portal.git
cd portal
python3 pipeline/release/build_release.py plan
./apply.sh main verify
```

`plan` lists the build stages; it does not compile packages. `main verify` checks
that vanilla FlClashX plus the registered Portal patches reproduces the current
product source. Follow the build guide for the actual platform build commands.

- [Architecture and module ownership](docs/ARCHITECTURE.md).
- [Verified main build status](docs/MAIN_BUILD_STATUS.md).
- [Patch workflow](docs/PIPELINE.md) and [main build corrections](pipeline/main/README.md).
- [Frozen 0.7.84 patch register](pipeline/0.7.84/PATCHES.md).
- [Native-source build recipes](pipeline/0.7.84/native/README.md).
- [Rebuild comparisons and provenance](docs/REBUILD_VERIFICATION.md).
- [Historical archive](pipeline/archive/README.md).

The [canonical project description](docs/PROJECT_DESCRIPTION.md) is the reference
for README, repository About, translations and descriptions on other platforms.

## License and upstream projects

Portal Duo is a fork of [FlClashX](https://github.com/pluralplay/FlClashX), with a
Flutter interface and the Prizrak (Mihomo) and Xray network cores. It is distributed
under [GPL-3.0](LICENSE). Upstream projects and vendored dependencies retain their
respective licenses and notices.

- [FlClashX](https://github.com/pluralplay/FlClashX) and [FlClash](https://github.com/chen08209/FlClash).
- [Prizrak-Core](https://github.com/legiz-ru/Prizrak-Core) and [mihomo](https://github.com/MetaCubeX/mihomo).
- [Xray-core](https://github.com/XTLS/Xray-core).

The design was also inspired by [MULTICORE](https://github.com/fatyzzz/multicore).
