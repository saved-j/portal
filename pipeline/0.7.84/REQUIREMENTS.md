# Baseline scope and capability index

## Owner-approved maintenance contract

Source: owner messages in the Portal Telegram conversation on 2026-12-04,
14:39:04 and 14:40:53 CST. The owner identifies the currently published release
as the stable beta on all published platforms and asks to group all changes
against vanilla FlClashX, archive old patches and organize project documentation.

- Preserve released behavior, both Prizrak-Core and X-ray, installed apps and packages.
- Use the published GitHub source as the baseline, not an arbitrary dirty checkout.
- Capture final module changes against a pinned pristine upstream commit.
- Prove exact replay before retiring old active series.
- Preserve superseded material, unpublished local work and documentation provenance.
- Do not publish new changes or perform a framework migration in this pass.

## Source-derived capability index

This index describes module coverage, not a reconstructed exhaustive history of
all product requests. Existing historical requirement records remain in the archive.
A code path or test file is not evidence that its acceptance scenario passed today.

| Capability | Source anchors | Owning patch groups |
|---|---|---|
| Two engines and native network stack | `core/third_party/`, `core/mobile/`, `core/tun/` | 10, 11 |
| Android service ownership and notifications | `android/app/src/main/kotlin/com/follow/clashx/PortalRuntimeCoordinator.kt`, `android/service/` | 20 |
| Desktop privilege and IPC | `services/helper/`, `lib/core/desktop/` | 21 |
| Platform entry points and packaging | `macos/`, `windows/`, `linux/` | 22 |
| Subscription formats, accepted generations and rollback | `lib/core/profile_generation.dart`, `lib/core/profile_rollback_working.dart`, `lib/core/subscription_health.dart`, `lib/views/profiles/` | 30; actions/models in 31 |
| Connection and selection state | `lib/providers/`, `lib/models/`, `lib/manager/` | 31 |
| Measurement history and scheduling | `lib/core/delay_trail.dart`, `lib/core/auto_ping_period.dart`, `core/native_healthcheck.go` | 32; Go in 11; presentation in 40 |
| Dashboard and mode controls | `lib/views/dashboard/` | 40; actions in 31 |
| First-run tutorial and platform-specific interaction | `lib/views/tutorial/` | 41; shared shell in 42 |
| Shared screens and widgets | remaining `lib/` UI/common paths | 42 |
| Localization | `arb/`, `lib/l10n/` | 50 |
| Branding, bundled geodata and shaders | `assets/`, `assets_source/`, `shaders/`, icon tooling | 51 |
| Cross-cutting regression coverage | `test/` | 60; native tests stay with native source |
| Toolchain hooks, dependency pins and build scripts | `plugins/`, `build.sh`, `setup.dart`, locks and configs | 70 |

## Verification and unresolved scope

Exact source replay and reverse replay: see `VERIFICATION.json`. No app build or
runtime acceptance was rerun in this documentation/series-only operation.

The source tag is not assumed to capture later Windows and Intel build overlays.
Those receipts must remain separately identified until provenance is established;
local differences are not automatically accepted fixes. See `docs/RELEASE.md` and
`docs/BACKLOG.md` from the repository root. No previously deferred feature is
silently promoted by this index.
