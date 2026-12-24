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

## 71-xray-reserve-shade-auto.patch

- Requirements: R-095-001 through R-095-003.
- Product commit: `a6da86c2` (26 product paths); patch SHA-256 `7857ee19c3de73117a4624f81bfb815183a0ba7ddf80063060880cad764da0b1`, 233062 bytes.
- Source proof: `bash apply.sh main verify` EXPECTED = REPLAYED = HEAD_PRODUCT `80666f59ca208712c1d29732e59d230bc049188a`; DIFFERING_PATHS 0; REVERSE PASS. Flutter focused +580 / ~6, Kotlin app and service JVM tasks BUILD SUCCESSFUL, driver 43 tests OK. Full Flutter suite exposed one newly formatted singleton-lint assertion, now explicitly allowlisted; the remaining baseline failures need a final diff against a clean source run.
- Runtime proof: panel reserve selected documents match all 26 private panel elements; 52 reserve members are separately measurable. New Android shade catalog and AUTO menu remain unverified in an installed APK.

## 095-release-and-comparison (planned)

- Requirement: R-095-004.
- State: candidate 304 is superseded by the panel-routing and variant-list fixes. Candidate 305 still needs a built Android artifact and installed-device checks; the remaining platform and comparator gates stay open.
- Owner override: for this release only, autonomous publication after thorough machine checks was explicitly authorized on 24 Dec; any missing named verification remains a release blocker.

## 72-android-preserve-panel-ip-routes.patch

- Requirement: R-095-005. Product commit `c41c9dc4`.
- Reproduction: the original predicate drops three panel IP rules per document (78 across the private 26-document fixture), including a tier1 balancer route. RED source regression confirmed the broad predicate; Kotlin unit test is present but its debug dependencies were unavailable offline.
- Verification: release Kotlin compilation passed offline; the compiled native predicate passed four direct JVM assertions; Flutter focused panel/variant tests passed. Installed Android behavior remains pending.

## 73-xray-selected-variant-list.patch

- Requirement: R-095-006. Product commit `b7fefe47`.
- Reproduction: the selected variant starts with `Second`/`Third` but the old list reported `Primary` (RED).
- Verification: GREEN list-to-start test plus existing Simple variant and panel preservation suites; Android installed-list proof remains pending.

## 74-xray-autoping-separate-auto.patch

- Requirement: R-095-007. Product commit `998a79f5`.
- Reproduction: fresh Simple configuration enabled periodic measurements while the AUTO button used the same flag for server switching. A widget RED test found AUTO lit with selection disabled; a timed-sweep RED test found the fastest node was selected despite AUTO being off; an additional RED test found that toggling AUTO restarted an already running child.
- Verification: new independent setting round-trips and defaults off on phone, TV and desktop; 129 focused tests passed with 2 skipped, targeted Flutter analyzer clean. The full Flutter suite ended with 16 failures in the same known failing categories; compare exact test names before release. Product-tree replay and installed behavior still pending.

## 75-windows-private-acl-encoded.patch

- Requirement: R-095-008. Product commit `de0df7c2`.
- Reproduction: the owner's Windows 11 screenshot shows CreateProcessW rejecting the PowerShell ACL launch; candidate 306 still shipped the raw multiline `-Command` call. The exact Win32 parameter rejected is not proven.
- Verification: six encoded-command tests and the focused profile-private-path suite passed on macOS, with five Windows-only integration tests skipped. Dart analysis reported no issues. Main replay returned `DIFFERING_PATHS 0` and `MAIN REPLAY PASS`; Windows runtime and rebuilt package remain pending.

## 76-auto-fastest-intro.patch

- Requirement: R-095-009. Product commit `2bd52d77` (30 product paths); patch SHA-256 `737381df0fb4d8a97337d44b1f33b9cb27bf32536314952e1bb2c5cf673ae7c0`, 284938 bytes.
- Reproduction: the Simple AUTO label was an unexplained static `AUTO`; the first-entry intro and per-server checkboxes did not exist. RED tests failed for missing localized copy, first-entry display, per-server UI/chooser/shade exclusion, and Android Back save arbitration.
- Source verification: the focused AUTO, intro, Back, ping and catalog suites passed; Flutter analyzer reported no issues. Full-series replay returned `DIFFERING_PATHS 0`, `MAIN REPLAY PASS`, `REVERSE PASS`. Installed candidate checks follow before release.

## 77-version-0.7.96.patch

