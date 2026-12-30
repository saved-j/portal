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

## 85-gateway-onscreen-ticker.patch

- Requirement: R-MAIN-019, GitHub issue #2. Product commit `ca32d518`; patch SHA-256 `dff62c3b039308eda7a12789c2b62ffd57c8e582fe7c6cbde022ed32cf1d738a`, 9396 bytes.
- Reproduction: an active gateway kept one transient frame callback after app lifecycle became hidden; a desktop `hide` event likewise left a callback active. Both tests failed before the change with `Expected: <0>, Actual: <1>`.
- Source verification: the focused gateway tests pass (4/4); gateway/TV remote/builder suites pass (11/11); targeted Dart analysis reports no issues. The owner explicitly declined GPU benchmarking; this is not a measured power-use claim. Installed macOS behavior remains unverified.

## 86-desktop-access-icons.patch

- Requirement: R-MAIN-020. Product commit `197d0370` (12 product paths); patch SHA-256 `fa95664ea11ef18e3bb9966b2a8710ba0f7eac6a201c313e4dd259df50b136a3`, 51882 bytes.
- Reproduction: desktop Access rows rendered no application icon because the Android-only package channel is absent off Android (`lib/plugins/app.dart` sets `app=null`); the lane's pre-fix widget test failed with zero images inside `PackageListItem`. Desktop discovery now carries bounded per-package icon sources and native runners decode them through the `com.follow.clashx/desktop_icons` channel; missing or unreadable sources fall back to the neutral tile.
- Verification: on macOS, `flutter --no-version-check test --no-pub --no-test-assets --reporter compact --concurrency=2 test/plugins/desktop_packages_test.dart test/plugins/desktop_icon_native_test.dart test/widgets/package_icon_test.dart` passed 16 tests with 2 Windows-only skips; the AppKit source test passed. Targeted Dart analysis reports no issues. Windows MSVC extraction gate, Linux runtime and installed-app comparisons remain unverified. No build or install was performed; GPU use was not measured.

## 87-dashboard-focus-corner-rows.patch

- Requirement: R-MAIN-021. Product commit `e5edd19e` (24 product paths); patch SHA-256 `ad885e57406d498159219158e842f6dce6590f76fb5d71159616e20c7cc11445`, 201770 bytes.
- Reproduction: prior dashboard candidate had separate gateway/circuit visibility handling, mock/static Corner Rows labels and incomplete flow accounting. The integrated candidate adds one shared `PortalVisualFocusScope` (foreground/resumed app, visible+focused native window, active uncovered dashboard, overlays paused, tickers, reduced motion), a byte-delta flow ledger with session/mode resets, eight-slot Corner Rows rendering with honest rates and geometry, planet gateway art with opaque-disc ring occlusion, and the off-state red power glyph. A teardown test in `hero_test.dart` failed on a deactivated-ancestor lookup when an overlay pause lease was released during unmount; the scope now caches the window visual snapshot and skips state updates once unmounted.
- Verification: `flutter --no-version-check test --no-pub --no-test-assets --reporter compact --concurrency=2` over `portal_filter_flow_test.dart`, `portal_filter_circuit_test.dart`, `portal_planet_test.dart`, `portal_visual_focus_test.dart`, `hero_test.dart`, `portal_gateway_ticker_test.dart`, `portal_mode_control_test.dart`, `core_manager_test.dart`, `window_manager_test.dart`, `setup_action_test.dart` and `platform_layering_test.dart` passed 295 tests. Targeted Dart analysis reports no issues. No full Flutter suite claim; installed macOS/Windows behavior remains unverified, and no GPU measurement was made.

## 88-version-0.8.00.patch

- Requirement: R-MAIN-022. Product commit `1d2dcd1c` (1 product path); patch SHA-256 `b3107a100cecc4c114281de9902be1ce1ba9f1b981edc045e9fb5aff3b5bbe42`, 439 bytes.
- Change: `pubspec.yaml` now reads `version: 0.8.00+2026122003` (literal `0.8.00`, not normalized). Pipeline driver now uses `VERSION = '0.8.00'`, `PATCH = 314`; the recomputed Android versionCode is `(2026122003 + 5000) // 100 * 100 + 314 = 2026127314`, suffix 314, greater than patch 313's `2026127313`.
- Verification: scratch `dart pub get --offline` exited 0 for `version: 0.8.00` and for `0.8.00+2026122003`; `pub_semver` probe parses both and preserves the raw literal in `toString()`; Flutter's manifest parser uses `Version.parse(verStr)` and returns `version.toString()` preserving leading zeros (source read). `python3 pipeline/release/test_build_release.py` passed 43 tests; `bash apply.sh main verify` reports `EXPECTED` = `REPLAYED` = `HEAD_PRODUCT` `e0cd50e0b1b774d8d1a95b6218fcf43ba1e64780`, `DIFFERING_PATHS 0`, `MAIN REPLAY PASS` and reverse PASS. No platform packaging/build was run; if a platform packaging step rejects `0.8.00`, report its exact output before altering the literal. Installed behavior was not tested.

## 89-portal-sky-motion.patch

- Requirement: R-MAIN-023. Product commit `a51a6e95` (3 product paths); patch SHA-256 `4dec0e45948e5eb4b61dd5de72ad76ee595053a5efc3d7c2717e0a89d3f0efd0`, 37606 bytes.
- Change: all epoch-varying sky quantities now come from one deterministic `PortalSkyGeometry` contract — comet paths rotate into a fresh rim sector per epoch, planets resolve distinct headings/colours/sizes per flyby, nebulae sway around their base spots — and losing focus renders the lit disc once through a static blur instead of a sharp frozen frame, with no clock running while unfocused.
- Verification: seeded geometry tests (`portal_geometry_test.dart`) and RED/GREEN blur widget tests in `portal_gateway_ticker_test.dart` passed in the lane; full main replay passed. No GPU measurement was made; installed behavior unverified.

## 90-filter-data-direct-aggregate.patch

- Requirement: R-MAIN-024. Product commit `e0dcbb0e` (2 product paths plus the non-product `docs/PORTAL_0_8_01_FILTER_FLOW_API.md`); patch SHA-256 `9e92ac18c0acbeffb01a7a2cddb279f466755a09e77c8a2cbfd1c0ceac476387`, 48756 bytes.
- Change: every filter row carries its real routing target (`PortalFilterTarget.portal`/`direct`); DIRECT bytes feed the named hub aggregate and never the Portal, split traffic becomes two honest rows, tooltips count real open connections from the authoritative snapshot with an empty answer meaning zero, and rates split into upload and download.
- Verification: RED/GREEN flow-ledger and tooltip tests in `portal_filter_flow_test.dart` passed in the lane; full main replay passed. Connection hosts stay display-only and are never logged.

## 91-corner-hub-direct-switch.patch

- Requirement: R-MAIN-025. Product commit `0d7c1e6e` (20 product paths); patch SHA-256 `6ac7845570e3aceb38bcc6b7edaee7a52340dc931ee8faee59340da3ba7dc0f8`, 266055 bytes.
- Change: the reserved DIRECT slot becomes a noninteractive «Прямо» switch beside the Portal's upper right with its own upward exiting cable; one immutable `PortalCircuitLayout` geometry is shared by painter and widgets; direct-track cards plug into the hub; per-card detail panels show honest no-data/zero-connection states with at most six connections; seven-language ARB and generated-catalog strings added.
- Verification: RED/GREEN circuit, layout-geometry, hero and detail-panel widget tests passed in the lane (including `portal_filter_circuit_layout_test.dart`); full main replay passed. Installed macOS/Windows behavior unverified.

## 92-mihomo-lazy-hold-ping.patch

- Requirement: R-MAIN-026. Product commit `1b64c043` (7 product paths); patch SHA-256 `44086e18ee7d44bd579051b9a04bdce752b0a0ba91684234e281ba6b622e8992`, 13185 bytes.
- Change: the vendored provider's lazy health-check skip is now held only while the host is out of sight — `SetLazyHold` in the vendored scheduler, synced from host visibility and listener attach/detach — so the owner's selected interval keeps measuring while the app is visible and an idle provider cannot wake the radio in the background. Manual checks are never held and a stopped portal stays paused.
- Verification: RED/GREEN Go tests (`core/host_active_lazy_hold_test.go`, `core/third_party/prizrak-core/adapter/provider/lazy_hold_test.go`) passed in the lane; full main replay passed. No device energy measurement was made.

## 93-xray-one-measurement-sweep.patch

- Requirement: R-MAIN-027. Product commit `33886068` (19 product paths); patch SHA-256 `28dca5a043e57ab678edf1f47cc06dc27ebe6a35d92233b23ab7e113d1bc0f18`, 109986 bytes.
- Change: one shared Xray measurement session now drives the dashboard trail and the shade number; the headless sweep chunks exactly like the app's (six tags, four workers, eight-second dials) with a progressive picker that switches AUTO the moment a batch names a freshly faster eligible node; ties keep the selected node, refused picks are not retried, a zero-row sweep reports failure and cancellation never does. The notification line is written once from the same measurement, never a second probe.
- Verification: the lane's Kotlin JUnit run passed 125 tests (progressive picker, coordinator sweep fence, measure-slot lifecycle) and the focused Dart suites passed; full main replay passed. Installed Android behavior was not re-tested.

## 94-version-0.8.01.patch

