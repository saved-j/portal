# Portal 0.7.78 cross-platform repair (0.7.77 remains frozen)

## Scope and source identity

- Frozen patch base: `446af127`.
- Apply `patches/*.patch` in filename order, **all together**, before building.
- Patches 01–14 retain the existing reviewed series. Patch 15 reverses the unsuccessful standard-dashboard change (13). Patch 17 fixes the actual `HeroDashboard` instead.
- Patches 15–49 were authored without agent delegation or Codex CLI. Patch 50 (link-only Xray) and patch 51 (WireGuard/AmneziaWG import) were authored by Codex CLI (gpt-6-sol) and reviewed, refactored and tested by Elara; patches 52–53 are Elara's.
- After a declined `git reset --hard` on the old disposable worktree, a NEW clean verification worktree was created with Mark's explicit approval. The declined worktree was not reset, cleaned, renamed or deleted. Patches 01–65 have been applied to the new base; the product comparison excludes only `pipeline/` metadata.
- The included `verify_series.py <clean-worktree>` compares against the real staged index and does not cover un-staged changes. Patches 01–65 were applied with `git apply --index` in the approved NEW worktree. Product source comparison uses a separate scratch index so the real source index remains untouched.
- Fresh replay of patches 01–64 from base `446af127` in `/Users/saved/.hermes/cache/scratch/portal-078-fresh-audit-62` produced index tree `ef91403275af2994c3667af41dc3800e020679e0`: 2,117 product paths, 0 differences against source snapshot `3478c711593ada928412cbb40f444f4b230d477e`. Patch 65 then applied incrementally to that fresh replay; new index tree `bee0af363a5c2d4a5194c10b07c90c054f00c25f`, 2,117 product paths, 0 differences against source snapshot `4e0d9075800caa3d1cc9a9e4b87edd371e5f0fe9`. Fresh 01–65 replay and release/device proof remain open. The checkout’s `android/gradlew.bat` has a Git EOL attribute mismatch even though its raw blob matched base; it was marked assume-unchanged only in the verification worktree, and no patch touches that path.

- Windows x64 build from patch-64 source tree succeeded on savedesktop with `PORTAL_VERSION_NAME=0.7.78`, Go/Rust/VS available and the Rust targets narrowed only in a separate build copy (original backed up). Portable ZIP SHA-256 `fd7f323596198448ec79c220b3a4e425c225f1fc9f007b235ca2dce8edce0fe1`; Inno setup EXE SHA-256 `d4138296a6d9f470e84393503a4a15a6f359d905a11a96f1fbd903310801d57a`. `Portal.exe` reports ProductVersion 0.7.78; no installation or GUI/TUN proof; these artifacts PRECEDE patch 65 and must be rebuilt before a patch-65 install. Existing registered 0.7.77 in `C:\Program Files\PortalDuo` is preserved.

## Changes

