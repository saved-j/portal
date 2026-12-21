# Motorola runtime comparison before the fixes

Device: Motorola XT2071_4 (`ZY22BFXN4N`). Installed version: `0.7.86_285a-portal-duo`, code `2026127285`.

## Conditions

- A: cold process, Quick Settings tile starts Mihomo; MainActivity not opened.
- C: same PID and live VPN; open MainActivity, then Home without pressing the connect control.
- USB power connected. These are sequential idle diagnostics, not controlled battery-drain benchmarks. Automatic upstream selection can change.

## Observations

Both snapshots contain one Portal process, PID 18129, UID 10246. No separate Xray process appeared in this Mihomo comparison.

- A: 38 threads; RSS 257052 KiB (251.0 MiB).
- C: 94 threads; RSS 474580 KiB (463.5 MiB).
- Added: 56 threads at the immediate post-launch snapshot; RSS delta 212.4 MiB.
- Later warm snapshot: 79 threads, indicating that some startup workers expire.

Added named groups include 12 DartWorker, 6 flutter-worker, 8 tokio-rt-worker, 3 raster threads, Flutter IO workers, RenderThread/hwuiTask, Sqflite, Wi-Fi plugin and Binder workers. Android truncates names, and unnamed `io.portal.xfc` workers are not attributed to a library without stack evidence.

Source entry points: MainActivity.configureFlutterEngine adds the native plugins and attaches the FlutterEngine. lib/main.dart:40 unconditionally initializes RustLib before bootstrap and runApp. Rust bridge uses its generated default handler (plugins/rust_api/rust/src/frb_generated.rs:48). This explains the additional Flutter/Dart/Rust runtime presence; it does not prove those sleeping workers consume significant CPU.

## CPU and notification activity

Two-second process CPU samples (15 samples per condition, initial top sample excluded; 100% means one full CPU core):

- A: min 0%, median 1.5%, max 6%.
- C: min 1.5%, median 4.5%, max 71.5%.
- Notification enqueues in the respective approximately 30-second windows: A 0, C 27.

Earlier explicit 30-second notification-only control recorded A 0, C 30 with runtime generation=1 and fdEpoch=1 unchanged.

A later full thread-level 30-second sample (15 intervals):

- Render/raster/hwui aggregate: min/median/max 0/0/0%.
- DartWorker/flutter-worker aggregate: 0/0/0.5%.
- Tokio workers aggregate: 0/0/0%.
- Generic Thread-* aggregate: 0/1/29% (names alone do not establish exact function).
- All threads aggregate: 0.5/3.5/33%.

Conclusion: application launch creates additional resident runtimes and workers, but rendering and Tokio were idle in the observed background windows. The one-second notification loop is independently confirmed; strong heating must be assessed again after that loop is removed. Do not call thread count or RSS itself the thermal root cause.

## Evidence files

- `/Users/saved/.hermes/cache/scratch/portal-runtime-comparison.json`
- `/Users/saved/.hermes/cache/scratch/portal-runtime-warm-threads-full.txt`
- `/Users/saved/.hermes/cache/scratch/portal_runtime_compare.py`

Motorola VPN was stopped and the UI backgrounded after collection. Vivo was not used.