- Requirement: R-MAIN-028. Product commit `39337576` (1 product path); patch SHA-256 `e0e8b37aeff2fd911ebf8e697c38067fc21dc03ee4ede34919ce22e57a5b58a3`, 439 bytes.
- Change: `pubspec.yaml` now reads `version: 0.8.01+2026122003` (literal `0.8.01`, not normalized). Pipeline driver now uses `VERSION = '0.8.01'`, `PATCH = 315` with the matching module docstring; the recomputed Android versionCode is `(2026122003 + 5000) // 100 * 100 + 315 = 2026127315`, suffix 315, greater than patch 314's `2026127314`.
- Verification: `python3 pipeline/release/test_build_release.py` passed its tests; `bash apply.sh main verify` reports `EXPECTED` = `REPLAYED` = `HEAD_PRODUCT` `5ccd9aa9350edb812a23ee503f72ae049310c950`, `DIFFERING_PATHS 0`, `MAIN REPLAY PASS` and reverse PASS. No platform packaging/build was run; installed behavior was not tested.

## 95-samsung-shade-main-thread.patch

- Requirement: R-MAIN-029. Product commit `e57384f6` (7 product paths); patch SHA-256 `84ce9c53fdf7066ce0cd733f1628c0e8bd4e3527022243037c2cd34f031212c5`, 19240 bytes.
- Change: the shade Test channel hops (`notifyPingRequested`) now run on the Android main thread (a JVM test seam `mainThreadPoster` keeps the mockable android.jar testable); a Test deferred to the app's own sweep clears the stale displayed number without a failure line (`clearPendingReading`, `deferred` flag) and the app's report lands through `reportXrayProgress`, which now accepts a report only while the record still names Xray as the owner so a queued number can never repoint the other core's notification.
- Verification: RED/GREEN Kotlin tests in `ServicePluginPingTest.kt` and `ServiceStateMachineTest.kt` passed in the lane; full main replay passed. Installed Samsung behavior was cross-tested by the parent review.

## 96-core-delay-watch-resume.patch

- Requirement: R-MAIN-030. Product commit `dd1750df` (7 product paths); patch SHA-256 `dc7d1efa3df4bf89513121562b31bea72f598702ae3df62ad533bcdf94528656`, 9496 bytes.
- Change: the engine start that resumes the paused checks now restarts the delay watch too (`startDelayWatch` in `handleStartListener`), so fresh native history records reach the rows on screen instead of freezing them; a headless start (tile with no Flutter listener) still starts no watcher, keeping the background energy contract. New tests cover the headless android case (`delay_watch_headless_android_test.go`), the event sink (`delay_watch_sink_test.go`) and per-build-tag test-listener helpers; the epoch test now stops the watch in cleanup.
- Verification: parent reran `CGO_ENABLED=0` Go tests 2/2 in the lane; full main replay passed. Installed Motorola behavior was cross-tested by the parent review.

## 97-xray-shade-freshness.patch

- Requirement: R-MAIN-031. Product commit `7a84be7c` (2 product paths); patch SHA-256 `d0ca9257206b64837be76f2035d02378777b2e6d892073585a753196b2421043`, 6069 bytes.
- Change: when the automatic interval produces a fresh reading for the node still selected, the dashboard reports it to the shade through the same native channel as the manual path — the same measurement session, never a second probe; a cancelled, dead or unasked row reports nothing and an automatic sweep is never a shade failure.
- Verification: parent reran the Flutter suite 32/32 in the lane; full main replay passed. Installed Xray app/shade freshness was cross-tested by the parent review.

## Release driver patch 316 (pipeline-only)

- Requirement: R-MAIN-032. No product patch: `pipeline/release/build_release.py` `PATCH` advanced 315 → 316 with `VERSION` still `'0.8.01'` and `pubspec.yaml` still `0.8.01+2026122003`.
- Change: the recomputed Android versionCode is `(2026122003 + 5000) // 100 * 100 + 316 = 2026127316`, suffix 316, greater than patch 315's `2026127315` — monotonic.
- Verification: `python3 pipeline/release/test_build_release.py` passed; `bash apply.sh main verify` reports `EXPECTED` = `REPLAYED` = `HEAD_PRODUCT` `628b3973e25d60810d647c8ebe921c475138bedf`, `DIFFERING_PATHS 0`, `MAIN REPLAY PASS` and reverse PASS. No platform packaging/build was run; installed behavior was not tested.


## 98-dashboard-direct-bus.patch

- Requirement: R-MAIN-033. Product commit `99eaf80d` (13 product paths); patch SHA-256 `9151ada69530bdf297e8b2a52446a8d47301733e61d7d154904accd00f3abdea`, 149259 bytes.
- Change: the dashboard header now hosts the «Прямо» hub — the connections button carries the DIRECT label and live aggregate rate, the serial bus overlay enters its bottom edge and the outgoing channel leaves its left side. The bus geometry and packet ticker share the circuit's existing one-second runtime ticker, so the hub rate and packets stop with the movement (the review's P1: no stale hub speed, no perpetual packets after movement stops). Route cards gain two-letter country labels from the flag emoji the chain actually carries, in the app's language with an honest code for unknown codes and a neutral dot for a null code. The strip tap records a purely visual filter focus (highlight, split ↑/↓ rate, group icon out of the portal centre) and never moves the route or server-list selection; tapping blank space clears only that focus. The lit portal shows the session fact (transferred bytes) at the top above the centre mark, falling back to the elapsed time it always drew.
- Verification: dashboard suites 554/554 and xray progressive 8/8 passed in the integrated lane; `dart analyze` and `git diff --check` clean; twelve of the thirteen paths are byte-identical to the source UI lane, and `portal_controls.dart` keeps the registered freshness block from patch 97 plus the new filter-focus lines. Full main replay passed. No platform build or packaging was run; installed behavior was not re-tested.

## Release driver patch 317 (pipeline-only)

- Requirement: R-MAIN-034. No product patch: `pipeline/release/build_release.py` `PATCH` advanced 316 → 317 with `VERSION` still `'0.8.01'` and `pubspec.yaml` still `0.8.01+2026122003`.
- Change: the recomputed Android versionCode is `(2026122003 + 5000) // 100 * 100 + 317 = 2026127317`, suffix 317, greater than patch 316's `2026127316` — monotonic.
- Verification: `python3 pipeline/release/test_build_release.py` passed 43 tests; `bash apply.sh main verify` reports `EXPECTED` = `REPLAYED` = `HEAD_PRODUCT` `46fdcf44f19543390ad70b572f41fc5d5d334fe2`, `DIFFERING_PATHS 0`, `MAIN REPLAY PASS` and reverse PASS. No platform packaging/build was run; installed behavior was not tested.


## 99-visual-lifecycle-gates.patch

- Requirement: R-MAIN-035. Product commit `12dc31cd` (36 product paths); patch SHA-256 `90c96ed8ea348d865d569c63d1518558fc49499af6e966224361edae12c57c68`, 367801 bytes.
- Change: dashboard visual effects, active polling and the tutorial follow timer are gated on real foreground and window visibility — Android requires the Activity to be resumed, desktop requires the window to be visible (the tour also requires focus) — so hidden, minimized or blurred UI mounts no tickers and runs no polls; the two new dashboard view files (`portal_direct_bus.dart`, `portal_route_country.dart`) join the frozen lint baseline; tests and lint-baseline additions ride with the product change. This is a test-only candidate: no build, installation or publication.
- Verification: parent ran the Flutter suite 740/740 and `flutter analyze` clean in this integrated tree, and the lint-baseline test 5/5; full main replay passed; `git diff --check` clean. No platform build or packaging was run; installed behavior was not tested.

## Release driver patch 318 (pipeline-only)

- Requirement: R-MAIN-036. No product patch: `pipeline/release/build_release.py` `PATCH` advanced 317 → 318 with `VERSION` still `'0.8.01'` and `pubspec.yaml` still `0.8.01+2026122003`.
- Change: the recomputed Android versionCode is `(2026122003 + 5000) // 100 * 100 + 318 = 2026127318`, suffix 318, greater than patch 317's `2026127317` — monotonic.
- Verification: `python3 pipeline/release/test_build_release.py` passed; `bash apply.sh main verify` reports zero differing paths, `MAIN REPLAY PASS` and reverse PASS. No platform packaging/build was run; installed behavior was not tested.


## 100-dashboard-xray-ping-checklist.patch

- Requirement: R-MAIN-037. Product commit `6c577b75` (22 product paths); patch SHA-256 `fbb2bd48afc007185cc731e04bdaad8cb72c6057a9eee0f45bf0ad8a794a2f08`, 87624 bytes.
- Change: filter focus toggles off on a repeated DIRECT/bypassed chip and stays a purely visual selection; Network mode no longer draws a group icon in the portal centre; TV D-pad Up from the mode control returns focus to the gateway; the Xray whole-list sweep shares one 120 s budget across batches, worker rounds and fallbacks so every visible row gets a measured delay or an honest timeout; the Motorola three-slot ping history keeps its applied scope/identity across saved state and suppresses duplicate echoes.
- Verification: integrated dashboard+providers+xray gate 1618 passed / 2 skipped, `flutter analyze` clean, `git diff --check` clean; full main replay passed. No platform build or packaging was run; installed behavior was not tested.

## Release driver patch 319 (pipeline-only)

