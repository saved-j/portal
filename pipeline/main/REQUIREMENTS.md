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

## Boundaries

- No Vivo operations, public release, GitHub publication, unrelated UI redesign, profile stripping, or relaxation of real-node checks.
- Other selection/rollback findings require separate reproduction and approval; they are not bundled here.
- Local release build and Motorola install/test are approved. Device proof is required; source tests alone are not acceptance.
