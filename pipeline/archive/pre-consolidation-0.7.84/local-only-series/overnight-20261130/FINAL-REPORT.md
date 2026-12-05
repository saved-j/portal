# Portal overnight 2026-11-30 — Supervisor final report

> Author: supervisor task `t_796122ae` (default profile), run #32. Written 2026-11-30 ~08:00 CST after the graph reached its terminal node (final verdict `t_2b582cb1` completed).
> This is the closing handoff. Evidence-only; nothing here is fabricated. Every hash below was re-computed on durable storage this run and matches the receipts.

## Verdict

**NO-GO (partial)** — `portal-0.7.84+2026113002-final`.

All five install targets were independently verified at **0.7.84** from **one frozen source**, and the full Flutter test gate is **green** (`+5877 ~3`, 0 failed). The owner's **deciding functional gate — shade latency sync (Test button → changed number) — is UNMET**: the write-back is structurally missing in code (root cause `t_2b268e6d`), and it was never exercised on-device (both Android devices ended locked; Vivo still on 0.7.83).

No GitHub publication. No WeChat delivery claimed. Frozen source and canonical `~/.work/portal` untouched. M4 tunnel never started.

## Final graph state (tenant `portal`, DB `/Users/saved/.hermes/kanban.db`)

| Task | Title (short) | Status |
|------|---------------|--------|
| t_ca907dc4 | R4 selector label centering | done |
| t_2b268e6d | shade Test diagnose (root cause) | done |
| t_541bf773 | old debt reconcile | done |
| t_6956e8cd | R4 selector independent review | done |
| t_12ff7262 | stock Mihomo all-server URLTest (Go) | done |
| t_6b8854dc | one ping truth / 3 slots / spinners (Dart) | done |
| t_f9299feb | test-only debt repairs | done |
| t_c8a0bba6 | integrate one candidate / freeze | done |
| t_f577cb51 | pipeline replay / security audit | done |
| t_66b12b7e | Mac build + M1/M4 install | done |
| t_5e4fd2e2 | Windows installer + savedesktop | done |
| t_4f73d817 | Linux/WSL build + install | done |
| **t_e11d0920** | **Android build + Motorola/Vivo install** | **blocked (capability — device locked)** |
| t_2b582cb1 | final verdict (5 targets) | done — NO-GO (partial) |
| t_72e52a00 / t_6a02b878 / t_653774ec / t_b716c58d | residual gates + golden review | done |
| t_19ebcfa0 / t_b5772c2a / t_9b8c723b / t_bfa0447b | auto-decomposed duplicate build/install cards | archived (reclaimed) |
| t_5d298d5f | freeze + stage isolated R4 checkout | archived |

No task was force-greened; no dependency was bypassed. The only non-terminal card is the Android install task, which is legitimately capability-blocked on the owner unlocking the device (not re-decomposable; parent explicitly forbade re-decomposition).

## Candidate identity (verified this run)

| Field | Value |
|---|---|
| candidate_id | `portal-0.7.84+2026113002-final` |
| versionName | `0.7.84` |
| versionCode | `2026118285` |
| package / bundle id | `io.portal.xfc` |
| source commit | `0cdf2456940d12dabd5c4ee887583aff813446c6` |
| source tree | `a1750fe7fa5a19f589c830ec0ab08be859554c56` (readback `write-tree` MATCH) |
| source archive sha256 | `d229ed180e249f9eb5e2e8847eecbd2edcd6e0a92aea14bc3f217348c869677e` (re-hashed MATCH) |

### Independent checksum (re-hashed this run on durable storage)

| Artifact | sha256 | status |
|---|---|---|
| `portal-src-0.7.84+2026113002.tar.gz` (95,946,985 B) | `d229ed180e249f9eb5e2e8847eecbd2edcd6e0a92aea14bc3f217348c869677e` | MATCH |
| `Portal-macos-arm64.dmg` (73,748,443 B) | `f4a6784aca7d40c9fd445cdd090ce9c0f64b313c39257e02386f39c73318280f` | MATCH |
| `Portal-android-arm64-v8a-0.7.84.apk` (78,116,163 B) | `d3d622c1c84c295355fc7f1cacf5c609961a63a8c9b511e9d0870ce884cafbb7` | MATCH |

## Test gates (final candidate, source)

