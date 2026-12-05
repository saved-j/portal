# Patch register

Each patch owns disjoint whole paths. These are final-state module groups,
not independently buildable features. Apply the complete ordered series.
Cross-cutting actions/models stay together in state-control; Dart tests stay in tests.
The registry lists every owned path. Native tests remain next to their native source.

| Group | Purpose | Changed paths | Bytes |
|---|---|---:|---:|
| `10-vendored-engines.patch` | Pinned vendored engine and TUN sources | 1304 | 8081901 |
| `11-go-integration.patch` | Go coordinator, native bridges and their tests | 20 | 92959 |
| `20-android.patch` | Android runtime, VPN service, notification and packaging | 100 | 1916543 |
| `21-desktop-services.patch` | Desktop helper services and Dart IPC transport | 5 | 21149 |
| `22-desktop-platforms.patch` | macOS, Windows and Linux platform integration | 21 | 2137683 |
| `30-profiles-subscriptions.patch` | Profile documents, subscriptions, refresh and rollback | 22 | 268377 |
| `31-state-control.patch` | Application state, actions, models and lifecycle | 63 | 639647 |
| `32-measurements.patch` | Measurement policy, histories and X-ray measurements | 6 | 29466 |
| `40-dashboard.patch` | Dashboard controls and presentation | 10 | 271181 |
| `41-tutorial.patch` | Tutorial screens and interaction | 2 | 61366 |
| `42-interface.patch` | Remaining shared screens, widgets and UI primitives | 42 | 109395 |
| `50-localization.patch` | ARB sources and generated localization catalogs | 15 | 704727 |
| `51-assets-branding.patch` | Bundled assets, geodata, shaders and icon tooling | 40 | 13457060 |
| `60-tests.patch` | Cross-cutting Dart regression tests and fixtures | 233 | 3833855 |
| `70-build-support.patch` | Build scripts, plugins, dependency pins and repository support | 17 | 65625 |

Historical intermediate implementations are not reapplied. Their final result is
already represented by the pinned target. Source replay does not prove runtime health.
