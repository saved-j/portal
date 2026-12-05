# Known limitations and deferred work

The owner-designated stable-beta baseline is the published v0.7.84 release.
Publication/acceptance does not erase the following reported observations. This
maintenance pass reorganizes sources and documentation; it implements no fixes.

## Reported observations requiring focused reproduction

- Windows Portal Network TUN failed on savedesktop in prior tests even though the
  adapter came up. Hyper-V/WFP and startup-order explanations remain hypotheses;
  do not claim a proven root cause or generalize one host to every Windows machine.
- Intel macOS: OldBookPro could not create a Metal device. A separate iMac hang
  report showed waits in the Metal compilation path. Neither observation proves
  an Impeller deadlock or establishes a blanket unsupported year range for Intel Macs.
- GUI import of the supplied subscription was reported incorrect; deep-link import
  succeeded. Successful decoding does not prove the entire GUI import path works.
- Follow-up rebuilds are documented in `REBUILD_VERIFICATION.md`. Windows needs
  the declared three-file Go overlay; desktop Xray source has been recovered and
  reproduced exactly for Windows. Full package byte equality remains false.
- The published Intel DMG is missing desktop Xray and has a dangling `.DS_Store`
  asset-manifest entry. Neither issue was silently fixed in the stable release.

## Previously recorded proposals — not implemented by this cleanup

The historical backlog records a selectable TCP-versus-tunneled measurement method
and desktop running-application access control. Preserve those proposals and their
edge cases, but reconcile them with later owner decisions before implementation.
They are not automatic changes to the release's measurement or routing contract.

[Original backlog](../pipeline/archive/pre-consolidation-0.7.84/documents/docs/BACKLOG.md)

The previously proposed fixed filter strip, floating Play/Stop and design changes
remain deferred. No Flutter/Tauri migration, core swap, new iOS target, network
experiment or device installation is part of source consolidation.

## Acceptance terminology

- **Source-replayed**: patches reconstruct the pinned source tree exactly.
- **Built**: a named artifact was produced by an executed build command.
- **Device-verified**: a named scenario passed on a named OS/device and artifact.
- **Published**: the artifact exists in the GitHub release with a verified digest.

Do not substitute any one of these for the others.
