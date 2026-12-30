# Main follow-up requirements

Earlier release requirements remain in `pipeline/0.7.84/REQUIREMENTS.md`; this file records the approved follow-up scope and does not replace that frozen register. Existing main patches 01-15 remain enabled in REGISTRY.json.

## R-MAIN-016: Select valid Xray documents with loopback

- Source: owner approval following reproduced Android selection failure.
- Symptom: subscription refresh succeeds, but Simple/Xray cannot be selected; preflight reports an incomplete or unsupported node definition.
- Requirement: accept valid Xray loopback service outbounds while preserving source documents, routing, actual-node validation, and rejection of malformed loopback settings.
- Acceptance: regression is RED before the fix, GREEN after; current server response is usable without modification; Motorola can select and start the refreshed Simple/Xray source.
- Status: implemented, parent source tests and Motorola build 289 acceptance verified; see `DEVICE_VERIFICATION_289.json`. Full thermal/battery diagnosis remains open.

## R-MAIN-017: Event-driven Android notification with native uptime

- Source: owner approved replacing background per-second notification reconstruction with native elapsed-time display.
- Supersedes implementation choice: keeping a Dart one-second runtime timer active on Android solely to refresh notification uptime. Preserve the useful uptime display, server, traffic, actions and foreground behavior.
- Requirement: no background Dart one-second shared-state/notification loop. Native notification elapsed time continues correctly across cold tile start, UI attach/background, stop/restart; meaningful state changes still update notification.
- Acceptance: targeted lifecycle/native tests; Motorola shows zero periodic uptime-only notification enqueues in a bounded idle background window after opening UI, while VPN remains active and notification actions remain functional.
- Status: implemented, parent source tests and Motorola build 289 acceptance verified; see `DEVICE_VERIFICATION_289.json`. Full thermal/battery diagnosis remains open.

## R-MAIN-018: Compare tile-only and UI-created runtime

- Source: owner requested comparison of processes started by explicit application launch versus tile-only tunnel launch.
- Requirement: compare actual processes and thread names/counts, memory, CPU and notification activity on the same Motorola and same live tunnel before/after UI creation; distinguish persistent components from active CPU consumers.
- Acceptance: retain machine-read observations; explain extra runtimes/threads with source entry points; do not equate sleeping threads with heating or USB-powered samples with battery-drain proof.
- Status: before-fix process/thread comparison verified on Motorola; see `RUNTIME_COMPARISON.md`. Post-fix energy comparison remains part of R-MAIN-017.

## R-095-001: Preserve the panel's reserve policy

- Source: owner correction, 24 Dec. The subscription's reserve routing and probe timer belong to the subscription, not Portal.
- Requirement: import each full panel document without rewriting its reserve balancers, observatory or schedule. Portal's ordinary non-reserve documents retain their own selection behavior.
- Acceptance: source tests compare routing, outbounds and observatory to the saved panel element; the packaged core accepts it and routed traffic works on a test device.
- Status: commit `a6da86c2` and registered patch 71; source tests + real 26-element fixture pass, native core acceptance on M1 Pro passed. Final APK/device proof pending.

## R-095-002: Notification lightning parity

- Source: owner order, 24 Dec: the notification bolt must sweep and select exactly as the working-screen bolt, including when Flutter is absent.
- Requirement: use the same full list, probe configuration, exclusion policy and winning-node rules; keep the subscription documents untouched, and never replace them with a synthetic one when switching.
- Acceptance: RED/GREEN catalog and stale-run tests, Kotlin bridge tests, device test via notification and screen with the same profile including cold/headless launch.
- Status: commit `a6da86c2` and registered patch 71; Dart missing-feature RED tests and Kotlin catalog/notification GREEN tests verified. Android device and cold/headless notification proof pending.

## R-095-003: Discreet AUTO exclusion editor

- Source: owner order, 23–24 Dec.
- Original requirement: long-press AUTO opened a country dropdown, initially excluding Russia and China by flag and bounded multilingual names. The owner superseded the dropdown on 24 Dec with per-server checkboxes in the actual Simple server list (R-095-009). Preserve the RU/CN initial seed, automatic exclusion and explicit manual choice; do not edit the panel-owned Mihomo URLTest membership or Xray reserve route. Lightning long-press remains its own period control.
- Acceptance: aliases, persistence, fresh profile, all-excluded set and every Portal-owned AUTO selection path have tests; UI long-press is exercised on installed devices.
- Status: original country policy is in patch 71; the new per-server editor is in patch 76. Device proof pending.

## R-095-004: Reproducible all-platform release and energy comparison

- Source: owner order, 24 Dec; autonomous publication authorized after thorough checks while owner sleeps.
- Requirement: freeze every product edit in the main patch registry, prove 1:1 replay, build Android/macOS on Mac and Windows/Linux on their native savedesktop/WSL hosts, return artifacts to the approved integration workspace, verify installed Portal on M1 Pro/Motorola/Samsung/Windows, then publish only verified platform artifacts. Incy, Happ and FlClashX each run a sequential two-hour UI-connect/Home window using the same subscription, with VPN/traffic, PID-filtered logcat, all-process CPU and thermal samples.
- Acceptance: complete artifact manifests/hashes and installation receipts, working tunnel/notification/AUTO on named hosts, measured comparison with min/median/max and tails; any unverified named platform blocks the full release rather than being represented as green.
- Status: candidate 307 builds exist for Android, macOS, Windows and Linux but predate patches 76–77. The owner named `/Users/saved/.work/portal-0.7.96` for the new version. Installed UI and all named-device gates remain pending; comparator logcat and CPU attribution is being audited separately.

## R-095-005: Keep the subscription's IP rules in Android Xray

- Source: owner correction, 24 Dec: restore the panel's reserve behavior and do not rewrite its policy; Samsung comparison showed Portal 17/25 HTTPS against Happ 25/25 and Incy 24/25.
- Reproduction: Android `prepareObservatory` treated any IP-only rule without inbound/domain as its own DNS exception. The preserved 26-document panel fixture has three such original rules per document, including the tier1 balancer route: 78 original rules were discarded at the tunnel adapter boundary.
- Requirement: replace only an exact Portal-generated DNS-address exception; keep all original panel IP, direct and balancer rules and their order. Leave the reserve balancers, observer and timer untouched.
- Acceptance: RED/GREEN regression; compiled native predicate, packaged APK, installed Samsung route and HTTPS checks. Compare with Incy/Happ without claiming a passing source test proves traffic.
- Status: source regression and native predicate passed, release Kotlin compiled; new APK/device proof pending.

## R-095-006: List the nodes of the chosen Simple variant

- Source: owner report that the available nodes disagree with comparator clients; trace of the list and launch paths.
- Reproduction: launch reads `simpleProfileVariantId`, while `xrayServersProvider` always read the primary Xray sibling. A two-variant test showed the list displaying `Primary` while the next start used `Second`/`Third`.
- Requirement: the list reads the exact selected variant of its current profile, or the legacy sibling only when no variants exist; a missing explicit variant must not borrow the primary body.
- Acceptance: RED/GREEN list-to-start test and installed UI comparison. Samsung's existing 26-vs-26 inventory does not by itself reproduce this variant mismatch.
- Status: source test passed; new APK/device proof pending.

## R-095-007: Separate Simple Xray pings from Portal automatic selection

- Source: owner correction, 24 Dec: on every platform Simple mode periodically pings by default but does not automatically pick the fastest server by default.
- Requirement: keep `portalPingXrayEnabled` for measurements and store a separate `portalXrayAutoSelectEnabled` defaulting false. AUTO toggles only Portal-owned selection; turning it on may enable ping, turning it off must not stop ping. Off in the period dialog stops both. The subscription's own reserve routing, balancer and observer remain untouched. Manual lightning still measures and selects on request.
- Acceptance: JSON and live-state tests, UI controls, startup/interval measurements without selection, explicit AUTO selection, no child restart on AUTO-only toggles, all-platform build and installed-device checks.
- Status: product commit `998a79f5` and patch 74; 129 focused tests passed with 2 skipped, targeted analyzer clean. The full Flutter suite still has 16 failures matching the previously observed failing categories. Build and device proof pending.

## R-095-008: Windows private ACL script startup

- Source: an owner-supplied Windows 11 Add Profile screenshot showing `ProcessException` at `process_win.cc:579`; candidate 306 still passed the multiline ACL script via `-Command`.
- Requirement: pass the existing ACL script as UTF-16LE `-EncodedCommand` without changing the owner/SYSTEM rights, exit codes, or junction rejection.
- Acceptance: host-independent exact-script and transport regression tests, Windows-native launch and profile-add verification, then a rebuilt all-platform candidate.
- Status: product commit `de0df7c2`, patch 75 registered, six transport tests and focused Flutter tests passed on macOS; Windows-native installed behavior pending. The screenshot does not identify the customer's installed version.

## R-095-009: Auto Fastest control, exclusion editor and separate Simple intro

- Source: owner orders at 23:19 and 23:26 on 24 Dec, with separate flag/test explicitly confirmed at 23:30. This supersedes the country dropdown UI in R-095-003 but keeps its initial RU/CN AUTO exclusions.
- Requirement: a two-line localized Auto Fastest label shimmers while enabled. Long-press opens a dimmed per-server editor on the real list: unchecked names are grey and excluded from Portal-owned AUTO but remain manually selectable. The localized hint overlays and obscures the subscription card, follows its scroll, and a green frame marks the visible server list instead; a fixed lower-right Material OK saves without a prompt, using liquid glass when transparency is on. Back asks whether to save, discard or stay. A separate first-entry Simple intro uses the owner's exact Russian copy, points at lightning and Auto Fastest, has a close cross, and dismisses on entering either menu. Its stored flag is independent of the general tour.
- Acceptance: RED/GREEN copy, model, chooser, headless catalog, widget, Back and persistence tests; no subscription reserve rewrite; main replay proof; installed narrow-screen Vivo and M4 Max GUI, followed by the previously named platform gates.
- Status: product commit `2bd52d77`, patch 76 registered; follow-up patch 78 (`e2906747`) supplies all seven locale contracts. Patch 79 (`9cb8ea80`) corrects the six geometry and scroll defects found by the owner on installed 308. Fifty-four combined targeted tests and analyzer pass; installed 309 proof still pending.

