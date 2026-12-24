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
- Requirement: long-press AUTO opens a dropdown list of excluded countries, initially Russia and China; match flag and bounded multilingual country names. Exclude from initial automatic fallback and periodic/manual all-node winner without blocking explicit manual server choice. Do not edit the subscription's own Mihomo URLTest membership or Xray reserve route: those are panel-owned and may choose an excluded country independently of Portal's AUTO. Lightning long-press remains its own period control.
- Acceptance: aliases, persistence, fresh profile, all-excluded set and every Portal-owned AUTO selection path have tests; UI long-press is exercised on installed devices.
- Status: commit `a6da86c2` and registered patch 71, Dart classifier/winner/menu tests pass; device proof pending.

## R-095-004: Reproducible all-platform release and energy comparison

- Source: owner order, 24 Dec; autonomous publication authorized after thorough checks while owner sleeps.
- Requirement: freeze every product edit in the main patch registry, prove 1:1 replay, build Android/macOS on Mac and Windows/Linux on their native savedesktop/WSL hosts, return artifacts to the approved integration workspace, verify installed Portal on M1 Pro/Motorola/Samsung/Windows, then publish only verified platform artifacts. Incy, Happ and FlClashX each run a sequential two-hour UI-connect/Home window using the same subscription, with VPN/traffic, PID-filtered logcat, all-process CPU and thermal samples.
- Acceptance: complete artifact manifests/hashes and installation receipts, working tunnel/notification/AUTO on named hosts, measured comparison with min/median/max and tails; any unverified named platform blocks the full release rather than being represented as green.
- Status: pending.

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

## Boundaries

- Earlier R-MAIN-016 through R-MAIN-018 and the frozen 0.7.84 requirements remain in force unless the 24 Dec owner instruction explicitly superseded a gate. For 0.7.95 the owner authorized autonomous release only after the specified checks.
- No Vivo operations, unrelated UI redesign, profile stripping, or relaxation of real-node checks. Never alter the reserve mechanism in the subscription.
- Device proof is required; source tests alone are not acceptance.
