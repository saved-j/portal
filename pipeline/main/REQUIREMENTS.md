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
- Status: original version commit `1865f1bf`, patch 83, produced an Android 312 candidate rejected by the versionCode suffix guard (`812 != 312`). Corrected build commit `9c9a022a`, patch 84, uses `0.7.98+2026122003` and driver patch 313; final packaging pending.