- Requirement: R-MAIN-038. No product patch: `pipeline/release/build_release.py` `PATCH` advanced 318 -> 319 with `VERSION` still `'0.8.01'` and `pubspec.yaml` still `0.8.01+2026122003`.
- Change: the recomputed Android versionCode is `(2026122003 + 5000) // 100 * 100 + 319 = 2026127319`, suffix 319, greater than patch 318's `2026127318` - monotonic.
- Verification: `python3 pipeline/release/test_build_release.py` passed; `bash apply.sh main verify` reports zero differing paths, `MAIN REPLAY PASS` and reverse PASS. No platform packaging/build was run; installed behavior was not tested.


## 101-dashboard-side-bus-sky-notification.patch

- Requirement: R-MAIN-039. Product commit `0641615d` (20 product paths); patch SHA-256 `40d0a6221ae2add97b607ae9166fcf8212cf37111b7fb9d3e0fa0c7541804b9e`, 213162 bytes.
- Change: edge bus with one wire per filter card entering the Settings/Subscriptions buttons from below and the header chains Settings->Apps->top, Subscriptions->Connections->knee->top with the Direct/kB/s label at the knee; ordinary card->disc tracks become horizontal/45-degree/orthogonal segments; portal sky: nebulae drift visibly, planets leave past the rim without shrinking and a surviving planet no longer jumps when its neighbour leaves; notification ping refreshes while the screen is interactive and coalesces while it is off (PowerManager.isInteractive + ACTION_SCREEN_ON/OFF); a focused card keeps its thick rim regardless of traffic; the card country/flag comes from the actually selected outbound (DIRECT shows the Direct label); the connections button is restored with Direct and its rate beside it.
- Verification: integrated dashboard+providers+xray gate 1577 passed, analyzer clean, `git diff --check` clean; NotificationRefreshGateTest 7/7 JVM tests passed; full main replay passed. No platform build was run in this step.

## Release driver patch 320 (pipeline-only)

- Requirement: R-MAIN-040. No product patch: `pipeline/release/build_release.py` `PATCH` advanced 319 -> 320 with `VERSION` still `'0.8.01'` and `pubspec.yaml` still `0.8.01+2026122003`.
- Change: the recomputed Android versionCode is `(2026122003 + 5000) // 100 * 100 + 320 = 2026127320`, suffix 320, greater than patch 319's `2026127319` - monotonic.
- Verification: `python3 pipeline/release/test_build_release.py` passed; `bash apply.sh main verify` reports zero differing paths, `MAIN REPLAY PASS` and reverse PASS. No platform packaging/build was run; installed behavior was not tested.

## 102-corner-bus-direction.patch

- Requirement: R-MAIN-041. Product commit `28d1e661` (7 paths); patch SHA-256 `c52c4ac75ade76367be617181f5d3f12fe1943cb95e252b1247cd0166b48be44`, 20403 bytes.
- Change: header full-bleed (corner buttons flush at screen edges in narrow and wide layouts; body keeps 16 px side inset); side-bus lane shortened to card -> rail -> vertical rise into the hub bottom at its own railX inside the hub width (no stagger knee); appsOutlet and connectionsOutlet removed from geometry and painter; bus packets run button -> card; portal track packets follow the heavier of download/upload only.
- Verification: `flutter test --no-pub test/views/dashboard` 612 passed; tutorial/home/access suites 102 passed; touched-file analyzer clean; `git diff --check` clean. No platform build in this step.


## 103-cards-direct-edge-wires.patch

- Requirement: R-MAIN-043. Product commit `0f5901ca` (11 product paths); patch SHA-256 `1915b21cde871eb904572d80fe202d4187ceadc95701d3711a821dea1506c2fa`, 245202 bytes.
- Change: circuit shortened to five rows (max five ordinary cards left, overflow on the right above one aggregated DIRECT card bottom-right with a row per DIRECT service and the DIRECT-only total); ordinary wires plug horizontally into the screen border, the single DIRECT wire goes down and right into the border; no header-button chains and nothing at the top; packets follow the dominant direction (download portal->card->wall, upload wall->card->portal); plan card follows the shorter circuit.
- Verification: dashboard suite 616 passed; analyzer clean; `git diff --check` clean; main replay passed. No platform build in this step.

## Release driver patch 322 (pipeline-only)

- Requirement: R-MAIN-044. `pipeline/release/build_release.py` `PATCH` advanced 321 -> 322 with `VERSION` still `'0.8.01'`.
- Change: recomputed Android versionCode `(2026122003 + 5000) // 100 * 100 + 322 = 2026127322`.
- Verification: driver tests and main replay passed. No platform build in this step.


## 104-wifi-suspended-glyph.patch

- Requirement: R-MAIN-045. Product commit `0e43fa2c` (2 product paths); patch SHA-256 `a77d784f66310454f7663926223644b36148c71bd0b995d20cc24f10f9736cd6`, 3098 bytes.
- Change: the portal gateway core checks `suspended` (current Wi-Fi SSID is in the exception list) before the connected-route-mark branch, so the Wi-Fi off glyph is shown over the portal while the tunnel is suspended; regression test added.
- Verification: dashboard suite 617 passed; analyzer clean; `git diff --check` clean; main replay passed.

## Release driver patch 323 (pipeline-only)

- Requirement: R-MAIN-046. `PATCH` advanced 322 -> 323, VERSION '0.8.01'; recomputed Android versionCode `2026127323`.
- Verification: driver tests and main replay passed.


## 105-polish-focus-suspend.patch

- Requirement: R-MAIN-047. Product commit `9428f6fb` (8 product paths); patch SHA-256 `875e1ac4463acaa510614de1f8b668747ebb07351389c4b8e190155efd3cb4e6`, 31447 bytes.
- Change: DIRECT aggregate card footer — Direct caption bottom-left and the single aggregate kB/s bottom-right, per-service rows carry no rates; two-way visual focus between a filter chip and its card (blank tap clears both; TV cards stay inert); rounded corners (~4 dp fillets) on the side-bus/portal tracks; heavier (w700 headline) session KB/MB counter on the portal; suspended tunnel blurs the portal behind the Wi-Fi off glyph and stops its clock.
- Verification: dashboard suite 617 passed; analyzer clean; `git diff --check` clean; main replay passed.

## Release driver patch 324 (pipeline-only)

- Requirement: R-MAIN-048. `PATCH` advanced 323 -> 324; recomputed Android versionCode `2026127324`.
- Verification: driver tests and main replay passed.


## 106-suspend-resume-stars-scroll.patch

- Requirement: R-MAIN-049. Product commit `6f89788e` (7 product paths); patch SHA-256 `dda7e72ffad353543e779e60201dabe62b7026a2116ac47a4103e6c5af432f2a`, 24772 bytes.
- Change: followRecord/syncFromNative keep the run while `suspendProvider` is true (a park on an excluded SSID no longer ends the run, so leaving the SSID auto-resumes); at least 50% of the portal stars (56/112) escape the portal rim and fade at the end of their flight; a card tap requests the filter strip to reveal its chip (post-frame animated scroll, repeated taps included, TV inert).
- Verification: providers+dashboard 1545 passed; analyzer clean; `git diff --check` clean; main replay passed.

## Release driver patch 325 (pipeline-only)

- Requirement: R-MAIN-050. `PATCH` advanced 324 -> 325; recomputed Android versionCode `2026127325`.
- Verification: driver tests and main replay passed.


## 107-parked-run-clock.patch