## Boundaries

- Earlier R-MAIN-016 through R-MAIN-018 and the frozen 0.7.84 requirements remain in force unless the 24 Dec owner instruction explicitly superseded a gate. For 0.7.95 the owner authorized autonomous release only after the specified checks.
- Vivo is now an explicitly authorized test device for this UI batch. No unrelated UI redesign, profile stripping or relaxation of real-node checks. Never alter the reserve mechanism in the subscription.
- Device proof is required; source tests alone are not acceptance.

## R-096-001: Show the tutorial for the active mode

- Source: owner correction on 25 Dec: when Simple mode is active, show its independent mini-intro; when Portal Network is active, show the network tour. The owner approved a shorter unnumbered intro in all supported languages and requested clearance below the close cross and internal scroll at 400% text size.
- Requirement: automatic first entry and manual Settings replay select the tutorial of the currently active mode. Simple and Network retain independent completion flags; opening Network must not force Simple just to teach its switch. The Simple card clears its close and both controls, and enlarged text scrolls inside it.
- Acceptance: RED/GREEN routing and persistence tests, exact RU/EN copy and all-locale parity, 400% layout and internal drag tests, replay proof and installed GUI checks.
- Status: product commit `5495bbfe`, patch 80; 79 focused tests and analyzer pass. Full Flutter suite has 16 baseline failures and zero new failing names. Installed 310 checks pending.

## R-096-002: Make an AUTO editor row a checkbox target

- Source: owner correction on 25 Dec: in the AUTO Fastest exclusion editor, tapping a server anywhere on its row should include/exclude it, not select it for connection. This does not change ordinary manual selection outside the editor.
- Acceptance: tapping row text and tapping its checkbox each toggle the draft exactly once; neither editor tap changes the selected server or saved settings until OK/Save. After the editor closes, even an AUTO-excluded server is still manually selectable.
- Status: product commit `5f49d654`, patch 81. 61 focused tests and analyzer pass; full suite has the same 16 pre-existing failing names and no new failures. Installed 311 proof pending.

## R-098-001: Suppress Simple intro on TV

- Source: owner correction, 25 Dec: tutorials must not launch on TV, including automatic and manual Simple intro.
- Acceptance: TV first entry and replay show no overlay or seen-flag mutation, while phone Simple and Network tutorials still work; replay and installed Android TV behavior are separate gates.
- Status: product commit `57e436e6`, patch 82; focused tests pass. Installed TV verification pending.

## R-098-002: Show protocols in Simple Xray server-row badges

- Source: owner correction, 25 Dec: the right-hand Simple/Xray badge shows `FASTEST MEMBER` instead of the protocol; Network mode already shows protocols. The owner included this fix in 0.7.98.
- Acceptance: balancer and ordinary Xray rows show their real protocol without changing the fastest-member delay or routing; Network labels remain unchanged. Verify on installed UI.
- Status: product commit `57e436e6`, patch 82; focused tests pass. Installed device verification pending.

## R-098-003: Assemble the 0.7.98 release from one versioned product tree

- Source: owner correction, 25 Dec: the TV and right-hand protocol-label fixes belong to 0.7.98 rather than the previous candidate.
- Acceptance: main replay has zero differing paths; Android, macOS, Windows and Linux artifacts all carry 0.7.98 and patch 313, with matching receipts/hashes and installed checks on the named devices. The owner authorized immediate installation and upload on 25 Dec; unverified runtime behavior must not be described as tested.
- Status: original version commit `1865f1bf`, patch 83, produced an Android 312 candidate rejected by the versionCode suffix guard (`812 != 312`). Corrected build commit `9c9a022a`, patch 84, uses `0.7.98+2026122003` and driver patch 313; final packaging pending. Superseded for the next release target by R-MAIN-022: owner corrected the target to literal `0.8.00` with patch 314; no 0.7.98/313 artifacts were built from this tree.

## R-MAIN-019: Draw the gateway only while it is on screen

- Source: owner correction, 25 Dec, GitHub issue #2. The owner explicitly chose visible-window animation regardless of network traffic, not traffic-gated animation, and declined GPU measurement or other-state benchmarking.
- Reproduction: 0.7.98 stopped the gateway ticker for an idle dark portal and an inactive dashboard TickerMode, but a connected gateway kept its display-rate callback after the application became hidden or the desktop window emitted `hide`.
- Requirement: run the gateway frame ticker while its dashboard is visible; stop it when the application is hidden/paused or the desktop window is hidden/minimized, and resume when shown. Keep the existing connection, animation, reduced-motion and TickerMode behaviors. No change to VPN routing or background ping.
- Acceptance: RED/GREEN widget tests assert callback cancellation and resumption for hidden lifecycle, desktop hide/show, and initial hidden window, with a visible portal animating even at zero connections; targeted analyzer and main replay pass. Source tests are not proof of installed Mac behavior or reduced GPU load.
- Status: product commit `ca32d518`, patch 85; focused widget tests 4/4 and adjacent suites 11/11 pass; installed Mac behavior still needs confirmation. GPU usage was not measured, as requested by the owner.

## R-MAIN-020: Show real application icons in desktop Access rows

- Source: owner report that application icons do not render in the black/white app access lists on macOS and Windows; Linux is also in scope when feasible. Android behavior must remain unchanged.
- Requirement: resolve genuine, decoded application icons for installed desktop applications (macOS bundles, Windows `DisplayIcon`/App Paths registry values, Linux `.desktop` entries), keep icon source paths out of `Package` JSON, diagnostics and PROCESS-NAME rules, bound concurrency and cache size, and show the neutral icon tile when no usable icon is available. Preserve hidden/internally selected rows and Android's existing icon path.
- Acceptance: RED/GREEN widget and parser tests on the host, macOS AppKit source check, Windows source gate with MSVC probe on a Windows host, Linux parser/channel tests, and installed comparisons on each named OS. Source tests are not proof of installed behavior.
- Status: product commit `197d0370`, patch 86. On macOS, the three-file focused command passed 16 tests with 2 Windows-only skips; targeted Dart analyzer is clean; the macOS AppKit helper test passed. Windows/Linux native execution and installed-app checks remain pending. No build, install or GPU measurement was performed.

## R-MAIN-021: Focus-gated portal visuals and Corner Rows filter flows

- Source: owner-approved Corner Rows dashboard candidate and global visual gate: animate only while the app is foreground/resumed, the desktop window is visible and focused, the dashboard is the active uncovered page, tickers are enabled and reduced motion is off. Shared contract in `worktrees/CONTRACT.md`; owner declined GPU measurement and did not request traffic-gated animation for a visible connected portal.
- Requirement: one shared `PortalVisualFocusScope` controls gateway and filter circuit; stop gateway ticker, circuit packet ticker and one-second expiry timer when any condition fails while keeping flow bookkeeping; show only actual subscription filter names with observed positive byte delta in the rolling five-minute window, at most eight slots including reserved upper-left DIRECT, real rates, static stale tracks and reduced-motion behavior; update the gateway planet art and off-state red power glyph without claiming GPU savings.
- Acceptance: focused widget/provider/manager tests for focus transitions, covering routes, overlay pause leases, window visibility/focus, flow accounting, geometry and gateway rendering; targeted analyzer and main replay. Source tests do not prove installed macOS or Windows behavior.
- Status: product commit `e5edd19e`, patch 87. 295 focused tests passed across dashboard, circuit, flow, gateway, mode, hero, window manager, setup action, core manager and layering files; targeted Dart analyzer reports no issues. One existing hero teardown test exposed a deactivated-ancestor lookup when an overlay pause lease is released during unmount; the shared focus scope now caches the window snapshot for notification-safe reconciliation. Installed behavior and GPU usage were not measured or claimed; full-suite claim not made.

## R-MAIN-022: Set the 0.8.00 release version and patch 314

- Source: owner correction after the 0.7.98/313 candidate: target is the exact literal product version `0.8.00` (not normalized to `0.8.0`) with patch 314. Preserve the monotonic Android versionCode invariant.
- Requirement: set `pubspec.yaml` to `0.8.00+2026122003`, keep the build base byte-for-byte compatible with the monotonic versionCode formula, set release driver `VERSION = '0.8.00'` and `PATCH = 314`, register the version bump as its own `pipeline/main` patch, and never normalize the literal silently.
- Acceptance: literal acceptance checks for Dart pub/semver and Flutter manifest handling; publication of the version patch with exact hash; driver tests; main replay with zero differing paths and reverse pass; any platform packaging rejection must be reported with exact output before changing the literal.
- Status: product commit `1d2dcd1c`, patch 88; driver `VERSION = '0.8.00'`, `PATCH = 314`. Scratch `dart pub get --offline` exited 0 for `version: 0.8.00` and `0.8.00+2026122003`; `pub_semver` probe parses and preserves the literal text, and Flutter's manifest parser uses `Version.parse(...).toString()` (source read). Calculated Android versionCode is `2026127314` (suffix 314, greater than patch 313's `2026127313`). `python3 pipeline/release/test_build_release.py` passed 43 tests; main replay passed. No platform build or packaging was run; if a platform packaging step rejects `0.8.00`, report its exact output before altering it. Installed behavior was not tested.

## R-MAIN-023: Portal sky epoch motion and focus-loss blur