| Gate | Result |
|---|---|
| Full Flutter `flutter test --no-pub` | `+5877 ~3` — 0 failed (green; owner rule fact #402 satisfied, no waiver) |
| `dart analyze` | 0 errors, 13 warnings, 65 info (pre-existing, identical file set to rc1) |
| Go core `go test .` | ok |
| Go vendored provider | ok |
| Go scope-exclusion | PASS |
| JVM `:app:testDebugUnitTest --offline` | 126 tests, 0 failures, 0 errors |

## Per-platform install result

| Target | Version | State |
|---|---|---|
| Motorola XT2071-4 | 0.7.84 / 2026118285 | installed, data preserved (firstInstallTime unchanged), tunnel CONNECTED (exit 23.27.1.51), shade populated 3085 ms, 3-slot history, auto-ticks + screen-off survived. **Deciding gate NOT verified — device ended pattern-locked.** |
| Vivo PD2454 | 0.7.83 (unchanged) | **NOT installed** — 2× `INSTALL_FAILED_ABORTED` (user-rejected, locked). New APK staged at `/data/local/tmp/portal-0.7.84.apk`; old app/APK/tunnel state restored. |
| M1 Pro (192.168.2.4) | 0.7.84 | installed (`codesign --verify --deep --strict` exit 0), cold-launch stable >35 s, tunnel NOT started. setuid TUN core pending owner admin credential. |
| M4 Max (local) | 0.7.84 | installed (codesign exit 0), NOT launched (per owner plan), tunnel NEVER started. |
| Windows savedesktop (192.168.2.2) | 0.7.84 | installed (product+file version 0.7.84), EXE+core hash match build, helper RUNNING, 29 servers, tunnel NOT started (headless). 2 packaging overlays outside frozen archive. |
| Linux WSL (savedesktop, Ubuntu 24.04) | 0.7.84 | `dpkg flclashx 0.7.84` → `/opt/Portal`, Portal+core hash match, WSLg rendered, core/tunnel NOT started (fresh install, no profile). |

## Unpassed gates / open items (owner action required)

1. **Android shade "Test → changed number" (deciding gate) — UNMET.** Root cause `t_2b268e6d`: the Test broadcast's native sweep latency is discarded at the Kotlin boundary (`PortalRuntimeCoordinator.kt:250-257,292-305`; `PortalOutcome` has no latency field `:52-57`), so `reportPingResult(ok)` never writes a fresh number; the only writers are the unreachable Flutter-live sweep (`notifyPingRequested()` has zero production call sites). Not verifiable headless (PING receiver is signature-permission-protected → needs a real unlocked-screen tap). **Owner: unlock Vivo/Motorola for the UI tap, or approve the separate ping fix.**
2. **M1 Pro setuid TUN core install** — awaiting owner admin credential at the M1 console.
3. **Windows / WSL tunnel not run** — headless host / no profile; owner subscription import + connect required.
4. **Windows packaging overlays** — `upgrade_snapshot.ps1.patch` / `inno_setup.iss.patch` must be normalized to root-relative `windows/packaging/exe` paths before any public release (not edited now).
5. **Linux package-id divergence** — `com.follow.clashx` / deb `flclashx` vs `io.portal.xfc` (pre-existing; owner decision).

Proposed ping fix (separate, NOT part of R4, not applied): prefer `notifyPingRequested()` live sweep with native fallback only when detached; extend `PortalOutcome` with measured `ms` + write-back; push shade state on `sharedStateProvider.latency` change.

## Constraints respected

- No GitHub publication. No social posts.
- **WeChat delivery failed (`ret=-2`)** — no delivery claimed. Raw APK is already attached to the current desktop thread. (Exact escalation DM was not used because delivery was not possible and unsolicited messages are forbidden.)
- No `rm`/unlink — Trash-only. No data reset, no permanent deletion.
- Frozen source and canonical `~/.work/portal` untouched; each build task used its own checkout.
- M4 tunnel never started; M4 app never launched (per owner plan). No phone/proxy state switched arbitrarily.

## Durable artifact paths

- Source archive: `/Volumes/SaveDaVinci/@Projects/2026_11_29 Portal 0.7.83/pipeline/overnight-20261130/frozen-final/portal-src-0.7.84+2026113002.tar.gz`
- macOS DMG: `/Volumes/SaveDaVinci/@Projects/2026_11_29 Portal 0.7.83/pipeline/overnight-20261130/candidates/portal-0.7.84+2026113002-final/Portal-macos-arm64.dmg`
- Android APK: `/Volumes/SaveDaVinci/@Projects/2026_11_29 Portal 0.7.83/pipeline/overnight-20261130/candidates/portal-0.7.84+2026113002-final/Portal-android-arm64-v8a-0.7.84.apk`
- Final verdict (evidence): `…/pipeline/overnight-20261130/receipts/FINAL-VERDICT.md`
- Candidate manifest: `…/pipeline/overnight-20261130/receipts/candidate.json`
- Per-platform receipts: `…/receipts/{m1pro,m4max,windows,motorola,vivo,wsl}.json` + `*-readback.log`
- Frozen manifest / sums: `…/frozen-final/{MANIFEST.md,SHA256SUMS,PATCHES.md,REQUIREMENTS.md,ACCEPTANCE_MATRIX.md}`

All paths verified present on durable storage before this report was closed.

## Owner sign-off question (already relayed by final-verdict t_2b582cb1)

> Все пять установок подтверждены как **0.7.84** из одного исходника (tree `a1750fe7`, archive sha256 `d229ed18…`); полный Flutter-гейт зелёный (`+5877 ~3`). Единственный незакрытый функциональный гейт — **«штора показывает обновлённый пинг после нажатия Test»**: в коде обратной записи числа нет (диагноз `t_2b268e6d`), и на устройстве она не проверена (Vivo под 0.7.83 и залочен; Motorola залочен после screen-off теста). Подтверждаешь **NO-GO** до отдельного фикса пинга + очного теста «Test → число изменилось», или разрешаешь разблокировать телефон / снять гейт?