- Requirement: R-095-004. Product commit `f44fbefb`; patch SHA-256 `325d27638280f16831adbb5999419fd1bdf00fc6ae5d9138ab4b15db810df5da`, 439 bytes.
- Source version is `0.7.96+2026122002`; release driver defaults are version `0.7.96`, patch `308`. Reproducible series and packaged version still require verification before delivery.

## 78-auto-fastest-locales.patch

- Requirement: R-095-009. Product commit `e2906747`; patch SHA-256 `4cfcec7465e7275d7267d03a41eb45e614324a1ff74fcbed683e508a0b28f28b`, 13919 bytes.
- Reproduction: full Flutter suite after patch 76 added three failures: Spanish/French/Japanese/Korean message parity and the frozen view-tree closure. The other 16 failures were already in the 307 baseline.
- Verification: all nine targeted localization and layering checks passed; `flutter analyze --no-pub` reported no issues. Installed release proof remains pending.

## 79-simple-overlay-geometry.patch

- Requirement: R-095-009. Product commit `9cb8ea80`; patch SHA-256 `2f9102ebf1144288b117e46e1126757539505f37725b16893f7cde31fde7ebec`, 55813 bytes.
- Reproduction: installed Android 308 put the first Simple intro below the controls with horizontal arrows that did not follow scroll; AUTO editor framed the plan card and floated its hint outside rather than over it.
- Verification: 54 combined focused widget/layer tests passed, `flutter analyze --no-pub` reported no issues. A new 309 build and installed-UI proof are required; 308 artifacts are superseded diagnostic outputs.

## 80-mode-aware-simple-intro.patch

- Requirement: R-096-001. Product commit `5495bbfe`; patch SHA-256 `653a8acff480a52bc3d03d0b2627eeb600d6bd559cfb02bbdee3b782dab09a57`, 77287 bytes.
- Reproduction: the network tour auto-opened while Simple mode was active and forced a mode switch; the Simple intro used numbered copy and could overlap its close at large text scales. The owner approved the replacement RU/EN copy and translation into all seven locales.
- Verification: 79 combined focused tests passed, including mode-dependent automatic/manual entry and 400% internal scrolling; Flutter analyzer reported no issues. Full Flutter suite has the same 16 failing names as the prior baseline, with zero new failures. Installed 310 proof remains pending; 309 is a superseded diagnostic candidate.

## 81-auto-editor-row-toggle.patch

- Requirement: R-096-002. Product commit `5f49d654`; patch SHA-256 `abbf8bf400045df6393ab9f84121b7e15a2b8600113ba69940391dfb5f8e3493`, 6444 bytes.
- Reproduction: while the AUTO exclusion editor was open, tapping the server row selected it manually instead of changing its checkbox; only a direct checkbox tap changed the draft.
- Verification: 61 focused editor/dashboard/model tests passed and analyzer clean. The full Flutter suite has the same 16 failing test names as 310, zero newly failing. Installed 311 row/checkbox and manual-choice proof pending; 310 artifacts are superseded diagnostic outputs.

## 82-tv-intro-protocol-badge.patch

- Requirements: R-098-001, R-098-002. Product commit `57e436e6`; patch SHA-256 `54a8bc41655ad0653188a296a73e885a562b16d6cc9fa3d2aeb48ce325e97299`, 7781 bytes.
- Reproduction: the Simple intro could open on TV through automatic entry or manual replay; the Xray balancer row showed `FASTEST MEMBER` where the protocol belongs. Both behavior tests failed before correction.
- Verification: 40 focused dashboard/TV/tutorial tests passed; analyzer clean. Full suite has the same 16 failing names as the prior baseline, zero newly failing. Installed-device proof remains open.

## 83-version-0.7.98.patch

- Requirement: R-098-003. Product commit `1865f1bf`; patch SHA-256 `6070cd2cd336d190e33704c9e84591b18f042763bb6318c1f87e5e8d03522b57`, 439 bytes.
- Product version `0.7.98+2026122501`; release driver defaults version `0.7.98`, patch `312`. Build receipts and installed version are separate checks.

## 84-versioncode-0.7.98.patch

- Requirement: R-098-003. Product commit `9c9a022a`; patch SHA-256 `2e74037da5b21b5e659e5cecfb44d7bf9f089a3ad8a581501713f92fd5dfd35c`, 439 bytes.
- Android 312 failed the driver's receipt gate: versionCode `2026127812` ended in `812`, not patch `312`. The corrected build base `2026122003` with patch `313` calculates versionCode `2026127313` (suffix 313), greater than installed 311. Candidate 312 is diagnostic only; final artifacts must come from the new clean commit.
