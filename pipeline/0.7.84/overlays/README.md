# Preserved platform overlay — not active

`windows-stage.patch` captures exactly three current staged-worktree Go changes
relative to the published v0.7.84 source: two-phase Windows TUN startup, Windows
socket-family selection, and the TCP dialer's ParseNetwork call.

The source files at the stage HEAD were first checked byte-for-byte against the
release. The patch was then applied to a separate index of the release and its
three resulting blobs were compared with the live stage files. Both checks passed.
`REGISTRY.json` records paths, digest and evidence boundaries.

This patch is deliberately NOT in the active grouped-series manifest. Existing
binary build reports associate these changes with later Windows/Intel packaging,
but this source comparison does not prove which exact binary used which inputs.
Do not enable it for all platforms or call it a tested TUN fix. Nothing was applied
to the application source by this preservation operation.
