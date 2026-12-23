# Main follow-up patch register

The authoritative ordered payload list and digests are in `REGISTRY.json`. Existing patches 01-15 are unchanged.

## 16-xray-loopback-preflight.patch

- Requirement: R-MAIN-016.
- Product commit: `145aab77`.
- Reproduction: original cached server response returned `usable=false`, `FormatProblem.invalid`; omitting only loopback in an in-memory control returned `usable=true`, count 26.
- Parent verification: original response now returns `usable=true`, count 26, without document changes. Core and widget suites: 22 passed; same suites plus original-response diagnostic: 24 passed. Targeted Dart analysis: no issues.
- Regression coverage: malformed loopback settings, invalid actual nodes, multiple documents, selectable checkbox/info.
- Build/device verification: release arm64 build 289 installed on Motorola; refreshed Xray is selectable and reports 26 nodes. UI and cold tile starts reach Active/Xray and HTTP 204 with curl exit 0. See `DEVICE_VERIFICATION_289.json`.

## 17-android-native-notification-uptime.patch

- Requirement: R-MAIN-017.
- Product commit: `709f4d81`.
- Reproduction: unchanged tunnel generation/descriptor epoch; tile-only yielded 0 notification enqueues/30s, opening UI then Home yielded 30/30s.
- Parent verification: combined Flutter suites (setup_action, state_derived, subscription_health, loopback_selection, subscription_lights): 169 passed. The setup mock suite emits handled diagnostic error logs; these are not test failures.
- Native verification: service and app testDebugUnitTest tasks rerun offline successfully using the existing default Gradle cache. The first parent attempt used .work/.gradle and stopped at missing cached test dependencies, before tests ran.
- Parent additional RED/GREEN: persisted legacy uptime must not duplicate Chronometer time on a tile-first upgrade. Failed before helper compatibility handling and passed afterward.
- Build/device verification: Motorola build 289 shows zero notification enqueues in tile-only, UI-then-Home and Xray-background windows. Native uptime advances visibly (04:14 to 04:38); notification Stop removes the VPN service. Mihomo and Xray HTTPS checks return 204. See `DEVICE_VERIFICATION_289.json`. This does not claim the full reported heating problem resolved.

## Runtime comparison evidence

- Requirement: R-MAIN-018; no product edit required.
- Verified before-fix report: `RUNTIME_COMPARISON.md`.
- No second Portal process; UI adds runtime threads and memory. Render/Tokio workers were idle in background samples.

## 095-panel-reserve-preservation (planned)

- Requirements: R-095-001, R-095-002.
- Product scope: `lib/core/xray_subscription.dart`, `lib/core/portal_document.dart`, `lib/core/xray_measure.dart`, dashboard labels and focused regression tests.
- Status: local dirty-tree prototype; must become a dedicated reversible product commit and registered patch. Current RC artifacts predate this edit.

## 095-notification-lightning-parity (planned)

- Requirement: R-095-002.
- Product scope: Android headless measurement catalog, Dart bridge and selection tests. The active panel document must remain untouched, including when a native notification changes the selected server.
- Status: pending RED/GREEN tests, commit, registry entry, replay and installed verification.

## 095-auto-country-exclusions (planned)

- Requirement: R-095-003.
- Product scope: bounded country classifier, persisted app-only exclusion set, AUTO dropdown and selector-path tests; no subscription rewrite.
- Status: pending RED/GREEN tests, commit, registry entry, replay and installed verification.

## 095-release-and-comparison (planned)

- Requirement: R-095-004.
- State: source/replay, all supported native-host artifacts, installed device checks and three two-hour competitor windows outstanding. Earlier 0.7.95-303 artifacts are stale after the above source changes.
- Owner override: for this release only, autonomous publication after thorough machine checks was explicitly authorized on 24 Dec; any missing named verification remains a release blocker.