- Requirement: R-MAIN-051. Product commit `9b0182c1` (3 product paths); patch SHA-256 `c77101f78ac36754b9ceeed18842c3fa7a4717543e0c46d8d2ce26304d8cbbe6`, 5005 bytes.
- Change: PortalStatusNotifier.onChange keeps runTimeProvider while suspendProvider is true (a parked tunnel's Off record no longer clears isStart); followRecord/syncFromNative guards kept; the suspend test now delivers Active -> Off to both listeners and syncFromNative.
- Verification: setup_action_test 112 passed; main replay passed.

## Release driver patch 326 (pipeline-only)

- Requirement: R-MAIN-052. PATCH 325 -> 326; Android versionCode 2026127326.


## 108-portal-space-theme.patch

- Requirement: R-MAIN-053. Product commit `e2ba418a` (39 product paths, 3 new files: lib/ui/portal_palette.dart, lib/views/dashboard/portal_stage.dart, test/views/dashboard/portal_palette_test.dart); patch SHA-256 `2a5772cfabeb094e89cede39c52d6f638b9d1905db529763981ecbf9c44f9cc2`, 285553 bytes.
- Change: ThemeStyle.space added; Theme mode selector offers FLClashX / Portal Classic / Portal Space in seven locales; Portal Space renders the StartScreen gateway (П frame with sky, neon palette, status panels, Rules row, protocol/flag rows) on top of current 106 behaviour; switching themes does not stop or start the portal; fresh install stays Portal Classic; contrast test in portal_palette_test.
- Verification: lane suites 1,162 passed; integration analysis clean; integration gate views+providers+common+models 3383 passed, 3 pre-existing failures in About/DNS-default tests (out of theme scope).

## Release driver patch 327 (pipeline-only)

- Requirement: R-MAIN-054. PATCH 326 -> 327; Android versionCode 2026127327.


## 109-dns-defaults-about-link.patch

- Requirement: R-MAIN-055. Product commit `7bb395df` (4 product paths); patch SHA-256 `1dd5425aa1e913d90a2a610d42cdfa788420aedc6b84ee3ddc92f634c8545013`, 6979 bytes.
- Change: Dns fake-ip-filter defaults 'dns.msftncsi.com', 'www.msftncsi.com' in model and generated code (matches prizrak-core v1.19.35); About -> Built on adds the Portal repository link (github.com/saved-j/portal).
- Verification: about_test passed, dns_override_test defaults test passed; replay passed.

## Release driver patch 328 (pipeline-only)

- Requirement: R-MAIN-056. PATCH 327 -> 328; Android versionCode 2026127328.


## 110-dns-disable-mapping.patch

- Requirement: R-MAIN-057. Product commit `c2328cf2`; patch SHA-256 `498fc211dd8670fbcb3243d4ead103438928329710ab1f3dc4c4f4bb353ed267`, 60482 bytes.
- Change: Dns.fakeIpDisableMapping bool (default false), DnsOverrideKey entry, clash_schema boolean, dns editor toggle, regenerated freezed/g.dart via build_runner, tests.
- Verification: dns_override_test 27 passed, models 360 passed (lane), analyze clean, git diff --check clean.

## Release driver patch 329 (pipeline-only)

- Requirement: R-MAIN-058. PATCH 328 -> 329; Android versionCode 2026127329.


## 111-space-restyle-auto-editor-shade-xray-traffic.patch

- Requirement: R-MAIN-059. Product commits bcde0d54 + 66c283b1 (33 product paths); patch SHA-256 `5ec4406ff6ec233d49330d73278d9965dc0c9c23073f5f819b7afd8bb60268c8`, 196006 bytes.
- Change: Portal Space builds the Portal Classic dashboard (neon skin only); AUTO exclusion rows update live under the overlay pause; Xray shade Test keeps its spinner, haptic shared, notification updates in place; Xray TUN traffic counters via JNI + native shade sampler + Dart provider routing by active owner.
- Verification: providers+dashboard+manager+plugins gate passed; analyze clean; git diff --check clean.

## Release driver patch 330 (pipeline-only)

- Requirement: R-MAIN-060. PATCH 329 -> 330; Android versionCode 2026127330.


## 112-space-v3-shader.patch

- Requirement: R-MAIN-061. Product commit `896e7862`; patch SHA-256 `479c623cb48b649eaf300521961cd7b314162d1e848ab0eff0118226e7103071`, 76040 bytes.
- Change: Portal Space hero draws the v3 shader (shaders/portal_space.frag via FragmentProgram), power on 2.25 s / off 1.65 s, standby screen; Classic/FLClashX unchanged; layout stays Classic.
- Verification: dashboard tests 652 passed; analyze clean; git diff --check clean.

## Release driver patch 331 (pipeline-only)

- Requirement: R-MAIN-062. PATCH 330 -> 331; Android versionCode 2026127331.


## 113-space-styles.patch

- Requirement: R-MAIN-063. Product commit ced6581c; patch SHA-256 \`2b6c91d92f0392e34f939e8383901ad05ebb5d87a219e5e8c22174d2460fc02a\`, 20899 bytes.
- Change: owner-supplied Portal-Space.patch — PortalPalette.dashboard + build-time style table, theme/hero/controls/stage/auto-fastest/shader updates.
- Verification: flutter analyze on touched files clean (lane), applied cleanly on d4f293de.

## Release driver patch 332 (pipeline-only)

- Requirement: R-MAIN-064. PATCH 331 -> 332; Android versionCode 2026127332.

## 114-space-handoff-332.patch

- Requirement: R-MAIN-065. Owner Portal-Handoff.zip (Portal-332.patch) applied: landmarks/scenery/parallax/SpaceTilt, profile title line removed from the dashboard header, Space is the default theme, interactive-parallax toggle inside the theme-style row (Space only).
- Verification: flutter analyze clean; portal_space_stage_test 9/9; integration suite (see 123).

## 115-windows-minimize-on-close-default.patch

- Requirement: R-MAIN-066. Windows default close action = minimize to tray; a saved choice wins. Tests: 148.

## 116-restore-snapshot-helper-service.patch

- Requirement: R-MAIN-067. restore_snapshot.ps1 stops/removes PortalHelperService before Move-Item (+mocked-service rollback test 7 passed).

## 117-simple-notification-server-redraw.patch

- Requirement: R-MAIN-068. Simple-mode shade updates in place on server change (service tests 64, app targeted 41).

## 118-access-live-apply-rule.patch

- Requirement: R-MAIN-069. Desktop access list save live-applies the profile in Network/rule mode (tests 26+143).

## 119-windows-flag-emoji-fallback.patch

- Requirement: R-MAIN-070. Windows flag emoji fallback from bundled SVG assets (50/50 focused tests).

## 120-access-tour-first-run.patch

- Requirement: R-MAIN-071. One-time first-run desktop access tour for unseen users (tutorial shard 39/39).

## 121-desktop-applist-uninstallers-running.patch

- Requirement: R-MAIN-072. Desktop app list includes running applications; Windows parser excludes uninsNNN.exe/Uninstall.exe (45 tests).

## 122-desktop-animations-only-when-minimized.patch

- Requirement: R-MAIN-073. Desktop dashboard animations stay on while visible-unfocused; gated on minimize/hide/background; Android still requires resumed (221 tests).

## 123-integration-test-updates.patch

- Requirement: R-MAIN-074. Tests aligned with Space default, removed header title, tour and parallax placement; full suite +6662 ~16 -14 (remaining 14 pre-existing on da298dbd).

## 124-version-0.8.02.patch

- Requirement: R-MAIN-075. pubspec version 0.8.02.

## Release driver patch 333 (pipeline-only)

- Requirement: R-MAIN-076. PATCH 332 -> 333; Android versionCode 2026127333; VERSION 0.8.02.

## 125-mode-switch-power-first.patch

- Requirement: R-MAIN-077. Connected mode switch: stop old tunnel, keep old mode visuals through closing animation, then change mode and start new core; CommonCircleLoading on the target selector segment while pending (clears on success/failure; manual Start/Stop wins). Tests: mode suite 60/60, hero/stage/gateway 80/80; analyze clean.

## 126-tutorial-network-first-page.patch

- Requirement: R-MAIN-078. Fresh Portal-network tournament starts at page 1 of 9 (no fromStep=1 skip; page 1 passable when already in network mode without switching to Simple); Simple-start flow unchanged; saved checkpoints keep mapping; new checkpoints use displayed page number. 24 files incl. 7 locales. Tests: 95 tutorial + 660 dashboard pass.

## Release driver patch 334 (pipeline-only)

- Requirement: R-MAIN-079. PATCH 333 -> 334; Android versionCode 2026127334; VERSION 0.8.02.

## 127-tutorial-step2-strip-fresh.patch

- Requirement: R-MAIN-080. Root cause: 12dc31cd tied dashboard TickerMode to the overlay pause (froze fling ticker and Riverpod chip rebuilds); ea3563c2 kept a visual-gate check in the scroll-lock rebuild (Simple-mode scroll unlocked under mask). Fix: foreground overlays keep visual/data pause but leave interaction tickers and provider rebuilds active; AUTO shimmer follows the visual gate separately; scroll-lock physics rebuilds when the tour opens/closes. Tests: 279 tutorial/dashboard widget tests pass.

## Release driver patch 335 (pipeline-only)

- Requirement: R-MAIN-081. PATCH 334 -> 335; Android versionCode 2026127335; VERSION 0.8.02.

## Unregistered 0.8.03 subscription candidate (integration pending)

- Requirement: R-MAIN-082. Mixed-link conversion for Mihomo/Xray, explicit node-only Xray-to-Mihomo opt-in, service-rule selection persisted per profile, GUI/deep-link import choice, raw-body title, duplicate URL guards, and Xray-only Simple import. Product commit is on the isolated worktree branch; the integration owner must assign a numbered patch and register its digest after merge. No release build or installed-device claim is attached to this entry.

## 128-subscription-page-compact.patch

- Requirement: R-MAIN-082. Compact subscription cards; visible gear opens the existing context menu; QR, delete, edit moved from the menu onto the card. Tests: 66 profile/subscription widget tests pass.

## 129-third-party-mixed-subscriptions.patch

- Requirement: R-MAIN-083. Mixed-format link lists produce usable Mihomo and Xray formats; import asks which slots to use and which inline service rules to apply; choice persists per profile; duplicate batch/in-flight guards; GUI submit stays in form until import completes; #profile-title parsed without raw.githubusercontent.com fallback; explicit Xray JSON -> Mihomo copies nodes only and warns. Docs: docs/SUBSCRIPTION_CONVERSION_0_8_03.md. Tests: 303 passed, 1 skipped; synthetic conversions pass against the pinned Go core.

## 130-space-depth-fog.patch

- Requirement: R-MAIN-084. Portal Space flight: distant planets fade slightly, shift toward blue, and sit in a soft nebula halo; existing painter and visual gate only, no new shader/blur/network. Tests: Space 10/10, dashboard 668/668.

## Release driver patch 336 (pipeline-only)

- Requirement: R-MAIN-085. PATCH 335 -> 336; VERSION 0.8.03; Android versionCode 2026127336.

## 131-space-saturn-rings-parallax.patch

- Requirement: R-MAIN-086: owner 27 Dec 23:24 — rings must go with the planet, look like a plane; nebulae must parallax.
- Title: Portal Space: Saturn rings leave with the planet (elliptical plane); nebulae/galaxies respond to parallax

## 132-subscription-expiry-regression.patch

- Requirement: R-MAIN-087: owner 28 Dec 00:03/00:07 — expiry date never read (⏳ always); regression from e1fad4e2 (v0.6.97/v0.7.00) and daca3a1e (v0.7.84).
- Title: Subscription expiry: stock default UA for core fetch (mihomo) and persist changed header metadata on unchanged config

## 133-subscription-ticket-card.patch

- Requirement: R-MAIN-088: owner 27 Dec 23:40 — own ticket-card design.
- Title: Subscription page: ticket cards pinned to bottom, hidden QR behind eye, format rows, gear edit-mode with restore and sliding column

## 134-subscription-expiry-reminders.patch

- Requirement: R-MAIN-089: owner 28 Dec 00:06 — remind users when a subscription expires.
- Title: Android expiry reminders at 3d/2d/1d/12h/6h/3h/1h/30m; 1h and 30m warn about losing payment access

## 135-profiles-exit-apply-active.patch

- Requirement: R-MAIN-090: owner 28 Dec 00:11 — back from subscriptions must refresh active config after changes.
- Title: Leaving subscriptions screen re-applies the active profile config when it was modified; no-op otherwise

## 136-dashboard-sticky-scroll-fab.patch

- Requirement: R-MAIN-091: owner 28 Dec 00:17 + 00:53 (FAB hides on wide layout) — UI corrections.
- Title: Dashboard: floating Portal button (liquid-glass aware) + pinned mode selector/filter strip; filter strip always keeps one selected tile

## 137-windows-portal-network-list-lag.patch

- Requirement: R-MAIN-092: user report 27 Dec 22:40 — Windows 0.8.02 portal network list empty at start; candidate fix.
- Title: Windows: Portal network list rows appear from the validated saved profile without waiting for a second async format check

## 138-windows-provider-dir-acl.patch

- Requirement: R-MAIN-093: owner lead 28 Dec 00:47 — core under SYSTEM cannot write providers\<id>\rules in the user profile.
- Title: Windows: grant SYSTEM inheritable Modify on the provider cache subtree so core provider pulls stop failing with Access is denied

## 139-windows-first-launch-ui-freeze.patch

- Requirement: R-MAIN-094: owner 28 Dec 00:48 — first launch on Windows leaves the UI unresponsive until minimize+restore.
- Title: Windows: queue child-surface invalidation and Flutter redraw after the window becomes visible (first-frame blank until minimize/restore)

## 140-tutorial-first-step-enable.patch

- Requirement: R-MAIN-095: owner 28 Dec 00:49 — restore the first tutorial page that lets the user enable the network.
- Title: Tutorial page 1 restored: simulated Simple start, explanation + real switch press turns Portal network on (remove already-active path)

## 141-windows-tutorial-step7-final.patch

- Requirement: R-MAIN-096: owner 28 Dec 00:54 — Windows step 7 final stage opens «Порталы» and cannot complete.
- Title: Tutorial step 7: keep the spotlight during the scroll to the bolt so the last stage cannot expose other controls / leave the dashboard

## Release driver patch 337 (pipeline-only)

- Requirement: R-MAIN-097. PATCH 336 -> 337; VERSION 0.8.03; Android versionCode 2026127337.

## 142-windows-helper-stop-on-exit.patch

- Requirement: R-MAIN-098: full app exit stops PortalHelperService (authenticated shutdown); close-to-tray leaves it; demand-start service; installer does not relaunch an idle Helper.

## Release driver patch 338 (pipeline-only)

- Requirement: R-MAIN-099. PATCH 337 -> 338; VERSION 0.8.03; Android versionCode 2026127338.

## PA-01–07 — desktop agent access

- Add opt-in Portal-owned Dart dispatcher, desktop adapters, consent UI and packaged `tool/portal_agent` loopback gateway + stdio client. See [contract, constraints and tests](../../docs/PORTAL_AGENT_API.md).
- Check `test/agent_*_test.dart` and helper tests with `PORTAL_AGENT_INTEGRATION=1`. Keep installed desktop acceptance separate from fixture and cross-build evidence.
- Owner correction (28 Dec 02:46): package the helper on all desktop builds. Replace the build and developer-mode gates with a saved Settings → Other checkbox; require a fresh pairing for every session. Unchecking revokes access, including during startup. Revert the settings follow-up to restore the previous build gate; no release driver or version change here.

## 143-windows-uninstaller-userdata-path.patch

- Requirement: R-MAIN-100: owner 28 Dec 02:05 — keep the RemoveUserData question but fix the path so it works (option B).
- Title: Windows uninstaller: user-data prompt targets %APPDATA%\Portal (was %APPDATA%\io.portal\xfc)

## 144-dashboard-sticky-scroll-gap.patch

- Requirement: R-MAIN-101: owner 28 Dec 01:30 — unexplained gap between the pinned row and the server list.
- Title: Dashboard: pinned header sizes to its controls so no gap remains between the sticky row and the server list

## 145-portal-agent-api.patch

- Requirement: R-MAIN-102: owner 28 Dec 01:21 — implement Portal Agent API v1 to ease agent debugging on Windows.
- Title: Portal Agent API v1 MVP: loopback HTTPS API with pairing/tokens/capability matrix + MCP gateway (opt-in via PORTAL_AGENT_API)

## 146-portal-power-button.patch

- Requirement: R-MAIN-103: owner 28 Dec 01:32 + 01:58 — Portal-styled compact power symbol with timer.
- Title: Dashboard corner power button: compact Portal П glyph with states off/starting/connected+HH:MM/failed/suspended

## 147-subscription-ticket-card-v2.patch

- Requirement: R-MAIN-104: owner 28 Dec 01:54 — redo the ticket card.
- Title: Subscription ticket card v2: larger QR stub, eye toggle + QR placeholder, checkboxes before labels, icon restore, overlay gear column without resizing the card

## 148-windows-tun-self-loop.patch

- Requirement: R-MAIN-105: owner 28 Dec 01:21/02:01/02:18 — Windows TUN reject loopback; must work with multiple interfaces.
- Title: Windows TUN self-loop: core dials bound to the uplink (IP_UNICAST_IF) no longer return into TUN; QUIC/HTTP panel entries, wake handling, refuse start with only unsafe uplink

## 149-windows-tun-multi-uplink.patch

- Requirement: R-MAIN-106: choose usable uplink when several interfaces exist (no Forwarding/WeakHostSend), don't let host-only virtual interfaces displace the gateway, enforce IPv4 UDP bind.

## Release driver patch 339 (pipeline-only)

- Requirement: R-MAIN-107. PATCH 338 -> 339; VERSION 0.8.03; Android versionCode 2026127339.

## 150-dashboard-sticky-header-visual.patch

- Requirement: R-MAIN-108: pinned header matches the page surface (viewport-anchored wall gradient), filter strip clipped to its row, original 4px separation, no overlap.

## Release driver patch 340 (pipeline-only)

- Requirement: R-MAIN-109. PATCH 339 -> 340; VERSION 0.8.03; Android versionCode 2026127340.

## 151-portal-power-timer-animation.patch

- Requirement: R-MAIN-110: owner 28 Dec 03:02/03:05 — timer frozen at 00:00; П appears/disappears with scale animation.
- Title: Corner power button: timer shows MM:SS / H:MM:SS (seconds were discarded → frozen 00:00) and П scales in/out on show/hide and state changes

## 152-portal-agent-api-defaults.patch

- Requirement: R-MAIN-111: owner 28 Dec 02:46 — API must be on by default with a settings checkbox, not a build flag.
- Title: Portal Agent API: always compiled (no build flag); Settings → Other → Agent access checkbox (default off) starts/stops access and pairing

## 153-subscription-ticket-card-v3.patch

- Requirement: R-MAIN-112: owner 28 Dec 03:02/03:04 — card layout spec.
- Title: Subscription ticket v3 per owner ASCII: centered title and traffic/expiry/days line, full-height QR column with eye toggle, Simple before Mihomo, checkboxes before node counts, gear right-side column (информация/редактировать/удалить/расширить), restore icons and per-format last-connected dates

## 154-dashboard-unpin-mode-row.patch

- Requirement: R-MAIN-113: owner 28 Dec 03:04/03:06 — roll back the sticky row completely.
- Title: Dashboard: remove the pinned header (mode selector/filter strip scroll with the page again); keep the floating Portal button and one-selected filter tile rule

## Release driver patch 341 (pipeline-only)

- Requirement: R-MAIN-114. PATCH 340 -> 341; VERSION 0.8.03; Android versionCode 2026127341.

## 155-subscription-ticket-card-v4.patch

- Requirement: R-MAIN-115: 0.8.02 typography, centered, real icons.

## Release driver patch 342 (pipeline-only)

- Requirement: R-MAIN-116. PATCH 341 -> 342; VERSION 0.8.03; Android versionCode 2026127342.

## 156-subscription-ticket-card-v5.patch

- Requirement: R-MAIN-117: 0.8.02 content, big QR left, selectors right, gear dropdown.

## Release driver patch 343 (pipeline-only)

- Requirement: R-MAIN-118. PATCH 342 -> 343; VERSION 0.8.03; Android versionCode 2026127343.

## 157-dashboard-343-codex.patch

- Requirement: R-MAIN-119: owner 28 Dec 03:52 — apply Codex Dashboard-343 patch.
- Title: Codex Dashboard-343: pinned toolbar rework (mode selector row with filter button, split layout on narrow), sliders/rules icon, tutorialBody2 wording

## 158-subscriptions-343-codex.patch

- Requirement: R-MAIN-120: owner 28 Dec 03:52 — apply Codex Subscriptions-343 patch.
- Title: Codex Subscriptions-343: profiles/portal controls adjustments for the 343 dashboard

## Release driver patch 344 (pipeline-only)

- Requirement: R-MAIN-121. PATCH 343 -> 344; VERSION 0.8.03; Android versionCode 2026127344.

## 159-import-choices-dialog-material-ui.patch

- Requirement: R-MAIN-122: import dialog crash (MaterialLocalizations) fixed by material_ui showDialog.

## Release driver patch 345 (pipeline-only)

- Requirement: R-MAIN-123. PATCH 344 -> 345; VERSION 0.8.03; Android versionCode 2026127345.

## 160-tickets-344-codex.patch

- Requirement: R-MAIN-124: owner 28 Dec 04:21 — Codex Tickets-344 patch.
- Title: Codex Tickets-344: subscription ticket card layout/content updates (profiles.dart, subscription_lights.dart, locales, tests)

## 161-dashboard-344-codex.patch

- Requirement: R-MAIN-125: owner 28 Dec 04:21 — Codex Dashboard-344 patch.
- Title: Codex Dashboard-344: toolbar pin backdrop slice, spacing tweaks in hero/portal controls

## Release driver patch 346 (pipeline-only)

- Requirement: R-MAIN-126. PATCH 345 -> 346; VERSION 0.8.03; Android versionCode 2026127346.

## 162-subscription-refresh-retention.patch

- Requirement: R-MAIN-127 — owner 28 Dec 04:15 — retention fix (thousands of .retained files, 243 MB).
- Title: Retention: bound subscription_refresh_failures.json.retained.* (5 newest, prune on write/startup), restore/rollback/refresh archives bounded, rejected staging keeps 10.

## 163-import-choices-only-when-ambiguous.patch

- Requirement: R-MAIN-128 — owner 28 Dec 04:33 — do not ask when a subscription is a normal mihomo or xray one.
- Title: Import choices: no dialog for clean single-format subscriptions; owner portal-connect recognized and imported silently.

## 164-ticket-menu-center-and-tour-outbound.patch

- Requirement: R-MAIN-129 — owner 28 Dec 04:33 — center sliding menu icons; remove outbound mode control; tour must survive it.
- Title: Ticket menu icons centered; duplicate Outbound mode removed from portals list; unrelated toolbar actions hidden during tutorial step 5.

## 165-tutorial-step7-windows.patch

- Requirement: R-MAIN-130 — owner 28 Dec 04:42 — three tutorial step-7 bugs on Windows.
- Title: Tutorial step 7 on Windows: portal animation stays lit after connection starts; spotlight clipped to visible viewport under pinned header; portals navigation blocked during the tour except on its lesson.

## 166-agent-access-ui-short-link-copy-pin.patch

- Requirement: R-MAIN-131 — owner 28 Dec 04:38 — keep agent access visuals clean; PIN must be copyable.
- Title: Agent access UI: short clickable link (copies address), sha256 hidden in Share button, PIN selectable with Copy button; 7 locales updated.

## 167-windows-empty-server-list-on-start.patch

- Requirement: R-MAIN-132 — owner 28 Dec 04:43 — after app start there are no servers for ~34 s.
- Title: Cold start/refresh: dashboard reads saved profiles Network/Simple rows before opening so the server list is never empty while the refresh and core start.

## 168-import-choices-no-dialog.patch

- Requirement: R-MAIN-133 — owner 28 Dec 05:03 — never ask for client-adapted subscriptions; wireguard goes to Simple, mihomo only works in Network.
- Title: Subscription import: choices dialog removed entirely; Mihomo fills Network, Xray/WireGuard fill Simple, both fill both slots silently, all service groups default; no questions.

## 169-agent-access-lives-while-enabled.patch

- Requirement: R-MAIN-134 — owner 28 Dec 04:52 — agent access must work with the window closed or minimized; remove the "Only while this window is open" wording.
- Title: Agent access lifetime follows the setting checkbox: gateway owned by the app, survives closing the dialog and minimizing/background; stops on uncheck/Stop/app exit; wording updated in all locales and docs.

## 170-tests-after-347-merges.patch

- Requirement: R-MAIN-135 — internal — keep the merged 0.8.03 test suite green.
- Title: Reconcile 9 stale tests after the 0.8.03 merges (subscription card tooltips, compact mode control, TV traversal, tutorial pause lease, Windows ACL expected scripts).

## 171-agent-access-no-grant-cap.patch

- Requirement: R-MAIN-136 — owner 28 Dec 04:58 — access must not be limited to 30 minutes.
- Title: Agent API: remove the 30-minute grant cap; access stays valid while Agent access is on and Portal runs (auto-refresh bearer); PIN expiry for pairing and stop rules kept; Go+Dart+docs+locales.

## 172-full-suite-db-widget-tests.patch

- Requirement: R-MAIN-137 — internal — keep the full 0.8.03 test suite green.
- Title: Full suite: schema version 25 expectations and v24->v25 migration test; regenerated 24 tour goldens; tutorial copy version 68; ticket v5 widget test updates.

## 173-full-suite-lint.patch

- Requirement: R-MAIN-138 — internal — make the test/lint suite green after 0.8.03 merges.
- Title: Restore the design lint contract across lib: superellipse corners, CommonCircleLoading, AppGlyphs, AppTextStyle, commonProxyDecorator, clickable cursors, sheet scroll, platform layering, design package, trash-safe fixtures.

## 174-tour-goldens-after-lint.patch

- Requirement: R-MAIN-139 — internal — keep tour_shots green after the lint merge.
- Title: Refresh 24 tour golden screenshots after the lint contract fixes (superellipse corners, glyphs, loaders).

## Release driver patch 347 (pipeline-only)

- Requirement: R-MAIN-140. PATCH 346 -> 347; VERSION 0.8.03; Android versionCode 2026127347.

## 175-power-icon-rollback.patch

- Requirement: R-MAIN-141 — owner 28 Dec 14:24 — the power icon on the Portals screen turned into an apple; roll back to what worked at 06:00, do not redesign the glyph.
- Title: Roll back the Portals filter power icon from GlyphIcon(AppGlyphs.power) to Material Icon(Icons.power_settings_new) with one deferred lint baseline entry: TonalButtonTheme merges IconThemeData(fill: 1) and the open power ring filled into an apple-like blob.

## 176-windows-start-empty-rows.patch

- Requirement: R-MAIN-142 — owner 28 Dec 14:24 — on Windows the first launch still shows no server list on the dashboard.
- Title: Dashboard rows: disable the delayed row entrance that left every row after the first at opacity 0 on the first frame; primed saved rows paint immediately while format availability and filter reads are pending.

## 177-disclaimer-and-add-screen.patch

- Requirement: R-MAIN-143 — owner 28 Dec 14:23 — the disclaimer is wrong; the add-subscription screen portal has no wall hoses; the buy link should open web.portal-connect.io with a separate Telegram icon.
- Title: Disclaimer says the client is made by the Portal Connect team for its own subscription and also accepts other subscriptions (7 locales); the empty start portal wall reaches the viewport edges via wallInset; the subscription link opens https://web.portal-connect.io with a separate Telegram bot icon.

## 178-profiles-card-action-column.patch

- Requirement: R-MAIN-144 — owner 28 Dec 14:36 — no gear: the six buttons in a column on the same background; hover labels on desktop, long-press names on mobile; restore mode.
- Title: Subscription card: the gear is removed and the six actions sit always visible in a column (details, edit, delete, extend, restore, refresh); desktop hover slides the label out to the left, device long-press shows all six labels; restore toggles a restore mode (checkmarks become restore arrows, backup info, backup hint replaces the update time) that exits on un-press or a tap outside.

## 179-agent-pairing-ux.patch

- Requirement: R-MAIN-145 — owner 28 Dec 14:50 — 120 seconds is too short; all pairing data in one click instead of many.
- Title: Agent access: pairing card/PIN lifetime 120 s to 180 s; Share copies URL, sha256/pairingId line and PIN in one click; docs and tests updated.

## Release driver patch 348 (pipeline-only)

- Requirement: R-MAIN-146. PATCH 347 -> 348; VERSION 0.8.03; Android versionCode 2026127348.

## 180-tests-after-348-merges.patch

- Requirement: R-MAIN-147 — internal — keep the full 0.8.03 test suite green after the power icon rollback.
- Title: Follow the rolled-back Material power icon in default_direct_activation_test (finder by Icon(Icons.power_settings_new) instead of the glyph).

## Release driver patch 349 (pipeline-only)

- Requirement: R-MAIN-148. PATCH 348 -> 349; VERSION 0.8.03; Android versionCode 2026127349.

## 181-tv-qr-subscription-share.patch

- Requirement: R-MAIN-149 — owner 28 Dec 15:09 — add the Happ QR subscription sharing with TV pairing.
- Title: Happ-style QR subscription sharing: receive-subscription QR visible by default on every subscription page including the first/empty one with a wide scan button; the scanner accepts both TV pairing invitations (phone pushes its subscription(s) over LAN, one-time 5-min token) and ordinary subscription links (local import); TV D-pad support, docs and tests.

## 182-tests-after-qr-merge.patch

- Requirement: R-MAIN-150 — internal — keep analyze clean after the QR merge.
- Title: Drop two unused imports in default_direct_activation_test after the QR branch merge.

## 183-width-threshold-and-card-layout.patch

- Requirement: R-MAIN-151 — owner 28 Dec 15:14 — power button/header threshold mismatch, filter strip jump at the threshold, ticket too tall; extend into details, edit left of i.
- Title: One width threshold for the floating power button and the pinned wide header; the filter tile strip keeps its narrow-screen canonical position across the breakpoint; subscription ticket is compact: extend moves into details, edit moves beside (left of) the details button, rail keeps details/delete/restore/refresh.

## 184-pairing-multi-subscriptions.patch

- Requirement: R-MAIN-152 — owner 28 Dec 16:06 — the text must say scan with the phone that has the subscription; after scanning pick subscriptions by checkboxes.
- Title: QR pairing receive text becomes «Отсканируйте смартфоном, на котором есть подписка» in 7 locales; the sender picks subscriptions with checkboxes when there are several; transport carries a bounded list of links in one exchange (16 links/16 KiB, sequential silent import, 422 on failure consumes the token).

## 185-android-agent-access.patch

- Requirement: R-MAIN-153 — owner 28 Dec 16:07 — Android phones must have Agent access too.
- Title: Agent access on Android phones: Settings → Other → Agent access with the same dialog/card/PIN rotation/Share; the Go portalctl gateway is cross-compiled as libportal_agent.so in jniLibs and launched from nativeLibraryDir via the private stdio bridge; same TLS 1.3 pinning, pairing and MCP protocol; reachable from a laptop via adb forward tcp:19444 tcp:19444; Android runtime/traffic snapshots; docs updated.

## 186-windows-tray-outline-active.patch

- Requirement: R-MAIN-154 — owner 28 Dec 16:14 — Windows tray icon outline when inactive and filled when active.
- Title: Windows tray icon: inactive (portal off) state drawn as an outline, active (portal on) state filled, for dark and light taskbar variants; Windows-specific SVG sources and regenerated .ico files, generator updated.

## Release driver patch 350 (pipeline-only)

- Requirement: R-MAIN-155. PATCH 349 -> 350; VERSION 0.8.03; Android versionCode 2026127350.

## 187-qr-placement.patch

- Requirement: R-MAIN-156 — owner 28 Dec 17:17 — QR must not duplicate: only subscriptions list and first screen at the bottom (logo on top), scan button not full width, no scan button on TV without camera.
- Title: Receive QR only on the Subscriptions list and the first/empty start screen, at the bottom with the logo on top; the scan button is narrowed and hidden on TV; receive panels removed from the add sheet, editor and pickers.

## Release driver patch 351 (pipeline-only)

- Requirement: R-MAIN-157. PATCH 350 -> 351; VERSION 0.8.03.

## 188-desktop-visual-no-focus-gate.patch

- Requirement: R-MAIN-158 — owner 28 Dec 18:06 — desktop animations must work unfocused like vanilla FlClashX and stop only when minimized.
- Title: Desktop visuals and polling follow only the window visibility snapshot: animations and polls run focused or not and stop only when the window is hidden/minimized; Android keeps the resumed lifecycle requirement.

## Release driver patch 352 (pipeline-only)

- Requirement: R-MAIN-159. PATCH 351 -> 352; VERSION 0.8.03.

## 189-filter-list-as-portals-mode.patch

- Requirement: R-MAIN-160 — owner 28 Dec 18:55 — apply the whole isolated filter-mode branch onto the common branch.
- Title: Astra 6.3 patch: the filter list becomes a mode of Portals opened from the globe or a button (eval branch content, now on the common branch).

## 190-filter-mode-test-imports.patch

- Requirement: R-MAIN-161 — internal — filter-mode branch tests compile.
- Title: Restore the glyph finder imports the filter-mode tests need.

## 191-filter-mode-inline.patch

- Requirement: R-MAIN-162 — owner 28 Dec 16:36 — inline eye mode with collapsing cards and hidden servers for off filters.
- Title: Inline eye mode: filters collapse into switches in the server list, off filters hide their servers, tutorial and 7 locales updated.

## Release driver patch 353 (pipeline-only)

- Requirement: R-MAIN-163. PATCH 352 -> 353; VERSION 0.8.03.

## 192-agent-access-simple-ux.patch

- Requirement: R-MAIN-164 — owner 28 Dec 18:39 — make agent access simpler and clearer: explain what and why, copy this text into your agent, then choose permissions with Все first.
- Title: Agent access dialog redesigned for a naive user: plain explanation, a copy-the-instructions block for the user agent, permissions with an All checkbox first; 7 locales, docs and tests updated.

## Release driver patch 354 (pipeline-only)

- Requirement: R-MAIN-165. PATCH 353 -> 354; VERSION 0.8.03.

## 193-subscriptions-screens-layout.patch

- Requirement: R-MAIN-166 — owner 28 Dec 19:02 — welcome and working Subscriptions screens were mixed up; restore layout and fix ticket alignment.
- Title: Subscriptions screens after 187: welcome screen restores the drawn portal with hoses plus the form, QR and the subscription link with the Telegram icon; working screen shows QR on top with themed background and tickets below; ticket title/pencil/info aligned and the just-now caption centred.

## Release driver patch 355 (pipeline-only)

- Requirement: R-MAIN-167. PATCH 354 -> 355; VERSION 0.8.03.

## 194-power-fab-liquid-glass.patch

- Requirement: R-MAIN-168 — owner 28 Dec 19:15 — make the floating corner power button obey liquid glass.
- Title: The floating corner power button follows liquid glass in standard and ultra tiers for all states; opaque fill removed when glass is enabled, red off glyph and rim kept.

## Release driver patch 356 (pipeline-only)

- Requirement: R-MAIN-169. PATCH 355 -> 356; VERSION 0.8.03.

## 195-diagnostics-screen.patch

- Requirement: R-MAIN-170 — owner 28 Dec 18:51 and 19:15 — bring back the original dashboard as a Diagnostics screen with a diagnostic default tool set.
- Title: The original card-grid dashboard returns as a separate Diagnostics screen in the sidebar and under Tools on phones, in all themes, with a diagnostic default card set: outbound status, network speed, outbound mode, service status, intranet IP, memory, connection stats.

## Release driver patch 357 (pipeline-only)

- Requirement: R-MAIN-171. PATCH 356 -> 357; VERSION 0.8.03.

## 196-subscriptions-ticket-info.patch

- Requirement: R-MAIN-172 — owner 28 Dec 20:26-20:31 — reload after selection changes, full subscription info in the ticket, real expiry instead of infinity, auto-renewing QR with countdown, collapsible receiver QR.
- Title: Subscriptions screen after changes: exiting re-checks the selected slots, re-fetches and applies them; the ticket shows the full subscription info (name, account, email, provider, status, devices, traffic breakdown, dates, interval, announcements, links); expired-vs-unlimited parsing fixed; the receiver QR collapses on scroll, ticks a countdown and renews itself every cycle.

## Release driver patch 358 (pipeline-only)

- Requirement: R-MAIN-173. PATCH 357 -> 358; VERSION 0.8.03.

## 197-android-back-minimize-after-screens.patch

- Requirement: R-MAIN-174 — owner 28 Dec 22:08 — on Android the back gesture stopped minimizing the app after entering the Subscriptions or the app black/white list screen.
- Title: Only the active page intercepts Android Back: after visiting Subscriptions or the Access control app list the back gesture minimizes the app again (PageView keeps inactive pages whose CommonPopScope vetoed Back).

## Release driver patch 359 (pipeline-only)

- Requirement: R-MAIN-175. PATCH 358 -> 359; VERSION 0.8.03.

## 198-apply-subscription-on-change.patch

- Requirement: R-MAIN-176 — owner 28 Dec 22:08 — apply the selected config at once, then 2s after the last action, queue toggles, vibrate, hold on screen with a top progress bar until applied.
- Title: Subscriptions apply the chosen config immediately on change, coalesce further toggles with a 2s debounce and serial queue (returning to the applied config is a no-op), tap haptics per toggle, block exit with a top progress bar while applying, and keep exit reconciliation as fallback.

## Release driver patch 360 (pipeline-only)

- Requirement: R-MAIN-177. PATCH 359 -> 360; VERSION 0.8.03.

## 199-ticket-360-codex.patch

- Requirement: R-MAIN-178 — owner 28 Dec 22:48 — apply the Codex ticket-screen patch (Portal-Ticket-360.patch) and build it on the M4 Mac.
- Title: Subscription ticket layout from the Codex Portal-Ticket-360 patch.

## Release driver patch 361 (pipeline-only)

- Requirement: R-MAIN-179. PATCH 360 -> 361; VERSION 0.8.03.

## 200-ticket-361-polish.patch

- Requirement: R-MAIN-180 — owner 28 Dec 23:01-23:04 — ticket polish per feedback and the Astra mock colour palette.
- Title: Ticket after owner review: QR expands in place, email next to the name via bullet, five-button right rail back instead of three dots, restore transforms selectors in place, Astra palette with light theme, responsive columns at 900/1400 dp.

## Release driver patch 362 (pipeline-only)

- Requirement: R-MAIN-181. PATCH 361 -> 362; VERSION 0.8.03.

## 201-ticket-362-feedback.patch

- Requirement: R-MAIN-182 — owner 28 Dec 23:41-23:57 — ticket feedback: animation/eye, top-line email, brand colours, icons, tautology, black background, QR defaults, vanilla 0.8.01 welcome layout, Happ-compatible QR parser.
- Title: Ticket feedback 362: v0.8.01 welcome layout and brand colours restored, animated QR expand/collapse with the eye toggle and compact downward expansion on phones, name/email header back, deduplicated info, globe/П mode icons, themed Add-profile background, Happ-compatible plain link imports and parser.

## Release driver patch 363 (pipeline-only)

- Requirement: R-MAIN-183. PATCH 362 -> 363; VERSION 0.8.03.

## 202-version-0.8.03.patch

- Requirement: R-MAIN-184 — release 0.8.03.
- Title: Version 0.8.03.

## Release driver patch 364 (pipeline-only)

- Requirement: R-MAIN-185. PATCH 363 -> 364; VERSION 0.8.03.

## 203-macos-file-import.patch

- Requirement: R-MAIN-186 — owner 29 Dec 00:23 — file-import button on macOS broke (regression vs FlClashX).
- Title: macOS file import: ad-hoc signing preserves the Release.entitlements file-access entitlement so the picker no longer fails before opening the dialog; setup test covers signing args.

## Release driver patch 365 (pipeline-only)

- Requirement: R-MAIN-187. PATCH 364 -> 365; VERSION 0.8.03.

## 204-first-run-ready-gate.patch

- Requirement: R-MAIN-188 — owner 29 Dec 00:33 — on first entry wait as long as needed, but the working screen must show the subscription and servers at once, never an empty screen.
- Title: First-run ready gate: the dashboard shows a loading state until the active subscription rows are ready, uses primed rows on cold start, and falls through to the normal empty state if parsing fails; regression tests added.

## Release driver patch 366 (pipeline-only)

- Requirement: R-MAIN-189. PATCH 365 -> 366; VERSION 0.8.03.

## 205-theme-0803-one-time.patch

- Requirement: R-MAIN-190 — owner 29 Dec 00:51 — Portal theme becomes the default for everyone: first run of 0.8.03 switches the theme to Portal Space once.
- Title: One-time 0.8.03 theme migration: the first launch of 0.8.03 switches existing installs to Portal Space regardless of the previous theme, a persisted upgrade marker prevents repeats, later user choices stick; fresh installs already default to Portal Space.

## Release driver patch 367 (pipeline-only)

- Requirement: R-MAIN-191. PATCH 366 -> 367; VERSION 0.8.03.

## 206-simple-xray-routing.patch

- Requirement: R-MAIN-192 — owner 29 Dec 02:29-02:32 — Simple mode routing must be identical to Happ/Incy/Renoar.
- Title: Simple/Xray routing parity with Happ/Incy: keep the panel routing, DNS, hosts, domainStrategy, matcher, balancers and observatories; inherit sniffing into the app TUN inbound, remap inbound-scoped rules, drop forced public DNS and DIRECT exceptions; prefer routed subscription variants over longer raw lists; red/green regression tests.

## Release driver patch 368 (pipeline-only)

- Requirement: R-MAIN-193. PATCH 367 -> 368; VERSION 0.8.03.

## 207-version-0.8.04.patch

- Requirement: R-MAIN-194 — release 0.8.04.
- Title: Version 0.8.04.

## Release driver patch 369 (pipeline-only)

- Requirement: R-MAIN-195. PATCH 368 -> 369; VERSION 0.8.04.

## 208-energy-benchmarks-369.patch

- Requirement: R-MAIN-196 — profiling evidence for 0.8.04.
- Title: Benchmark docs: Portal 0.8.04 energy profiling (Motorola, Samsung, M1/M4) and pinned sampler.

## 209-tutorial-exceptions-scroll.patch

- Requirement: R-MAIN-197 — owner 29 Dec 14:52.
- Title: Tutorial step 10 (exceptions): force-scroll the dashboard to the top before the spotlight is laid out.

## Release driver patch 371 (pipeline-only)

- Requirement: R-MAIN-198. PATCH 369 -> 371; VERSION 0.8.04.

## 210-release-0.8.10.patch

- Requirement: R-MAIN-199 — promote canary `fba1267b` and set `0.8.10+2026123001`.
- Product range: `0be816fa..cb9cdc96` (after patch 209). Includes subscription recovery, core and desktop Xray changes, Android notifications, dashboard and tutorial fixes, Space rendering, the narrow-window app bar fix, and tests.
- Payload: 124 paths, 348128 bytes; SHA-256 `f1a2c02fc59b6c084d00c43046f2e719e6e625b48c6a22eb5f845e2b0ea8140b`.
- Verification: patches 209 and 210 applied to `c1c8b534` reproduce the target product; 52 Flutter home and lint tests passed. Build and device acceptance are separate.

## Release driver patch 388 (pipeline-only)

- Requirement: R-MAIN-200. PATCH 371 -> 388; VERSION 0.8.10.

## 211-windows-restore-dashboard-maximize.patch

- Requirement: R-MAIN-201 — Windows: after minimizing and maximizing directly, the window stayed `visible=false` and the dashboard was not painted (blank white window).
- Product commit: `3862592b` (cherry-pick of `7401aff1`); paths: lib/manager/window_manager.dart, test/manager/window_manager_test.dart, test/pages/classic_dashboard_test.dart.
- Verification: 1134 Flutter tests passed, `flutter analyze --no-pub` clean (includes `window_manager_test.dart` and `classic_dashboard_test.dart`).
- Payload: 3 paths, 16051 bytes; SHA-256 `df7f88b7c51ea169dab39cf77cb7702797235a55390ff4a6c3729d7c7e0a343f`.

## 212-hero-semantics-dedup.patch

- Requirement: R-MAIN-201 — #18 (expose the hero action only once to accessibility).
- Product commit: `1b900aef`.
- Payload: 5 paths, 11558 bytes; SHA-256 `f9d9ba319c162a4a7fd9a08a4a34109509d350dd68b41ab52d8a939d56bbdd6f`.

## 213-ci-pr-checks.patch

- Requirement: R-MAIN-202 — #19 (CI pull request checks and branch artifacts).
- Product commit: `66c1f6cc`.
- Payload: 1 paths, 12338 bytes; SHA-256 `1287aa20a0f3143005be96d490b2d2525589c4b6c234f41fb42b92230134ad15`.

## 214-access-imported-portable-processes.patch

- Requirement: R-MAIN-203 — #11 (keep imported desktop processes absent from discovery).
- Product commit: `87a72bca`.
- Payload: 9 paths, 39106 bytes; SHA-256 `569fedc50a110c8adc02904629fc4a243231a3fa9234ab83dc2c4889ed7d8a60`.

## 215-windows-upgrade-without-service.patch

- Requirement: R-MAIN-204 — #10 (allow verified upgrades without a registered Helper).
- Product commit: `dd323047`.
- Payload: 5 paths, 26913 bytes; SHA-256 `758ee342335c11e3411e17c4006629ed5303d7534012d26ee064a79935c735b4`.

## 216-core-subscription-status-diagnostics.patch

- Requirement: R-MAIN-205 — #17 (preserve subscription status and redact gateway diagnostics).
- Product commit: `31e201da`.
- Payload: 2 paths, 8044 bytes; SHA-256 `15642a6dfc6714d0842ef0a0e32ee2face06533e250aca51e15d02959a8a8d82`.

## 217-tun-firewall-block-gvisor.patch

- Requirement: R-MAIN-217 — TUN on multi-homed Windows: upstream inbound TCP block on the core executable hung HTTPS through Mixed; now winfw tracks per-path firewall block and Mixed picks the gVisor stack (listener/sing_tun).
- Product commit: `aa827ba3`.
- Verification: go test -race ./... in core PASS; Windows checks on savedesktop (B/E: DNS 6/6, HTTPS 6/6, ~320–390 KB/s, no leaks; A/C/D blocked by WAN forwarding — separate limitation).
- Payload: 9 paths, 15099 bytes; SHA-256 `d28c840a19fce0b251324cb7aa3751f98957afda194f2de692d531c9e2d0fbfe`.

## 218-tun-forwarding-route-leases.patch

- Requirement: R-MAIN-207 — guard forwarding TUN egress with expiring route leases and Helper-bound egress.
- Product commit: `7e4070f8`.
- Payload: 18 paths, 52761 bytes; SHA-256 `654447c7998590e20503e49eff40c24367b51580d3a367f38b000459da6b0b44`.

## 219-tun-forwarding-consent-dialog.patch

- Requirement: R-MAIN-208 — Windows dialog for forwarding uplink — temporary routes, disable sharing or cancel.
- Product commit: `d6e16c7a`.
- Payload: 26 paths, 118658 bytes; SHA-256 `25e30310e1911745bfa5d40041fa54122b9ff7179533aa7aa55a576ea326c849`.
