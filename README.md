# Portal Duo

Portal combines two independent operating modes in one Flutter application:
**Portal Network**, powered by Prizrak-Core (mihomo-derived), and **Simple Portal**,
powered by X-ray. It is based on [FlClashX](https://github.com/pluralplay/FlClashX).

## Download the stable beta

[Portal Duo v0.7.84](https://github.com/saved-j/portal/releases/tag/v0.7.84)
is the published stable-beta baseline designated by the owner. GitHub currently
marks this release as non-prerelease. The owner-approved Intel packaging correction
adds the previously omitted Xray executable; its original package is archived in
the same release. See the release provenance for the current hashes.

- Android ARM64: `Portal.apk`
- Android ARM32: `Portal_legacy.apk`
- Android x86_64: `Portal_x86-64.apk`
- Android universal: `Portal_universal.apk`
- macOS Apple Silicon: `Portal_Mac_ARM.dmg`
- macOS Intel: `Portal_Mac_X86.dmg`
- Windows x64 installer / portable: `Portal_Win_x64.exe` / `Portal_Win_x64.zip`

Each published package has a `.sha256` sidecar. Linux source/build support exists,
but there is no Linux asset in this release. iOS is not a published target.
macOS packages use ad-hoc signing, not Developer ID notarization; Windows signing
must not be assumed. See [release provenance](docs/RELEASE.md) for verified hashes,
source identity, platform caveats and the distinction between publication and testing.

## Maintainer entry points

- **[Build release packages from main](docs/REPRODUCIBLE_BUILD.md)** — the supported entry point is `python3 pipeline/release/build_release.py`.
- [Verified main build status](docs/MAIN_BUILD_STATUS.md) — actual package checks and limits.
- [Main build corrections and cumulative replay](pipeline/main/README.md)

- [Architecture and module ownership](docs/ARCHITECTURE.md)
- [Build prerequisites and platform commands](docs/BUILDING.md)
- [Executed rebuild and released-payload comparison](docs/REBUILD_VERIFICATION.md)
- [Recovered native-source recipes](pipeline/0.7.84/native/README.md)
- [Patch workflow and exact replay](docs/PIPELINE.md)
- [Baseline scope and capability index](pipeline/0.7.84/REQUIREMENTS.md)
- [Grouped patch register](pipeline/0.7.84/PATCHES.md)
- [Known limitations and deferred work](docs/BACKLOG.md)
- [Historical archive](pipeline/archive/README.md)

## Reproduce the published source

The active series is `pipeline/0.7.84/`, pinned to pristine FlClashX commit
`5b4d0669cd0105a7eb41078b17c36944bde7f044` and Portal release commit
`daca3a1e3600ff8bdebcef1550a2d7bbd076ffba`.

```bash
./apply.sh list
./apply.sh check
./apply.sh verify
# Optional: materialize into a NEW directory; never overwrites an existing one.
./apply.sh apply /absolute/path/to/new-replay-directory
```

Verification checks patch digests, complete disjoint path coverage, exact product
blob IDs and file modes, and reverse replay back to pristine upstream. It does not
build installers or claim that every later-uploaded platform binary came from the
tag without additional build inputs. For the current main product, run
`./apply.sh main verify`; for actual packages, use the unified release driver
linked above. Retired developer trees are preserved in the private local archive.

## License and upstream projects

GPL-3.0; see [LICENSE](LICENSE). Portal retains upstream notices from
[FlClashX](https://github.com/pluralplay/FlClashX),
[FlClash](https://github.com/chen08209/FlClash),
[Prizrak-Core](https://github.com/legiz-ru/Prizrak-Core),
[mihomo](https://github.com/MetaCubeX/mihomo) and
[Xray-core](https://github.com/XTLS/Xray-core).
Vendored dependencies retain their own licenses. The design was also inspired by
[MULTICORE](https://github.com/fatyzzz/multicore).