15. Revert the wrong single-column standard-dashboard patch.
16. Publish actual Xray inlet readiness/exit events so the system-proxy provider observes startup, stop and port replacement; keep this desktop-specific.
17. Use bounded sibling scroll views on the wide hero: scrolling servers no longer moves connection controls. Preserve the narrow layout.
18. Give animated server rows a Material ancestor for ink painting and debug validation.
19. Reuse existing desktop navigation destinations instead of pushing duplicate routes from dashboard shortcuts.
20. Compute speed using elapsed monotonic time, reject stale samples from a previous port, and keep Android out of the desktop-stats branch.
21. Preserve a selected balancer's routing document. Use Xray's native loopback outbound for its delay probe instead of timing only its first proxy. Resolve bundled geodata for probes.
22. Resolve bundled geodata for actual child startup and exercise the real subscription in an opt-in integration test.
23. Unify back handling: Escape and the visible/gesture back both walk dialogs, nested pages and root destinations before returning to the dashboard; on the desktop dashboard the window hides instead of exiting the process. Root destinations get a visible back action.
24. Route every dashboard shortcut to its existing navigation destination instead of pushing a duplicate route (portal network label, filter-hold, mode label, settings, access, connections, profiles).
25. Remove the dashboard's two-column split: connection controls stay fixed while the server list and its filter strip scroll below them, all taking the full window width.
26. In the wide layout pin the horizontal filter tiles above the vertical server list, leaving only server rows vertically scrollable. Narrow layout remains independent.
27. Forward the existing stable HWID and device headers through both Go-core subscription fetches and the X-Ray/resolver probes; preserve format-specific User-Agent. Do not change existing device IDs or register a new identity.
28. Parse saved Mihomo and X-Ray formats, reject fake `App not supported` nodes, and show two labelled rows with tappable info. This initial check was deliberately shallow; patch 30 supersedes its wording and preflight semantics.
29. Remove the narrow dashboard's 520-point container cap; keep phone scrolling and wide pinned-control behavior, while filling the available content width across the 687/688 breakpoint.
30. Preflight actual saved structures rather than file size or one endpoint; distinguish missing, unsupported links, provider placeholders and Mihomo nodes without routing rules. Display saved counts and date/time, mark a core-rejected revision red and a core-accepted revision green. Runtime evidence is keyed by profile ID, format and saved revision; safe mode does not claim an actual core start.
31. Move stale macOS packaging inputs, outputs and staging to Finder Trash instead of permanently deleting them; check the helper with a real Trash fixture. Windows/Linux packaging cleanup still needs its own audit.
32. Set Android `PATCH` to 178 for 0.7.78 and preserve four local 0.7.77 APK copies under `dist/archive/v0.7.77-local/` before the next build.
33. Preserve `docs/BACKLOG.md` as its own patch so the future requirements belong to the reproducible product tree instead of being an unowned file.
34. Stamp the Windows executable resource version with `--build-name` equal to `APP_VERSION`; the old pubspec base version is not the 0.7.78 release name.
35. Correct the second displayed tutorial step in seven locales: tapping enables a filter, holding disables it; fix the disabled-filter hint and misleading double-tap caption, and bump the tutorial version to 55.
36. Fit both labelled subscription-format rows inside Flutter `ListTile`'s 56 dp trailing-height limit; shrink the two info-button rows instead of hiding X-Ray. The pre-fix phone-width widget test overflowed by 40 px.
37. Add the owner's TV/gesture introduction to the second displayed tutorial step in all seven locales, with the tap-on/hold-off mapping explicit; bump its version from 55 to 56. This text does not implement TV remote focus.
38. Keep the Android notification uptime ticker running when the Flutter UI is hidden, while leaving hidden traffic polling disabled. No change to other platforms' ticker policy or to the installed release artifacts yet.
39. Expose the manual tutorial entry on desktops and admit desktop calls into its shared overlay. Keep auto-start mobile-only and exclude TV from both Settings and the overlay; make the synthetic geometry rig exercise each desktop step instead of silently skipping it.
40. Use click-only desktop tile controls: first click focuses the filter, subsequent clicks toggle its bypass route and persisted server pick; clicks on another filter first change focus. Disable desktop long-press/double-tap recognizers so rapid repeated clicks are not swallowed. Keep mobile gestures unchanged.
41. Let TV remote Select reach the dashboard's connect, mode and filter controls; source/widget checks do not prove full remote traversal on TV.
42. Forget the previous subscription's held mode-control and list groups when the active profile changes. This removes one proven stale-row path; selecting independent mode slots remains open.
43. Let non-TV Android Back follow the same root navigation handler as desktop Escape rather than requesting app close, and remove the duplicate inner PopScope so one Back event cannot execute twice. Keep the TV dashboard's minimize-without-exit behavior.
44. Persist separate Network and Simple subscription IDs plus Simple format through generated Config JSON, provider composition, write and backup overrides. Indicator choice and mode handoff require later patches.
45. Select each compatible subscription into only its own persisted slot without changing the active profile; on deletion, clear both matching slots, stop the active portal before removing its selected document and never silently switch to the first unrelated profile.
46. On mode change, activate that mode's chosen profile; refuse absent or deleted slots instead of reusing another mode's subscription. The content-format preflight and UI mapping still require their own tests and patches.
47. On the subscriptions list, render only saved, usable Mihomo/X-Ray formats, use neutral-gray presence dots with a ring for the mode's selected source, and make each indicator assign only its corresponding slot. A source/widget test covers choosing X-Ray on B while A's Network server is still visible, then entering Simple mode and showing only B's server.
48. Check each mode against its selected subscription's own saved format before offering the selector, so Network A without X-Ray does not block a valid Simple B and X-Ray-only B does not borrow an old Network document.
49. Stop the URL subscription card from reassigning the active core on tap; selection now goes through the presence-only format indicator.
50. Convert a base64 VLESS/XHTTP link-list subscription into runnable Xray outbounds, preserving path/mode/extra/xmux/TLS/reality, while keeping full-JSON and Mihomo-YAML paths intact.
51. Import a WireGuard/AmneziaWG client config (file or pasted text) into a Prizrak `wireguard` outbound, exposing WireGuard/AmneziaWG as a Simple-portal format and gating the card behind its format indicator.
52. Correct the config-test expectations for defaults that changed when a fresh install began opening in the simple portal (mode → global, autoCheckUpdate → true); test-only.
53. Keep the work screen visible when legacy selection is cleared but a subscription remains; display falls back without changing the core's selected profile. Candidate only: source/test tree mismatch is still open.
54. Refuse duplicate subscription URLs before download; preserve the import form and display a localized warning. Batch/concurrent imports still need their own verification.
55. Gate tutorial stage 5 after 3 portal interactions and auto-close at 7; gate stage 7 OK on a server-delay hold. Candidate until Android overlay and completed test-event behavior are verified.
56. After deleting an active subscription, select only the surviving compatible slot and its mode; do not use the first unrelated subscription.
57. Reconcile the saved mode only after database profiles load; choose a compatible surviving slot on boot, never the first unrelated subscription.
58. Remove the obsolete FLClashX profile checkmark and card highlight; the independent format indicators remain the visible selection controls.
59. Restore quick desktop double-tap to cycle the existing tile appearance, while separated clicks retain focus/toggle behavior.
60. Require a selected usable subscription for each mode; missing Network selection shows a localized RU/EN hint about split-tunnel subscriptions, not a generic download error.
61. Migrate old single-selection installations by inspecting saved documents and populating only genuinely usable mode slots before startup.
62. Synchronize generated tutorial localization output with the existing ARB source.
63. Align Portals-screen power with the visible DIRECT state even before a local bypass has been recorded; tap restores the server, next tap bypasses again.
64. On TV, wrap tiles without scrolling; make existing period, individual delay test, appearance cycle and filter actions reachable by D-pad/Select through focusable buttons. No new ping subsystem.
65. Wait for an actual completed row delay measurement before unlocking stage 7 OK; a failed core start does not unlock it.