- Source: owner-approved 0.8.01 motion lane. The sky's comet paths, planet looks and nebula spots were drawn from per-epoch noise with no pure contract, and losing focus froze the lit portal on one sharp frame.
- Requirement: derive every epoch-varying sky quantity from one deterministic, testable motion contract (`PortalSkyGeometry`): a comet's whole path rotates into a fresh rim sector per epoch, consecutive planet flybys cross the sky in different directions with no two simultaneous planets matching in heading, colour or size, and nebulae sway gently inside the rim. On focus loss render the lit disc once through a static blur instead of a sharp frozen frame, with no clock running while unfocused.
- Acceptance: seeded geometry tests for comets, planets, identities and nebulae; RED/GREEN widget tests for blur on window/app blur and unblur on refocus with zero transient callbacks while blurred; targeted analyzer and main replay.
- Status: product commit `a51a6e95`, patch 89. Geometry tests and blur widget tests passed with the lane; full replay passed. Installed behavior and GPU usage were not measured.

## R-MAIN-024: Named DIRECT aggregate and honest filter-flow data

- Source: owner-approved 0.8.01 filter-data lane. DIRECT bytes were summed into the Portal picture and rows had no routing target, so a chain really exiting DIRECT could not be told apart from portal traffic.
- Requirement: attribute every filter row to its real chain exit (`PortalFilterTarget.portal`/`direct`): chains whose exit is a real DIRECT outbound belong to the «Прямо» direct switch and a named group there keeps its own card while its bytes also sum into the switch's aggregate; one name whose traffic splits across both exits becomes two honest rows. Tooltips count real currently open connections from the latest `getConnections` snapshot (an empty answer is zero, a stale feed is "no data yet"), rates split into upload and download, and connection hosts are display-only and never logged.
- Acceptance: RED/GREEN flow-ledger and tooltip tests for exit attribution, split names, snapshot authority, rate split and the DIRECT aggregate; targeted analyzer and main replay. `docs/PORTAL_0_8_01_FILTER_FLOW_API.md` documents the contract and is non-product.
- Status: product commit `e0dcbb0e`, patch 90; main replay passed. Installed behavior was not tested.

## R-MAIN-025: Corner hub UI with the direct switch

- Source: owner-approved 0.8.01 corner-hub lane over the focus-gated Corner Rows candidate: the reserved upper-left DIRECT slot becomes a noninteractive «Прямо» switch beside the Portal's upper right, with its own upward exiting cable so DIRECT bytes are never drawn into the Portal picture.
- Requirement: render the hub from one immutable `PortalCircuitLayout` geometry shared by painter and widgets; plug DIRECT-track cards into the hub and every other row into the Portal; per-card detail panels with honest no-data/zero-connection states and at most six connections; add the seven-language strings for the hub and detail states to the ARBs and the generated catalogs.
- Acceptance: RED/GREEN circuit, layout-geometry, hero and detail-panel widget tests; seven-language ARB and generated-catalog checks; targeted analyzer and main replay.
- Status: product commit `0d7c1e6e`, patch 91; main replay passed. Installed macOS/Windows behavior was not tested.

## R-MAIN-026: Lazy ping skip only while the host is out of sight

- Source: owner-approved 0.8.01 Mihomo lane. The owner's selected ping interval could go idle for lazy providers even while the rows were on screen, because the stock lazy skip was unconditional.
- Requirement: hold the lazy health-check skip only while the host is out of sight: while the app is visible and the portal is running the scheduler keeps measuring on the selected interval (rows keep refreshing), and backgrounded an idle lazy provider must not wake the radio. A tile-only process with no event listener stays held until the app attaches; manual checks are never held and a stopped portal stays paused.
- Acceptance: RED/GREEN Go tests for the lazy-hold gate, host-active sync on listener attach/detach and the visibility default; targeted analyzer and main replay.
- Status: product commit `1b64c043`, patch 92; Go provider/core tests passed in the lane; main replay passed. No device energy measurement was made.

## R-MAIN-027: One shared Xray measurement for app and shade

- Source: owner-approved 0.8.01 Xray lane plus P0/P1 follow-ups. The native shade and the Dart sweep ran separate measurements that could disagree, and AUTO waited for the last row before switching.
- Requirement: one shared measurement session drives the dashboard trail and the shade number — the notification carries the same number the dashboard holds, written once, never a second probe. The headless sweep chunks exactly like the app's (six tags, four workers, eight-second dials) and folds batches into a progressive picker; AUTO switches the moment a batch names a freshly faster eligible node, ties keep the selected node, refused picks are not retried within the run, and a sweep that measured no valid row is reported as a failure while cancellation never is.
- Acceptance: RED/GREEN Kotlin tests for the progressive picker, the coordinator sweep fence and the measure-slot lifecycle; Dart tests for progressive AUTO, refused-pick accounting, shade latency/failure reporting and no-row failure; targeted analyzer and main replay.
- Status: product commit `33886068`, patch 93; the lane's Kotlin JUnit run passed 125 tests and the focused Dart suites passed; main replay passed. Installed Android behavior was not re-tested.

## R-MAIN-028: Set the 0.8.01 release version and patch 315

