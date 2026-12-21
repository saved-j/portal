# Motorola build 291: rejected candidate

- Package readback: `0.7.86_291a-portal-duo`, versionCode `2026127291`, lastUpdateTime `2026-12-21 18:50:47`.
- APK SHA-256: `adbbacdcad9e7ea86cfdd3754d279522c119b34a5e742089e92e5a343631d141`; release certificate matched prior builds.
- Cold Quick Settings start reached Active/Mihomo, VPN service present, no Flutter/Dart threads. HTTPS smoke returned 204, curl exit 0.
- Without opening Activity, selected server changed in the notification. Manual Test displayed 525 ms; a later observation with no further Test tap displayed 448 ms. Native uptime advanced. These observations establish native notification changes on this device, not every route/measurement edge case.
- A 65-second cold-native window contained five notification enqueue events, not a 1 Hz pattern.
- Notification Stop completed Off. Opening Activity and attempting another run then stalled in Starting before service startup completed. UI showed Close portal while no VPN service existed. The subsequent HTTP 204 without a VPN is NOT counted as a tunnel test.
- Candidate rejected. Test process force-stopped; saved build 290 restored with `adb install -r -d` without data clearing. Package readback confirmed `0.7.86_290a-portal-duo`, versionCode `2026127290`, no VPN service.

## Follow-up

Review found native bridge lifecycle callbacks invoked while holding its monitor, opposite the state-machine-to-bridge subscription lock order. Parent regression `resetCallbacksDoNotHoldBridgeMonitor` failed (1 test, 1 assertion failure), then passed after moving callbacks outside that monitor; both native service/app test suites passed. Patch 29 records the correction. Device reproduction must be rerun on build 292; static lock analysis plus passing unit tests alone does not prove the observed startup failure resolved.

No publication. No thermal/battery recovery claim. Vivo untouched.