## Verified evidence

- `16-reactive-port-red.log` / `16-reactive-port-green.log`: a real Xray child previously left `proxyState.isStart` false after becoming ready; the repaired provider enables it and disables it after stop.
- `17-scroll-red.log` / `17-scroll-green.log`: scrolling 45 rows previously moved controls from y=276 to y=-124. The repaired controls stay fixed while the server list moves.
- `19-navigation-red.log` / `19-navigation-green.log`: the settings shortcut now selects `PageLabel.tools`, without pushing a duplicate Tools route.
- `20-traffic-red.log` / `20-traffic-green.log`: a real 64 KiB transfer reaches the tray provider as bytes/second, not bytes/poll; accumulated totals remain bytes.
- `21-balancer-red.log` / `21-balancer-green.log`: auto selection retains its balancer; the probe enters the routing policy through native loopback.
- `22-live-green.log`: five tests passed, including the real subscription. Auto probe returned 1524 ms; the auto route returned HTTP 204 with a positive byte counter.
- `23-back-red.log` / `23-back-green.log`: Escape from a non-dashboard page returned to the dashboard without exiting; from the dashboard it hid the window and never called forceExit.
- `24-navigation-red.log` / `24-navigation-green.log`: the portal network label now selects `PageLabel.proxies` without pushing a duplicate Proxies route.
- `25-layout-red.log` / `25-layout-green.log`: the server list sits below the mode switch at full width; scrolling it leaves the connection controls stationary.
- `series-verify-25.log`: all 25 patches apply; working and replayed product trees match (fingerprint `cf9a118712dfa548ed4f3a4efab228e9cad0bd14743d8e221be54b0d626e50dc`).
- `series-verify.log`: all 22 patches apply; working and replayed product trees match.
- Patch 29 widget test reproduced `width=640: expected list 608, actual 488`; after removing the cap it passed at window widths 450, 640, 687, 688 and 1000. The separate pinned-scroll test also passed.
- Patch 30 preflight tests initially accepted an unknown Mihomo protocol, a X-Ray node without a user ID and bare share links as runnable. They now reject those shapes. Actual M1 TMVPN cache: Mihomo 16 proxies without rules, X-Ray 17 JSON configs; live Mihomo includes rules. Actual local portal-connect cache: Mihomo 25 proxies and X-Ray 26 configs (including a Hysteria document). Both full local formats passed offline structural checks; no node credentials were added to the test source.
- Targeted core + subscription-dialog run: 15 passes. Targeted setup-action launch-verdict tests: 3 passes, including safe mode (no false core-start confirmation). `git apply --reverse --check` passed for patches 29 and 30 on this source tree. The full clean-base replay of 35 patches matched the working product tree (0 differences); build and device checks remain separate. Windows version RED→GREEN test: 1 pass; two existing Flutter build-args tests: 2 passes. Tutorial patch 35: RED text taught hold-to-enable; GREEN runtime localization test passed for seven languages. Dart analyzer found no errors in that targeted run; generated files still have pre-existing info-level findings.