- Source: owner correction for the 0.8.01 target: the exact literal product version is `0.8.01` (not normalized) with patch 315. Preserve the monotonic Android versionCode invariant.
- Requirement: set `pubspec.yaml` to `0.8.01+2026122003`, keep the build base byte-for-byte compatible with the monotonic versionCode formula, set release driver `VERSION = '0.8.01'` and `PATCH = 315` with the matching module docstring, register the version bump as its own `pipeline/main` patch, and never normalize the literal silently.
- Acceptance: driver tests including the versionCode suffix guard; publication of the version patch with exact hash; main replay with zero differing paths and reverse pass; any platform packaging rejection must be reported with exact output before changing the literal.
- Status: product commit `39337576`, patch 94. Calculated Android versionCode is `2026127315` (suffix 315, greater than patch 314's `2026127314`). Driver tests and main replay passed. No platform build or packaging was run; installed behavior was not tested.

## R-MAIN-029: Shade Test answers on the main thread; a deferred Test clears its stale number

- Source: owner-approved 0.8.01 Samsung/Android shade lane. The Samsung device showed the shade Test path invoking the app channel from the receiver's worker thread, and a Test handed to the app's own sweep left the old number on display looking fresh.
- Requirement: post the shade Test channel hops on the Android main thread (with a JVM test seam, production uses the main Looper); when a Test is deferred to the app's own sweep, clear the stale displayed number without a failure line and let the app's report land through the shared channel; accept that report only while the record still names Xray as the owner so a queued number can never repoint the other core's notification.
- Acceptance: RED/GREEN Kotlin tests for the main-thread hop, the deferred clear and the owner gate; targeted analyzer and main replay.
- Status: product commit `e57384f6`, patch 95; Kotlin JUnit and focused Dart suites passed in the lane; main replay passed. Installed Samsung behavior was cross-tested by the parent review.

## R-MAIN-030: Engine start resumes the delay watch with the resumed checks

- Source: owner-approved 0.8.01 Motorola watcher lane. After a stop/restart the resumed checks produced native history records that stayed in the core and the rows on screen froze, because the delay watch had been stopped and never restarted.
- Requirement: resume the delay watch together with the resumed checks on engine start so history rows keep refreshing; a headless start (tile with no Flutter listener) still starts no watcher, preserving the background energy contract.
- Acceptance: RED/GREEN Go tests for the resume gate, the headless no-watcher case (android tag) and the sink path (!cgo && !android), with a shared test-listener helper per build tag; targeted analyzer and main replay.
- Status: product commit `dd1750df`, patch 96; parent reran `CGO_ENABLED=0` Go tests 2/2 in the lane; main replay passed. Installed Motorola behavior was cross-tested by the parent review.

## R-MAIN-031: The automatic interval reports the selected node's fresh reading to the shade

- Source: owner-approved 0.8.01 Xray freshness lane. The app's automatic sweep refreshed the dashboard rows but the shade kept the old number until a manual Test.
- Requirement: when the automatic interval produces a fresh reading for the node still selected, report it to the shade through the same native channel the manual path uses — the same measurement session, never a second probe; a cancelled, dead or unasked row reports nothing, and an automatic sweep is never a shade failure.
- Acceptance: RED/GREEN Dart tests for the interval-to-shade report and the silent paths; targeted analyzer and main replay.
- Status: product commit `7a84be7c`, patch 97; parent reran the Flutter suite 32/32 in the lane; main replay passed. Installed Xray app/shade freshness was cross-tested by the parent review.

## R-MAIN-032: Advance the release driver to patch 316

- Source: owner freeze order for the ping-only 0.8.01 candidate: the three ping-integration patches ride the same `0.8.01` version, and every release build needs a fresh monotonic Android versionCode.
- Requirement: set release driver `PATCH = 316` (pipeline file, no product patch; `pubspec.yaml` stays `0.8.01+2026122003` and `VERSION` stays `0.8.01`); preserve the monotonic versionCode invariant; report the recomputed versionCode exactly, and if the driver rejects the version with patch 316, report its exact error without normalizing user values.
- Acceptance: driver tests including the versionCode suffix guard; main replay with zero differing paths and reverse pass.
- Status: pipeline-only commit on `fix/0.8.01-ping-integration` (registry commit, same pattern as `d1dc0935`); recomputed Android versionCode is `(2026122003 + 5000) // 100 * 100 + 316 = 2026127316`, suffix 316, greater than patch 315's `2026127315`. Driver tests and main replay passed. No platform build or packaging was run.


## R-MAIN-033: The DIRECT hub rate and serial bus overlay follow the circuit's one-second ticker

- Source: owner-approved 0.8.01 dashboard UI candidate integrated into the 0.8.01 UI+ping freeze. Independent UI review flagged P1: the hub rate and bus packets rebuilt only on flow events, so the DIRECT hub speed went stale and the packets kept animating after movement stopped. The integrated fix drives both from the circuit's existing one-second runtime ticker.
- Requirement: show the live DIRECT aggregate rate on the hub button and run the serial bus overlay on the circuit's existing one-second runtime ticker so both stop with the movement; label route cards with honest country names from the flag the chain carries; keep the strip tap a visual-only filter focus and show the session fact at the top of the lit portal.
- Acceptance: RED/GREEN Dart tests for the ticker-driven hub rate and packet stop, the bus geometry, the country labels and the filter focus; targeted analyzer and main replay.
- Status: product commit `99eaf80d`, patch 98; dashboard suites 554/554 and xray progressive 8/8 passed in the lane; twelve paths byte-identical to the source UI lane and `portal_controls.dart` keeps the registered freshness block from patch 97; main replay passed. The independent reviewer's P1 findings are fixed in this tree; installed behavior was not re-tested and the reviewer has not yet re-audited this candidate.

## R-MAIN-034: Advance the release driver to patch 317

- Source: owner freeze order for the integrated 0.8.01 UI+ping candidate: the UI patch rides the same `0.8.01` version, and every release build needs a fresh monotonic Android versionCode.
- Requirement: set release driver `PATCH = 317` (pipeline file, no product patch; `pubspec.yaml` stays `0.8.01+2026122003` and `VERSION` stays `0.8.01`); preserve the monotonic versionCode invariant; report the recomputed versionCode exactly.
- Acceptance: driver tests including the versionCode suffix guard; main replay with zero differing paths and reverse pass.
- Status: pipeline-only commit on `fix/0.8.01-ui-integration` (registry commit, same pattern as `300c126b`); recomputed Android versionCode is `(2026122003 + 5000) // 100 * 100 + 317 = 2026127317`, suffix 317, greater than patch 316's `2026127316`. Driver tests and main replay passed. No platform build or packaging was run.


## R-MAIN-035: Gate dashboard visuals, polling and the tour follow timer on real visibility

- Source: owner freeze order for the integrated 0.8.01 UI+energy test-only candidate: UI A+B plus lifecycle poll/tour gates are frozen atop patch 98 as a test-only candidate; independent source reviews remain pending and no build, install or publication is authorized.
- Requirement: dashboard visual effects, active polling and the tutorial follow timer run only while the UI can actually be seen — Android requires the Activity to be resumed, desktop requires the visible window (the tour also requires focus); a hidden, minimized or blurred screen mounts no tickers and runs no polls; register the two new dashboard view files in the lint baseline.
- Acceptance: parent-run Flutter suite 740/740, `flutter analyze` clean, lint baseline 5/5, full main replay with zero differing paths and reverse pass, `git diff --check` clean.
- Status: product commit `12dc31cd`, patch 99. Parent ran the integrated suite 740/740 and analyzer clean; main replay passed. Test-only candidate: no build, installation, publication or push; mixed subscription lane untouched and independent source reviews not yet complete.

## R-MAIN-036: Advance the release driver to patch 318

- Source: owner freeze order for the integrated 0.8.01 UI+energy test-only candidate: the freeze rides the same `0.8.01` version, and every release build needs a fresh monotonic Android versionCode.
- Requirement: set release driver `PATCH = 318` (pipeline file, no product patch; `pubspec.yaml` stays `0.8.01+2026122003` and `VERSION` stays `0.8.01`); preserve the monotonic versionCode invariant; report the recomputed versionCode exactly.
- Acceptance: driver tests including the versionCode suffix guard; main replay with zero differing paths and reverse pass.
- Status: pipeline-only commit on `fix/0.8.01-ui-integration` (registry commit, same pattern as `7d45df1d`); recomputed Android versionCode is `(2026122003 + 5000) // 100 * 100 + 318 = 2026127318`, suffix 318, greater than patch 317's `2026127317`. Driver tests and main replay passed. No platform build or packaging was run.


## R-MAIN-037: Complete the dashboard, ping and Xray checklist fixes on the integrated tree

- Source: owner order of 26 Dec 2026 to finish the whole 22-item 0.8.01 checklist and prepare the release; mixed-subscription import defects deferred by the owner to 0.8.10.
- Requirement: filter focus toggles off on a repeated DIRECT/bypassed chip; the Network portal centre draws no group icon; TV D-pad Up from the mode control returns to the gateway; the Xray whole-list sweep shares one 120 s budget so each visible row yields a delay or an honest timeout; the Motorola three-slot ping history keeps its applied scope and identity and drops duplicate echoes.
- Acceptance: RED/GREEN Dart tests for each fix, integrated dashboard+providers+xray gate green, analyzer clean, main replay with zero differing paths and reverse pass.
- Status: product commit `6c577b75`, patch 100; gate 1618 passed / 2 skipped; analyzer and diff check clean; main replay passed. No build, installation or publication was run in this step.

## R-MAIN-038: Advance the release driver to patch 319

- Source: owner freeze order for the integrated 0.8.01 checklist candidate.
- Requirement: set release driver `PATCH = 319` (pipeline file, no product patch; `pubspec.yaml` stays `0.8.01+2026122003`); preserve the monotonic versionCode invariant; report the recomputed versionCode exactly.
- Acceptance: driver tests including the versionCode suffix guard; main replay with zero differing paths and reverse pass.
- Status: pipeline-only commit; recomputed Android versionCode is `(2026122003 + 5000) // 100 * 100 + 319 = 2026127319`, suffix 319, greater than patch 318's `2026127318`. Driver tests and main replay passed. No platform build or packaging was run.


## R-MAIN-039: Owner 0.8.01 defect fixes after the installed 319 review

- Source: owner feedback on the installed 319 build of 26 Dec 2026 (flags, focus rim, header button, Direct label, side bus, sky motion) and his choice of the screen-interactive notification gate (option A).
- Requirement: edge bus with one wire per card into the corner buttons (bottom entry), Settings->Apps->top and Subscriptions->Connections->knee->top with the Direct/kB/s knee label; card->disc tracks angular; nebulae drift visibly; planets exit past the rim without shrinking; the surviving planet does not jump; notification ping refreshes while the screen is interactive; focused card keeps its rim; country/flag from the selected outbound, DIRECT shows the Direct label; connections button restored with Direct and its rate beside it.
- Acceptance: RED/GREEN widget/geometry tests, NotificationRefreshGateTest 7/7, dashboard+providers gate 1577 passed, analyzer clean, main replay with zero differing paths and reverse pass.
- Status: product commit `0641615d`, patch 101. Gate green; JVM gate passed; main replay passed. No build/install/publication in this step.

## R-MAIN-040: Advance the release driver to patch 320

- Source: owner freeze order for the 0.8.01 verification candidate.
- Requirement: set release driver `PATCH = 320` (pipeline file, no product patch); preserve the monotonic versionCode invariant.
- Acceptance: driver tests; main replay with zero differing paths and reverse pass.
- Status: pipeline-only commit; recomputed Android versionCode `2026127320`. Driver tests and main replay passed. No platform build or packaging was run.

## R-MAIN-041: Corner buttons, vertical bus entry, no top sprouts, traffic-driven ball direction

- Source: owner correction of 26 Dec 2026 (voice + list): gear and subscriptions buttons must stand strictly in the corners; wires must enter the corner buttons vertically; the upward sprouts from the apps and connections buttons must be removed; packets run button -> card and portal track only with the heavier direction.
- Requirement: header full-bleed so settings left edge and subscriptions right edge sit at the screen edge; each side-bus wire keeps its own x inside the hub width and enters the hub bottom edge with a vertical final leg; appsOutlet/connectionsOutlet removed; bus packets sampled button -> card; portal track packets sampled per heavier of download/upload.
- Acceptance: widget/pixel tests for flush corner rects, vertical entry, absence of outlets, packet direction; dashboard suite 612 passed; analyzer clean; diff --check clean.
- Status: product commit `28d1e661`, patch 102. Written and tested; Android Vivo build/install pending in this step.


## R-MAIN-043: Card budget, single DIRECT card, edge wires, common flow direction

- Source: owner messages of 26 Dec 23:56-23:57.
- Requirement: max five ordinary cards in the left column, overflow on the right above one aggregated DIRECT card bottom-right (row per DIRECT service, DIRECT-only total); wires plug into the screen border (no header-button chains, nothing at the top); dominant-direction packets (download portal->card->wall, upload wall->card->portal); plan card follows the shorter circuit.
- Acceptance: widget/layout/pixel tests updated and GREEN (dashboard 616), analyzer clean, diff check clean, main replay pass.
- Status: product commit `0f5901ca`, patch 103.

## R-MAIN-044: Advance the release driver to patch 322

- Source: owner freeze order for the 322 verification build.
- Requirement: `PATCH = 322` pipeline-only; versionCode invariant.
- Status: pipeline-only commit; recomputed Android versionCode `2026127322`.


## R-MAIN-045: Wi-Fi off glyph while suspended on an excluded network

- Source: owner regression report of 27 Dec 00:48.
- Requirement: while `suspended` (current Wi-Fi SSID in exceptions) the portal shows the Wi-Fi off glyph over it, not the route mark.
- Status: product commit `0e43fa2c`, patch 104; dashboard 617 passed.

## R-MAIN-046: Advance the release driver to patch 323

- Source: owner freeze order for the 323 verification build.
- Status: pipeline-only; recomputed Android versionCode 2026127323.


## R-MAIN-047: Final 0.8.01 UI polish (DIRECT footer, two-way focus, rounded corners, counter font, suspended blur)

- Source: owner messages 27 Dec 00:55-01:04.
- Status: product commit `9428f6fb`, patch 105; dashboard 617 passed.

## R-MAIN-048: Advance the release driver to patch 324

- Status: pipeline-only; recomputed Android versionCode 2026127324.


## R-MAIN-049: Park keeps the run; escaping stars; chip reveal on card tap

- Source: owner 27 Dec 01:24-01:29.
- Requirement: excluded-SSID park keeps isStart (auto-resume on leaving); >=50% stars leave the portal frame; card tap scrolls the filter strip to the chip.
- Status: product commit `6f89788e`, patch 106; providers+dashboard 1545 passed.

## R-MAIN-050: Advance the release driver to patch 325

- Status: pipeline-only; recomputed Android versionCode 2026127325.


## R-MAIN-051: Parked run clock — the Off record of an excluded-SSID park must not clear isStart

- Source: owner 27 Dec 01:00 (home Wi-Fi suspend regression), logcat-verified.
- Requirement: PortalStatusNotifier listener must not clear runTimeProvider while suspendProvider is true; followRecord and syncFromNative keep the requested run; leaving the SSID resumes automatically.
- Status: product commit 9b0182c1, patch 107; setup_action_test 112 passed.

## R-MAIN-052: Advance the release driver to patch 326

- Status: pipeline-only; Android versionCode 2026127326.


## R-MAIN-053: Selectable themes — FLClashX / Portal Classic / Portal Space

- Source: owner 27 Dec ~01:31 ("сделай из этого выбираемую в настройках тему..."), names given by owner.
- Requirement: the StartScreen design lives as ThemeStyle.space selectable in Settings; only the interface changes; other screens/system behaviour do not break.
- Status: product commit `e2ba418a`, patch 108; lane suites 1,162 passed; integration gate 3,383 passed (3 pre-existing About/DNS failures unrelated).

## R-MAIN-054: Advance the release driver to patch 327

- Status: pipeline-only; Android versionCode 2026127327.


## R-MAIN-055: DNS defaults spelling and the About repository link

- Source: owner 27 Dec 02:36 ("да, правь модель и возвращай в абоут ссылку на наш репо").
- Status: product commit `7bb395df`, patch 109; about_test and the dns defaults test passed. The DnsOverrideKey parity test still fails: prizrak-core adds RawDNS key fake-ip-disable-mapping which the Dart model lacks.

## R-MAIN-056: Advance the release driver to patch 328

- Status: pipeline-only; Android versionCode 2026127328.


## R-MAIN-057: DNS fake-ip-disable-mapping parity with prizrak-core

- Source: pre-existing failing test/models/dns_override_test.dart parity (core RawDNS key added in prizrak-core v1.19.35).
- Status: product commit `c2328cf2`, patch 110; dns_override_test 27 passed.

## R-MAIN-058: Advance the release driver to patch 329

- Status: pipeline-only; Android versionCode 2026127329.


## R-MAIN-059: Space restyle, AUTO editor live feedback, Xray shade Test and traffic

- Source: owner reports 27 Dec 03:06-03:18.
- Status: product commits bcde0d54 + 66c283b1, patch 111.

## R-MAIN-060: Advance the release driver to patch 330

- Status: pipeline-only; Android versionCode 2026127330.


## R-MAIN-061: Portal Space v3 animation

- Source: owner 27 Dec 03:28 (Portal-v3.zip).
- Status: product commit `896e7862`, patch 112; dashboard 652 passed.

## R-MAIN-062: Advance the release driver to patch 331

- Status: pipeline-only; Android versionCode 2026127331.


## R-MAIN-063: Portal-Space.patch styles in 0.8.01

- Source: owner 27 Dec 04:44 «сделай мне чисто на вивас сборку с этим патчем» then 04:51 «Делай сразу 8.01 на все платформы с этой темой».
- Status: product commit ced6581c, patch 113.

## R-MAIN-064: Advance the release driver to patch 332

- Status: pipeline-only; Android versionCode 2026127332.


## R-MAIN-065: Portal Space handoff 332 + header title removal + Space default

- Source: owner Portal-Handoff.zip 27 Dec 16:20; «надпись портал-коннект … вообще убери»; «поставь галочку интерактивный параллакс прямо в строке темы, и пусть новая тема теперь будет умолчанием».
- Status: patches 114, 123, 124; analyze clean; portal_space_stage_test 9/9.

## R-MAIN-066: Windows minimize-to-tray default

- Source: owner 27 Dec 16:23 «сворачивать при выходе на винде должно быть вкл по умолчанию, да».
- Status: patch 115.

## R-MAIN-067: restore_snapshot retires PortalHelperService (issue #10b)

- Source: owner 27 Dec 16:23 «10б - чиним».
- Status: patch 116.

## R-MAIN-068: Simple-mode shade updates in place

- Source: owner 27 Dec 16:23 «уведомление в "простом режиме" при смене сервера до сих пор перезагружается».
- Status: patch 117.

## R-MAIN-069: access list live-apply in rule mode (issue #11.2)

- Source: owner 27 Dec 16:23 «11.2 - чиним».
- Status: patch 118.

## R-MAIN-070: Windows flag emoji fallback

- Source: owner 27 Dec 16:23 «с4 - подключи фолбек, да, там эмодзи не подтягиваются».
- Status: patch 119.

## R-MAIN-071: desktop access tour one-time first run (issue #11.3)

- Source: owner 27 Dec 16:26 «11.3 возвращаем одноразовый показ при первом запуске для тех кто не видел его ранее».
- Status: patch 120.

## R-MAIN-072: desktop app list running apps + skip uninstallers (issue #11.4)

- Source: owner 27 Dec 16:26 «11.4 да, унинсталлеры убираем, а в первую очередь на десктопах в списке приложений должны быть запущенные приложения вообще».
- Status: patch 121.

## R-MAIN-073: desktop animations only gated on minimize/background

- Source: owner 27 Dec 16:39 «на десктопах можно оставить анимации когда приложение не в фокусе, и гасить их только когда приложение свёрнуто в фон».
- Status: patch 122.

## R-MAIN-074: integration tests update

- Status: patch 123.

## R-MAIN-075: version 0.8.02

- Status: patch 124.

## R-MAIN-076: Advance the release driver to patch 333

- Status: pipeline-only; Android versionCode 2026127333; VERSION 0.8.02.


## R-MAIN-077: connected mode switch powers off then on; busy-core spinner

- Source: owner 27 Dec 18:23 (voice).
- Status: patch 125; commit 182cb3f3.

## R-MAIN-078: tutorial in network mode starts at page 1

- Source: owner 27 Dec 18:46 «начинается почему-то щас с этапа 2 в режиме сети порталов».
- Status: patch 126; commit 2df21f78.

## R-MAIN-079: Advance the release driver to patch 334

- Status: pipeline-only; Android versionCode 2026127334.


## R-MAIN-080: tutorial step 2 strip/exclusion repaint/scroll-lock regression

- Source: owner 27 Dec 19:21, 19:27, 19:30 (Motorola 334; regression since 0.7.84).
- Root cause: 12dc31cd (TickerMode tied to overlay pause) + ea3563c2 (visual gate in scroll lock).
- Status: patch 127; commit 9eb49f51.

## R-MAIN-081: Advance the release driver to patch 335

- Status: pipeline-only; Android versionCode 2026127335; VERSION 0.8.02.

## R-MAIN-082: 0.8.03 mixed and third-party subscriptions

- Source: owner 27 Dec 20:14 and 20:17; supersedes the earlier 0.8.10 deferral in R-MAIN-037.
- Requirement: one URL's independently usable Mihomo/Xray formats and mixed share links work in their own modes; third-party formats claim only valid slots, with Network unavailable without Mihomo. Ambiguous imports ask for mode/target format and optional service rules; any node-only Xray-to-Mihomo conversion must be explicit, explain that Xray routing/reserve cannot transfer, preserve the original Xray document, and refresh the converted copy. Reject duplicate imports, show active slot assignments, keep GUI and deep-link entry functional and honor body `#profile-title` without a raw-content-host label. Never rewrite a subscription's Xray fallback, loopback or burst observer.
- Acceptance: parser/conversion, import-dialog, runtime-rule, database persistence, mode-slot and preservation tests; touched-file analyzer and core converter tests. A source test is not installed-device proof.
- Status: implemented on `fix/third-party-mixed-subscriptions`; targeted Flutter shard and Go converter tests pass, touched-file analyzer clean. No 0.8.03 build or installed Motorola acceptance in this branch; full multi-platform release gates remain pending.


## R-MAIN-082: subscription page compact cards and card actions

- Source: owner 27 Dec 20:14 (next release 0.8.03).
- Status: patch 128; commit 10e73c59.

## R-MAIN-083: mixed and third-party subscriptions

- Source: owner 27 Dec 20:14, 20:17 — deferred mixed work (0.8.10) + all third-party subscription issues + ask slot/format for ambiguous subscriptions.
- Status: patch 129; commit 7cf12e1d (+ test override fix b177422b).

## R-MAIN-084: Portal Space depth fog for distant planets

- Source: owner 27 Dec 20:21.
- Status: patch 130; commit a2230ac9.

## R-MAIN-085: Advance the release driver to patch 336

- Status: pipeline-only; VERSION 0.8.03; Android versionCode 2026127336.

## R-MAIN-086: owner 27 Dec 23:24 — rings must go with the planet, look like a plane; nebulae must parallax.

- Status: patch 131; space-saturn-rings-parallax.

## R-MAIN-087: owner 28 Dec 00:03/00:07 — expiry date never read (⏳ always); regression from e1fad4e2 (v0.6.97/v0.7.00) and daca3a1e (v0.7.84).

- Status: patch 132; subscription-expiry-regression.

## R-MAIN-088: owner 27 Dec 23:40 — own ticket-card design.

- Status: patch 133; subscription-ticket-card.

## R-MAIN-089: owner 28 Dec 00:06 — remind users when a subscription expires.

- Status: patch 134; subscription-expiry-reminders.

## R-MAIN-090: owner 28 Dec 00:11 — back from subscriptions must refresh active config after changes.

- Status: patch 135; profiles-exit-apply-active.

## R-MAIN-091: owner 28 Dec 00:17 + 00:53 (FAB hides on wide layout) — UI corrections.

- Status: patch 136; dashboard-sticky-scroll-fab.

## R-MAIN-092: user report 27 Dec 22:40 — Windows 0.8.02 portal network list empty at start; candidate fix.

- Status: patch 137; windows-portal-network-list-lag.

## R-MAIN-093: owner lead 28 Dec 00:47 — core under SYSTEM cannot write providers\<id>\rules in the user profile.

- Status: patch 138; windows-provider-dir-acl.

## R-MAIN-094: owner 28 Dec 00:48 — first launch on Windows leaves the UI unresponsive until minimize+restore.

- Status: patch 139; windows-first-launch-ui-freeze.

## R-MAIN-095: owner 28 Dec 00:49 — restore the first tutorial page that lets the user enable the network.

- Status: patch 140; tutorial-first-step-enable.

## R-MAIN-096: owner 28 Dec 00:54 — Windows step 7 final stage opens «Порталы» and cannot complete.

- Status: patch 141; windows-tutorial-step7-final.

## R-MAIN-097: Advance the release driver to patch 337

- Status: pipeline-only; VERSION 0.8.03; Android versionCode 2026127337.

## R-MAIN-098: Windows Helper service stop on app exit

- Source: owner 28 Dec 00:47.
- Status: patch 142; commit 6708959c.

## R-MAIN-099: Advance the release driver to patch 338

- Status: pipeline-only; VERSION 0.8.03; Android versionCode 2026127338.

## PA-01–07 — local Agent API v1

- Owner request: desktop agent diagnostics and explicit control for Windows debugging, with a thin MCP adapter. Scope and operator instructions: [desktop contract](../../docs/PORTAL_AGENT_API.md).
- Acceptance: default off; local-only pinned TLS, operator PIN and consent, scoped short-lived sessions, no raw secrets; report engine-specific evidence; require approval and safe readback for controls. Revoke without stopping the VPN.
- Owner correction (28 Dec 02:46): ship by default on desktop; the visible, persistent Agent access checkbox replaces both build-time opt-in and developer mode. It starts unchecked. Only the preference survives restart, never an authorization or listener. Verify checkbox, session revocation and normal staging in agent tests; real installed-client, engine and OS acceptance still required.

## R-MAIN-100: owner 28 Dec 02:05 — keep the RemoveUserData question but fix the path so it works (option B).

- Status: patch 143; windows-uninstaller-userdata-path.

## R-MAIN-101: owner 28 Dec 01:30 — unexplained gap between the pinned row and the server list.

- Status: patch 144; dashboard-sticky-scroll-gap.

## R-MAIN-102: owner 28 Dec 01:21 — implement Portal Agent API v1 to ease agent debugging on Windows.

- Status: patch 145; portal-agent-api.

## R-MAIN-103: owner 28 Dec 01:32 + 01:58 — Portal-styled compact power symbol with timer.

- Status: patch 146; portal-power-button.

## R-MAIN-104: owner 28 Dec 01:54 — redo the ticket card.

- Status: patch 147; subscription-ticket-card-v2.

## R-MAIN-105: owner 28 Dec 01:21/02:01/02:18 — Windows TUN reject loopback; must work with multiple interfaces.

- Status: patch 148; windows-tun-self-loop.

## R-MAIN-106: Windows TUN multi-uplink

- Source: owner 28 Dec 02:18.
- Status: patch 149; commit 5f83a3db.

## R-MAIN-107: Advance the release driver to patch 339

- Status: pipeline-only; VERSION 0.8.03; Android versionCode 2026127339.

## R-MAIN-108: Dashboard sticky header visual fix

- Source: owner 28 Dec 02:24.
- Status: patch 150; commit 193e7338.

## R-MAIN-109: Advance the release driver to patch 340

- Status: pipeline-only; VERSION 0.8.03; Android versionCode 2026127340.

## R-MAIN-110: owner 28 Dec 03:02/03:05 — timer frozen at 00:00; П appears/disappears with scale animation.

- Status: patch 151; portal-power-timer-animation.

## R-MAIN-111: owner 28 Dec 02:46 — API must be on by default with a settings checkbox, not a build flag.

- Status: patch 152; portal-agent-api-defaults.

## R-MAIN-112: owner 28 Dec 03:02/03:04 — card layout spec.

- Status: patch 153; subscription-ticket-card-v3.

## R-MAIN-113: owner 28 Dec 03:04/03:06 — roll back the sticky row completely.

- Status: patch 154; dashboard-unpin-mode-row.

## R-MAIN-114: Advance the release driver to patch 341

- Status: pipeline-only; VERSION 0.8.03; Android versionCode 2026127341.

## R-MAIN-115: Ticket card v4

- Source: owner 28 Dec 03:22, 03:24.
- Status: patch 155; commit 584a7472.

## R-MAIN-116: Advance the release driver to patch 342

- Status: pipeline-only; VERSION 0.8.03; Android versionCode 2026127342.

## R-MAIN-117: Ticket card v5

- Source: owner 28 Dec 03:34.
- Status: patch 156; commit b6364ba1.

## R-MAIN-118: Advance the release driver to patch 343

- Status: pipeline-only; VERSION 0.8.03; Android versionCode 2026127343.

## R-MAIN-119: owner 28 Dec 03:52 — apply Codex Dashboard-343 patch.

- Status: patch 157; dashboard-343-codex.

## R-MAIN-120: owner 28 Dec 03:52 — apply Codex Subscriptions-343 patch.

- Status: patch 158; subscriptions-343-codex.

## R-MAIN-121: Advance the release driver to patch 344

- Status: pipeline-only; VERSION 0.8.03; Android versionCode 2026127344.

## R-MAIN-122: Import dialog crash

- Source: owner 28 Dec 04:12.
- Status: patch 159; commit aca1a2fb.

## R-MAIN-123: Advance the release driver to patch 345

- Status: pipeline-only; VERSION 0.8.03; Android versionCode 2026127345.

## R-MAIN-124: owner 28 Dec 04:21 — Codex Tickets-344 patch.

- Status: patch 160; tickets-344-codex.

## R-MAIN-125: owner 28 Dec 04:21 — Codex Dashboard-344 patch.

- Status: patch 161; dashboard-344-codex.

## R-MAIN-126: Advance the release driver to patch 346

- Status: pipeline-only; VERSION 0.8.03; Android versionCode 2026127346.

## R-MAIN-127: Retention: bound subscription_refresh_failures.json.retained.* (5 newest, prune on write/startup), restore/rollback/refresh archives bounded, rejected staging keeps 10

- Source: owner 28 Dec 04:15 — retention fix (thousands of .retained files, 243 MB).
- Status: patch 162; merge cad0ba6b.

## R-MAIN-128: Import choices: no dialog for clean single-format subscriptions; owner portal-connect recognized and imported silently

- Source: owner 28 Dec 04:33 — do not ask when a subscription is a normal mihomo or xray one.
- Status: patch 163; merge 34333c7b.

## R-MAIN-129: Ticket menu icons centered; duplicate Outbound mode removed from portals list; unrelated toolbar actions hidden during tutorial step 5

- Source: owner 28 Dec 04:33 — center sliding menu icons; remove outbound mode control; tour must survive it.
- Status: patch 164; merge f0fd5dbf.

## R-MAIN-130: Tutorial step 7 on Windows: portal animation stays lit after connection starts; spotlight clipped to visible viewport under pinned header; portals navigation blocked during the tour except on its lesson

- Source: owner 28 Dec 04:42 — three tutorial step-7 bugs on Windows.
- Status: patch 165; merge 5c8695ae.

## R-MAIN-131: Agent access UI: short clickable link (copies address), sha256 hidden in Share button, PIN selectable with Copy button; 7 locales updated

- Source: owner 28 Dec 04:38 — keep agent access visuals clean; PIN must be copyable.
- Status: patch 166; merge 60e3cb20.

## R-MAIN-132: Cold start/refresh: dashboard reads saved profiles Network/Simple rows before opening so the server list is never empty while the refresh and core start

- Source: owner 28 Dec 04:43 — after app start there are no servers for ~34 s.
- Status: patch 167; merge af33dab4.

## R-MAIN-133: Subscription import: choices dialog removed entirely; Mihomo fills Network, Xray/WireGuard fill Simple, both fill both slots silently, all service groups default; no questions

- Source: owner 28 Dec 05:03 — never ask for client-adapted subscriptions; wireguard goes to Simple, mihomo only works in Network.
- Status: patch 168; merge dd23a693.

## R-MAIN-134: Agent access lifetime follows the setting checkbox: gateway owned by the app, survives closing the dialog and minimizing/background; stops on uncheck/Stop/app exit; wording updated in all locales and docs

- Source: owner 28 Dec 04:52 — agent access must work with the window closed or minimized; remove the "Only while this window is open" wording.
- Status: patch 169; merge 7944179c.

## R-MAIN-135: Reconcile 9 stale tests after the 0.8.03 merges (subscription card tooltips, compact mode control, TV traversal, tutorial pause lease, Windows ACL expected scripts)

- Source: internal — keep the merged 0.8.03 test suite green.
- Status: patch 170; merge dc29c068.

## R-MAIN-136: Agent API: remove the 30-minute grant cap; access stays valid while Agent access is on and Portal runs (auto-refresh bearer); PIN expiry for pairing and stop rules kept; Go+Dart+docs+locales

- Source: owner 28 Dec 04:58 — access must not be limited to 30 minutes.
- Status: patch 171; merge 3af4c36d.

## R-MAIN-137: Full suite: schema version 25 expectations and v24->v25 migration test; regenerated 24 tour goldens; tutorial copy version 68; ticket v5 widget test updates

- Source: internal — keep the full 0.8.03 test suite green.
- Status: patch 172; merge deff6d72.

## R-MAIN-138: Restore the design lint contract across lib: superellipse corners, CommonCircleLoading, AppGlyphs, AppTextStyle, commonProxyDecorator, clickable cursors, sheet scroll, platform layering, design package, trash-safe fixtures

- Source: internal — make the test/lint suite green after 0.8.03 merges.
- Status: patch 173; merge 743eacd3.

## R-MAIN-139: Refresh 24 tour golden screenshots after the lint contract fixes (superellipse corners, glyphs, loaders)

- Source: internal — keep tour_shots green after the lint merge.
- Status: patch 174; merge 89bf801d.

## R-MAIN-140: Advance the release driver to patch 347

- Status: pipeline-only; VERSION 0.8.03; Android versionCode 2026127347.

## R-MAIN-141: Roll back the Portals filter power icon from GlyphIcon(AppGlyphs.power) to Material Icon(Icons.power_settings_new) with one deferred lint baseline entry: TonalButtonTheme merges IconThemeData(fill: 1) and the open power ring filled into an apple-like blob

- Source: owner 28 Dec 14:24 — the power icon on the Portals screen turned into an apple; roll back to what worked at 06:00, do not redesign the glyph.
- Status: patch 175; merge 4ed89daf.

## R-MAIN-142: Dashboard rows: disable the delayed row entrance that left every row after the first at opacity 0 on the first frame; primed saved rows paint immediately while format availability and filter reads are pending

- Source: owner 28 Dec 14:24 — on Windows the first launch still shows no server list on the dashboard.
- Status: patch 176; merge 2038354b.

## R-MAIN-143: Disclaimer says the client is made by the Portal Connect team for its own subscription and also accepts other subscriptions (7 locales); the empty start portal wall reaches the viewport edges via wallInset; the subscription link opens https://web.portal-connect.io with a separate Telegram bot icon

- Source: owner 28 Dec 14:23 — the disclaimer is wrong; the add-subscription screen portal has no wall hoses; the buy link should open web.portal-connect.io with a separate Telegram icon.
- Status: patch 177; merge 804e3f2e.

## R-MAIN-144: Subscription card: the gear is removed and the six actions sit always visible in a column (details, edit, delete, extend, restore, refresh); desktop hover slides the label out to the left, device long-press shows all six labels; restore toggles a restore mode (checkmarks become restore arrows, backup info, backup hint replaces the update time) that exits on un-press or a tap outside

- Source: owner 28 Dec 14:36 — no gear: the six buttons in a column on the same background; hover labels on desktop, long-press names on mobile; restore mode.
- Status: patch 178; merge c0a4f29f.

## R-MAIN-145: Agent access: pairing card/PIN lifetime 120 s to 180 s; Share copies URL, sha256/pairingId line and PIN in one click; docs and tests updated

- Source: owner 28 Dec 14:50 — 120 seconds is too short; all pairing data in one click instead of many.
- Status: patch 179; merge 8d1065e1.

## R-MAIN-146: Advance the release driver to patch 348

- Status: pipeline-only; VERSION 0.8.03; Android versionCode 2026127348.

## R-MAIN-147: Follow the rolled-back Material power icon in default_direct_activation_test (finder by Icon(Icons.power_settings_new) instead of the glyph)

- Source: internal — keep the full 0.8.03 test suite green after the power icon rollback.
- Status: patch 180; merge f175ada7b560007883573791ec29046f8b06aa7b.

## R-MAIN-148: Advance the release driver to patch 349

- Status: pipeline-only; VERSION 0.8.03; Android versionCode 2026127349.

## R-MAIN-149: Happ-style QR subscription sharing: receive-subscription QR visible by default on every subscription page including the first/empty one with a wide scan button; the scanner accepts both TV pairing invitations (phone pushes its subscription(s) over LAN, one-time 5-min token) and ordinary subscription links (local import); TV D-pad support, docs and tests

- Source: owner 28 Dec 15:09 — add the Happ QR subscription sharing with TV pairing.
- Status: patch 181; merge d4112e9d.

## R-MAIN-150: Drop two unused imports in default_direct_activation_test after the QR branch merge

- Source: internal — keep analyze clean after the QR merge.
- Status: patch 182; merge 97f00dc1.

## R-MAIN-151: One width threshold for the floating power button and the pinned wide header; the filter tile strip keeps its narrow-screen canonical position across the breakpoint; subscription ticket is compact: extend moves into details, edit moves beside (left of) the details button, rail keeps details/delete/restore/refresh

- Source: owner 28 Dec 15:14 — power button/header threshold mismatch, filter strip jump at the threshold, ticket too tall; extend into details, edit left of i.
- Status: patch 183; merge 0bb93f75.

## R-MAIN-152: QR pairing receive text becomes «Отсканируйте смартфоном, на котором есть подписка» in 7 locales; the sender picks subscriptions with checkboxes when there are several; transport carries a bounded list of links in one exchange (16 links/16 KiB, sequential silent import, 422 on failure consumes the token)

- Source: owner 28 Dec 16:06 — the text must say scan with the phone that has the subscription; after scanning pick subscriptions by checkboxes.
- Status: patch 184; merge 47893cd6.

## R-MAIN-153: Agent access on Android phones: Settings → Other → Agent access with the same dialog/card/PIN rotation/Share; the Go portalctl gateway is cross-compiled as libportal_agent.so in jniLibs and launched from nativeLibraryDir via the private stdio bridge; same TLS 1.3 pinning, pairing and MCP protocol; reachable from a laptop via adb forward tcp:19444 tcp:19444; Android runtime/traffic snapshots; docs updated

- Source: owner 28 Dec 16:07 — Android phones must have Agent access too.
- Status: patch 185; merge a1a4b816.

## R-MAIN-154: Windows tray icon: inactive (portal off) state drawn as an outline, active (portal on) state filled, for dark and light taskbar variants; Windows-specific SVG sources and regenerated .ico files, generator updated

- Source: owner 28 Dec 16:14 — Windows tray icon outline when inactive and filled when active.
- Status: patch 186; merge c2530198.

## R-MAIN-155: Advance the release driver to patch 350

- Status: pipeline-only; VERSION 0.8.03; Android versionCode 2026127350.

## R-MAIN-156: Receive QR only on the Subscriptions list and the first/empty start screen, at the bottom with the logo on top; the scan button is narrowed and hidden on TV; receive panels removed from the add sheet, editor and pickers

- Source: owner 28 Dec 17:17 — QR must not duplicate: only subscriptions list and first screen at the bottom (logo on top), scan button not full width, no scan button on TV without camera.
- Status: patch 187; merge db87a6f4.

## R-MAIN-157: Advance the release driver to patch 351

- Status: pipeline-only; VERSION 0.8.03.

## R-MAIN-158: Desktop visuals and polling follow only the window visibility snapshot: animations and polls run focused or not and stop only when the window is hidden/minimized; Android keeps the resumed lifecycle requirement

- Source: owner 28 Dec 18:06 — desktop animations must work unfocused like vanilla FlClashX and stop only when minimized.
- Status: patch 188; merge babdbbee.

## R-MAIN-159: Advance the release driver to patch 352

- Status: pipeline-only; VERSION 0.8.03.

## R-MAIN-160: Astra 6.3 patch: the filter list becomes a mode of Portals opened from the globe or a button (eval branch content, now on the common branch)

- Source: owner 28 Dec 18:55 — apply the whole isolated filter-mode branch onto the common branch.
- Status: patch 189; merge db2cedad.

## R-MAIN-161: Restore the glyph finder imports the filter-mode tests need

- Source: internal — filter-mode branch tests compile.
- Status: patch 190; merge 9a7a2349.

## R-MAIN-162: Inline eye mode: filters collapse into switches in the server list, off filters hide their servers, tutorial and 7 locales updated

- Source: owner 28 Dec 16:36 — inline eye mode with collapsing cards and hidden servers for off filters.
- Status: patch 191; merge f16e7dbc.

## R-MAIN-163: Advance the release driver to patch 353

- Status: pipeline-only; VERSION 0.8.03.

## R-MAIN-164: Agent access dialog redesigned for a naive user: plain explanation, a copy-the-instructions block for the user agent, permissions with an All checkbox first; 7 locales, docs and tests updated

- Source: owner 28 Dec 18:39 — make agent access simpler and clearer: explain what and why, copy this text into your agent, then choose permissions with Все first.
- Status: patch 192; merge 19bff04d.

## R-MAIN-165: Advance the release driver to patch 354

- Status: pipeline-only; VERSION 0.8.03.

## R-MAIN-166: Subscriptions screens after 187: welcome screen restores the drawn portal with hoses plus the form, QR and the subscription link with the Telegram icon; working screen shows QR on top with themed background and tickets below; ticket title/pencil/info aligned and the just-now caption centred

- Source: owner 28 Dec 19:02 — welcome and working Subscriptions screens were mixed up; restore layout and fix ticket alignment.
- Status: patch 193; merge 54c63c72.

## R-MAIN-167: Advance the release driver to patch 355

- Status: pipeline-only; VERSION 0.8.03.

## R-MAIN-168: The floating corner power button follows liquid glass in standard and ultra tiers for all states; opaque fill removed when glass is enabled, red off glyph and rim kept

- Source: owner 28 Dec 19:15 — make the floating corner power button obey liquid glass.
- Status: patch 194; merge fd3def8b.

## R-MAIN-169: Advance the release driver to patch 356

- Status: pipeline-only; VERSION 0.8.03.

## R-MAIN-170: The original card-grid dashboard returns as a separate Diagnostics screen in the sidebar and under Tools on phones, in all themes, with a diagnostic default card set: outbound status, network speed, outbound mode, service status, intranet IP, memory, connection stats

- Source: owner 28 Dec 18:51 and 19:15 — bring back the original dashboard as a Diagnostics screen with a diagnostic default tool set.
- Status: patch 195; merge 064dd0c3.

## R-MAIN-171: Advance the release driver to patch 357

- Status: pipeline-only; VERSION 0.8.03.

## R-MAIN-172: Subscriptions screen after changes: exiting re-checks the selected slots, re-fetches and applies them; the ticket shows the full subscription info (name, account, email, provider, status, devices, traffic breakdown, dates, interval, announcements, links); expired-vs-unlimited parsing fixed; the receiver QR collapses on scroll, ticks a countdown and renews itself every cycle

- Source: owner 28 Dec 20:26-20:31 — reload after selection changes, full subscription info in the ticket, real expiry instead of infinity, auto-renewing QR with countdown, collapsible receiver QR.
- Status: patch 196; merge 7c6027ff.

## R-MAIN-173: Advance the release driver to patch 358

- Status: pipeline-only; VERSION 0.8.03.

## R-MAIN-174: Only the active page intercepts Android Back: after visiting Subscriptions or the Access control app list the back gesture minimizes the app again (PageView keeps inactive pages whose CommonPopScope vetoed Back)

- Source: owner 28 Dec 22:08 — on Android the back gesture stopped minimizing the app after entering the Subscriptions or the app black/white list screen.
- Status: patch 197; merge 5b1112d1.

## R-MAIN-175: Advance the release driver to patch 359

- Status: pipeline-only; VERSION 0.8.03.

## R-MAIN-176: Subscriptions apply the chosen config immediately on change, coalesce further toggles with a 2s debounce and serial queue (returning to the applied config is a no-op), tap haptics per toggle, block exit with a top progress bar while applying, and keep exit reconciliation as fallback

- Source: owner 28 Dec 22:08 — apply the selected config at once, then 2s after the last action, queue toggles, vibrate, hold on screen with a top progress bar until applied.
- Status: patch 198; merge 1a13ee0e.

## R-MAIN-177: Advance the release driver to patch 360

- Status: pipeline-only; VERSION 0.8.03.

## R-MAIN-178: Subscription ticket layout from the Codex Portal-Ticket-360 patch

- Source: owner 28 Dec 22:48 — apply the Codex ticket-screen patch (Portal-Ticket-360.patch) and build it on the M4 Mac.
- Status: patch 199; merge 2ca10b1f.

## R-MAIN-179: Advance the release driver to patch 361

- Status: pipeline-only; VERSION 0.8.03.

## R-MAIN-180: Ticket after owner review: QR expands in place, email next to the name via bullet, five-button right rail back instead of three dots, restore transforms selectors in place, Astra palette with light theme, responsive columns at 900/1400 dp

- Source: owner 28 Dec 23:01-23:04 — ticket polish per feedback and the Astra mock colour palette.
- Status: patch 200; merge 8b7e1e0b.

## R-MAIN-181: Advance the release driver to patch 362

- Status: pipeline-only; VERSION 0.8.03.

## R-MAIN-182: Ticket feedback 362: v0.8.01 welcome layout and brand colours restored, animated QR expand/collapse with the eye toggle and compact downward expansion on phones, name/email header back, deduplicated info, globe/П mode icons, themed Add-profile background, Happ-compatible plain link imports and parser

- Source: owner 28 Dec 23:41-23:57 — ticket feedback: animation/eye, top-line email, brand colours, icons, tautology, black background, QR defaults, vanilla 0.8.01 welcome layout, Happ-compatible QR parser.
- Status: patch 201; merge 3fae21ba.

## R-MAIN-183: Advance the release driver to patch 363

- Status: pipeline-only; VERSION 0.8.03.

## R-MAIN-184: Version 0.8.03

- Source: release 0.8.03.
- Status: patch 202.

## R-MAIN-185: Advance the release driver to patch 364

- Status: pipeline-only; VERSION 0.8.03.

## R-MAIN-186: macOS file import: ad-hoc signing preserves the Release.entitlements file-access entitlement so the picker no longer fails before opening the dialog; setup test covers signing args

- Source: owner 29 Dec 00:23 — file-import button on macOS broke (regression vs FlClashX).
- Status: patch 203; merge d296ad2f.

## R-MAIN-187: Advance the release driver to patch 365

- Status: pipeline-only; VERSION 0.8.03.

## R-MAIN-188: First-run ready gate: the dashboard shows a loading state until the active subscription rows are ready, uses primed rows on cold start, and falls through to the normal empty state if parsing fails; regression tests added

- Source: owner 29 Dec 00:33 — on first entry wait as long as needed, but the working screen must show the subscription and servers at once, never an empty screen.
- Status: patch 204; merge 729e1dd5.

## R-MAIN-189: Advance the release driver to patch 366

- Status: pipeline-only; VERSION 0.8.03.

## R-MAIN-190: One-time 0.8.03 theme migration: the first launch of 0.8.03 switches existing installs to Portal Space regardless of the previous theme, a persisted upgrade marker prevents repeats, later user choices stick; fresh installs already default to Portal Space

- Source: owner 29 Dec 00:51 — Portal theme becomes the default for everyone: first run of 0.8.03 switches the theme to Portal Space once.
- Status: patch 205; merge 781f06c9.

## R-MAIN-191: Advance the release driver to patch 367

- Status: pipeline-only; VERSION 0.8.03.

## R-MAIN-192: Simple/Xray routing parity with Happ/Incy: keep the panel routing, DNS, hosts, domainStrategy, matcher, balancers and observatories; inherit sniffing into the app TUN inbound, remap inbound-scoped rules, drop forced public DNS and DIRECT exceptions; prefer routed subscription variants over longer raw lists; red/green regression tests

- Source: owner 29 Dec 02:29-02:32 — Simple mode routing must be identical to Happ/Incy/Renoar.
- Status: patch 206; merge f5c37ed4.

## R-MAIN-193: Advance the release driver to patch 368

- Status: pipeline-only; VERSION 0.8.03.

## R-MAIN-194: Version 0.8.04

- Source: release 0.8.04.
- Status: patch 207.

## R-MAIN-195: Advance the release driver to patch 369

- Status: pipeline-only; VERSION 0.8.04.

## R-MAIN-196: 0.8.04 energy benchmark evidence in product tree

- Status: patch 208 (range 82200ba8..c1c8b534).

## R-MAIN-197: Tutorial step 10 exception button scroll

- Source: owner 29 Dec 14:52 — on the last tutorial step (adding exceptions) force-scroll the app to the top so the button is fully visible.
- Status: patch 209; merge 66bbaeac.

## R-MAIN-198: Advance the release driver to patch 371

- Status: pipeline-only; VERSION 0.8.04.

## R-MAIN-199: Prepare Portal 0.8.10 from canary

- Source: owner request to promote canary for 0.8.10.
- Acceptance: reproduce canary `fba1267b` with only the pubspec version changed to `0.8.10+2026123001`; replay and reverse the full main series without differences.
- Status: patch 210 (source only). The narrow-window app bar fix is included; `test/pages/home_test.dart` and `test/lint` passed together. Build and device acceptance are pending.

## R-MAIN-200: Advance the release driver to patch 388

- Status: pipeline-only; VERSION 0.8.10, PATCH 388 after development build 387.

## R-MAIN-201: Restore dashboard painting on direct maximize from minimized (Windows)

- Source: PortalConnect report — Portal 0.8.10 on Windows showed a blank white window after switching the theme; reproduced minimize -> maximize leaving `visible=false`.
- Acceptance: `maximize` re-queries real window visibility; hidden-to-tray windows are not woken; widget tests reproduce before/after on TargetPlatform.windows. Status: patch 211.

## R-MAIN-201: expose the hero action only once to accessibility (#18)

- Acceptance: #18 reproduced in triage and fixed with regression tests; `./apply.sh main verify` replays without differing paths.
- Status: patch 212. Note: managed files (pipeline/, docs/, root apply.sh) are committed directly and are not part of the product patch series.

## R-MAIN-202: CI pull request checks and branch artifacts (#19)

- Acceptance: #19 reproduced in triage and fixed with regression tests; `./apply.sh main verify` replays without differing paths.
- Status: patch 213. Note: managed files (pipeline/, docs/, root apply.sh) are committed directly and are not part of the product patch series.

## R-MAIN-203: keep imported desktop processes absent from discovery (#11)

- Acceptance: #11 reproduced in triage and fixed with regression tests; `./apply.sh main verify` replays without differing paths.
- Status: patch 214. Note: managed files (pipeline/, docs/, root apply.sh) are committed directly and are not part of the product patch series.

## R-MAIN-204: allow verified upgrades without a registered Helper (#10)

- Acceptance: #10 reproduced in triage and fixed with regression tests; `./apply.sh main verify` replays without differing paths.
- Status: patch 215. Note: managed files (pipeline/, docs/, root apply.sh) are committed directly and are not part of the product patch series.

## R-MAIN-205: preserve subscription status and redact gateway diagnostics (#17)

- Acceptance: #17 reproduced in triage and fixed with regression tests; `./apply.sh main verify` replays without differing paths.
- Status: patch 216. Note: managed files (pipeline/, docs/, root apply.sh) are committed directly and are not part of the product patch series.

## R-MAIN-217: Windows TUN under an inbound TCP firewall block (gVisor Mixed fallback)

- Acceptance: with an inbound TCP block on the core EXE, Mixed selects gVisor (server.go); no firewall rules are modified. Verified on savedesktop (matrix B/E).
- Status: patch 217.

## R-MAIN-207: guard forwarding TUN egress with expiring route leases and Helper-bound egress

- Acceptance: Windows TUN works with an ICS/forwarding uplink: expiring route leases pinned to uplink + Helper-bound egress, restored on stop; UI dialog with temporary routes / disable sharing / cancel and separate 'do not ask again' checkbox (localized, widget tests). Verified on savedesktop scenarios A (routes), A (ICS disabled) and E.
- Status: patch 218.

## R-MAIN-208: Windows dialog for forwarding uplink — temporary routes, disable sharing or cancel

- Acceptance: Windows TUN works with an ICS/forwarding uplink: expiring route leases pinned to uplink + Helper-bound egress, restored on stop; UI dialog with temporary routes / disable sharing / cancel and separate 'do not ask again' checkbox (localized, widget tests). Verified on savedesktop scenarios A (routes), A (ICS disabled) and E.
- Status: patch 219.
