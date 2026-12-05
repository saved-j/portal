# Portal overnight 2026-11-30 — supervisor live status

> Maintained by supervisor task t_796122ae (default profile). Living document.
> Board: tenant `portal`, DB `/Users/saved/.hermes/kanban.db`. Last update: 2026-11-30 ~08:00 CST.

## Terminal state (graph reached)

Final verdict `t_2b582cb1` completed: **NO-GO (partial)** for `portal-0.7.84+2026113002-final`.

- All five install targets independently verified at **0.7.84** from one frozen source (tree `a1750fe7`, source sha256 `d229ed18…`, re-hashed MATCH this run; APK/DMG also re-hashed MATCH).
- Full Flutter gate **green** (`+5877 ~3`, 0 failed). Go/JVM/dart gates green.
- Deciding owner gate **UNMET**: shade latency sync (Test button → changed number) — code missing write-back (root cause `t_2b268e6d`), unverified on device (Vivo 0.7.83 locked; Motorola locked after screen-off test).
- Android install task `t_e11d0920` remains **capability-blocked** (device locked; parent forbade re-decomposition). No task force-greened; no dependency bypassed.
- Constraints respected: no GitHub publish, no WeChat delivery claimed (`ret=-2`), Trash-only, frozen source + canonical `~/.work/portal` untouched, M4 tunnel never started.

## Final report

Durable supervisor final report (exact artifacts + unpassed gates):

- Canonical: `/Users/saved/.work/portal/pipeline/overnight-20261130/FINAL-REPORT.md`
- Evidence copy: `/Volumes/SaveDaVinci/@Projects/2026_11_29 Portal 0.7.83/pipeline/overnight-20261130/receipts/SUPERVISOR-FINAL-REPORT.md`
- Final verdict (authoritative evidence): `…/pipeline/overnight-20261130/receipts/FINAL-VERDICT.md`

## Unpassed gates (owner action)

1. Android shade "Test → changed number" (deciding gate) — owner unlock Vivo/Motorola for UI tap, or approve separate ping fix (`t_2b268e6d`).
2. M1 Pro setuid TUN core install — owner admin credential.
3. Windows/WSL tunnel not run — owner subscription import + connect.
4. Windows packaging overlays — normalize patch headers to root-relative before public release.
5. Linux package-id divergence `com.follow.clashx`/`flclashx` vs `io.portal.xfc` — owner decision.

Owner sign-off question relayed by final-verdict t_2b582cb1. Supervisor role complete; no restart loop, no new graph.