- macOS 0.7.78 build: `evidence/macos-build-078.log` ended `BUILD_EXIT=0`; `.app` short/bundle versions 0.7.78; bundled Mihomo/X-Ray binaries present; ad-hoc signature verified; `hdiutil verify` accepted `dist/Portal-macos-arm64.dmg` (SHA-256 `86b064590be413c03e6124b4a8edc48b81abe760b5e0855b6388cf052fb7be84`). Installation and UI verification on M1 Pro remain separate.
- The pre-35 macOS bundle was installed on M1 Pro; the old 0.7.77 app was moved to `/Users/saved/.Trash/Portal-0.7.77-before-078.app`. Installed AOT SHA-256 matched the staged DMG: `a32556042504e8d437ba5d2c437fe9a85581d8c3b8a3a62e18741953975e9f60`. The Portal UI opened, both format rows were visible on desktop, and the live local proxy returned HTTP 204 through `127.0.0.1:7890`. This is not proof the phone indicator layout fits.
- The pre-35 arm64 release APK installed in place on Motorola and Vivo as `io.portal.xfc` / version `0.7.78` / code `2026117078`; both showed a dashboard. Its SHA-256 is `95ba39cb9af6833b9e69e02cbd52a5e3012e6ed7dada132da872fb2977dc873a`. The separate 32-bit and x86_64 APKs did not contain `libxray.so`, nor did their previous local 0.7.77 copies; they are not approved as complete releases.
- First Windows build from the verified snapshot failed after ~250 s with `Target build_hooks failed: Building native assets failed`; no portable zip or verified executable was produced. A retry needs a new log and exact-head artifact checks; do not infer success from the SSH exit code.
- Patch 36: the RED ListTile widget test at 411 logical px threw `A RenderFlex overflowed by 40 pixels on the bottom`; after compacting the info-button slots, it passed at 411 and 458 logical px. The combined subscription/format suite passed 16 tests; Dart analysis of those two files had no issues. Phone screenshots still show the pre-36 build and need a rebuilt artifact before any live success claim.
- Patch 37: the RED introduction test showed the old Russian sentence; after changing the ARB and generated text in all seven locales and bumping `tutorialVersion` to 56, both targeted tour-copy tests passed. The former stage-4 editor top-scroll and lower hint were already present in source (`ReorderableListView` top clearance; `_FilterHint` aligned at 0.72 with centered OK); device behavior remains unverified and no duplicate implementation patch was made.
- Patch 38: RED `Android notification uptime advances while hidden without polling traffic` saw unchanged notification `SharedState.stats` while `latency` was empty. GREEN run-time ticker group 4/4, analyzer on changed Dart files found no issues, `git diff --check` passed. The entire `setup_action_test.dart` file still returned 51 passed and 50 failed; this run has no matching baseline comparison, so it is not a clean regression result. Actual Android notification and pending-ping behavior need a new release build and on-device check.
- Patch 39: RED desktop Settings entry test found 0 `Tutorial` items; after the two platform gates changed, the Settings→dashboard→overlay widget test passed without an automatic launch. The formerly vacuous geometry test now renders seven desktop steps at phone and wide viewport sizes across 1×/2×/3× text scales: six widget tests passed after repairing the fixture's localization, availability and target keys. Targeted analysis has three info-level findings in existing source lines; no analysis errors. The Settings path and focus remain unverified in a release build on M1 Pro/Windows/Linux.
- Patch 40: RED desktop widget test focused a tile on its first click but the second click left its bypass buffer empty. GREEN test checked focus, DIRECT route and saved selection after click two, restored server on click three, subsequent off click and first/second clicks on another tile. Targeted Dart analysis had only six existing info-level findings. Mobile tap/hold code remains unchanged; no new desktop tutorial text was drafted or approved, and live desktop routing is still unverified.
- Patch 42: RED `profile_switch_rows_test.dart` logged the old engine row as `source=held` after changing to a profile with no Mihomo document; its mode-control test retained the old group as a spinner. GREEN both reported `source=none rows=0` (2/2). Applied to the approved replay index: 2,110 product entries, 0 differences. Selecting persisted mode slots and release UI checks remain open.
- Patch 43: RED non-TV root Back requested `handleClose(true)`; actual desktop HomePage executed hide twice on a single system Back. GREEN `home_back_test.dart` 5/5, `portal_back_test.dart` 3/3 and guarded nested-page case 1/1. `dart analyze` on two touched Dart files found one pre-existing info-level `prefer_const_constructors` at `lib/pages/home.dart:61`, no errors. Android release-APK gesture is not yet tested.
- Patch 44: RED Config JSON and `writeConfig` both dropped independent slot IDs; GREEN target model round-trip and `config_test.dart` 24/24, targeted analyzer no issues. Only `config.freezed.dart` and `config.g.dart` changed among generated files. Filtered build_runner unexpectedly removed 19 *other* generated files; they were copied back byte-for-byte from the approved replay, with no deletion by this worker and no surviving edits to those files. The change is persistence plumbing, not evidence that indicators or mode switching work.
- Patch 45: RED test compilation showed missing `selectSimple`, `selectNetwork` and `forgetProfile` methods; GREEN per-slot changes leave active `currentProfileId` untouched, and deletion clears only matching slots. A separate RED deletion test found the selected Network profile's slot retained after removal; GREEN stops the active portal before deleting, leaves the other profile unselected, preserves its Simple slot. `config_test.dart` 28/28 and isolated deletion 1/1; the fake test action never deletes a physical profile file. Targeted Dart analyzer found no issues.
- Patch 46: RED `portal_mode_slots_test.dart` kept the old profile on mode switch, accepted an empty opposing slot and a missing selected profile; GREEN 6/6 verifies both directions and refuses invalid choices. `dart analyze` on the change has no issues. This proves ID selection only, not actual content availability or tunnel handoff.
- Patch 47: RED X-Ray-only widget still rendered Mihomo; GREEN 5/5 indicator tests and 3/3 profile-row tests. The combined test selected B's X-Ray indicator while A's Network list was visible, then changed mode and rendered only B's synthetic X-Ray server (`source=childcache`). No real subscription file, native core or device connection was exercised. Targeted analyzer found no issues.
- Patch 48: RED target health provider was absent; GREEN 3/3 tests proved independent saved formats and no phantom Network when Simple-only. The actual synthetic saved-file fixture put A YAML and B X-Ray JSON under the managed scratch and tested health of both. No native tunnel was started.
- Patch 49: RED the subscription card tap still reassigned the active profile; GREEN the URL card is inert and the X-Ray indicator alone sets the Simple slot. Selected-format card widget test passed; analyzer clean.
- Patch 50 (Codex gpt-6-sol, Elara-verified): RED link-only VLESS list yielded no servers; GREEN 25/25 across xray_subscription + subscription_health. Conversion covers VLESS with XHTTP/ws/grpc/httpupgrade/splithttp and TLS/reality; other link protocols remain out of scope. No real subscription was fetched or connected.

## Explicit limitations and observations

- The real subscription declares `fallbackTag: direct`. The observed initial auto-route request used that declared direct fallback. This policy was preserved, not silently replaced; HTTP 204 alone does not prove a remote proxy was selected by the balancer.
- `combined-first.log`: 15 passes, 23 failures. `baseline-tests.log`, run against clean source base 446af127: 11 passes, the same 23 failing test names. These existing UI tests are not reported as green.
- `core-regression.log`: expanded core/setup run reached 273 passes, 1 skip and 44 reported failures before the overall 180-second timeout. Baseline comparison for that larger suite is not complete. This is not a clean full-suite result.
- `analyze-full.log`: no analyzer errors; warnings and informational findings remain. Analyzer exit status is 2, not a clean pass.
- `22-lifecycle-red.log` is a diagnostic observation, not a reproduced lifecycle defect: the attempted isolated scenario passed before any lifecycle change. No additional lifecycle fix was inferred from it.
- Installed-app visual and system-proxy verification is recorded separately after the build. Unit tests and the packaged child binary are not substitutes for that check.

## References consulted

- Local upstream FlClashX source and history (`upstream/main`), especially dashboard layout, traffic updates and runtime ticker.
- FlClash: https://github.com/chen08209/FlClash
- Flutter scroll constraints: https://api.flutter.dev/flutter/widgets/SingleChildScrollView-class.html
- Xray routing/balancers: https://github.com/XTLS/Xray-docs-next/blob/main/docs/en/config/routing.md
- Xray native loopback: https://github.com/XTLS/Xray-core/blob/main/proxy/loopback/loopback.go
- Xray mixed SOCKS/HTTP inlet: https://github.com/XTLS/Xray-core/blob/main/proxy/socks/server.go
- Existing Portal/Android measurement implementation: `pipeline/archive/1.03/lib/measure.go`.

## Reversal

Reverse dependent patches in reverse filename order on a matching source tree. Do not run a broad checkout/reset, overwrite local work, or change the installed app merely because a source patch reversed successfully. A source rollback requires a separately verified rebuild/install before it changes the user's running application.
