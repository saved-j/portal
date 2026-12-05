# Published release provenance

## Identity

The owner-designated stable beta is **Portal Duo 0.7.84**, GitHub tag `v0.7.84`,
release ID `463166947`. This maintenance pass preserves existing GitHub identifiers.

Pinned release commit: `daca3a1e3600ff8bdebcef1550a2d7bbd076ffba`.
Full source tree: `ccd73e62198bf909cd80fd65c1e2c27354b5f619`.
Pristine FlClashX base: `5b4d0669cd0105a7eb41078b17c36944bde7f044`.

[Release](https://github.com/saved-j/portal/releases/tag/v0.7.84) ·
[API snapshot](../pipeline/0.7.84/RELEASE_ASSETS.json)

## Published packages

These digests were read from the GitHub asset API, not inferred from filenames.
All packages and their checksum sidecars have state `uploaded` in the snapshot.

| Package | Bytes | SHA-256 |
|---|---:|---|
| `Portal.apk` | 78122039 | `sha256:f37bd280669709f0c3d0c44a0e9810a97a0327a128b7b4bc5e75223a2f007562` |
| `Portal_legacy.apk` | 78888229 | `sha256:04d4c6bb4de691711aa58d0b32730408fc5810b68d32dbe38942f0d115764923` |
| `Portal_Mac_ARM.dmg` | 73748330 | `sha256:2356c01632dbe3c787edefdb2094aa53c72f3f75f46e0a737ff12ca686ca2046` |
| `Portal_Mac_X86.dmg` | 79281228 | `sha256:c1c3d6a6b8ba928315cf001ad64dec71f2a02837a0a772c3a17c71979abad17d` |
| `Portal_universal.apk` | 190938644 | `sha256:a44ad1239ede95078d5f163912309bf7d8df1cbe6effcd3894fe181d608ceeca` |
| `Portal_Win_x64.exe` | 55630818 | `sha256:f6bc3cedb899147c046faaa82e502e21a23551efbb0efca0e4cc960c1179fb6d` |
| `Portal_Win_x64.zip` | 80125242 | `sha256:e83162f4a55aabc714a8b191470545b2993bae2391fbf147ecc510e3fc265a10` |
| `Portal_x86-64.apk` | 81802102 | `sha256:d6f9b68a784150f40edce0a275d844e3fb77c2d5c56fd16813c5cb728d42eaa6` |

Linux has source/build support but no package in this release's asset list. iOS is
not published. GitHub's `prerelease` flag is false; the owner's stable-beta label
is a product designation, not a request to change that flag.

## Follow-up rebuild audit

See [REBUILD_VERIFICATION.md](REBUILD_VERIFICATION.md) for the subsequent real builds
and independently checked payload differences. The original Intel DMG omitted
desktop Xray. The owner-approved correction is now published under the canonical
name, with a new checksum; the original remains as `Portal_Mac_X86_without-xray_archived.dmg`.
See [the updated asset inventory](../pipeline/0.7.84/evidence/release-after-intel-xray-fix.json)
and [mounted-package verification](../pipeline/0.7.84/evidence/intel-xray-fix-verification.json).
Xray executed successfully under Rosetta, including a real loopback HTTP measurement;
this is not a full GUI acceptance test on physical Intel hardware. The historical
source-provenance questions below describe the initial cleanup boundary.

## Source and binary evidence are separate

The new series exactly reconstructs the product portion of the **published tag**.
That proves source organization, not bit-reproducible installers or source parity
for packages uploaded later under the same tag. Windows and Intel macOS were built
later from a staged working tree with local changes according to prior build reports.
Do not assert that the tag contains those overlays, or promote every dirty local
file as shipped, without reconciling their exact build receipts and native inputs.

The initial audit preserved the following developer trees without resets or staging
(they were subsequently moved intact into the private local archive):

- `/Users/saved/.work/portal`
- `/Users/saved/portal-r4-stage-20261130T0744/portal`

The maintenance work was performed in `/Users/saved/.work/portal-maintenance`;
that path is historical, not a second source baseline. The consolidated main
checkout is the development source.
Local-only historical series are copied into the archive and checksum-verified;
they are not part of the published-source replay. Later platform source overlays
remain a separately tracked provenance question, not a reason to replace packages.

### Local source audit

[LOCAL_SOURCE_AUDIT.json](../pipeline/0.7.84/LOCAL_SOURCE_AUDIT.json) compares every
published product path against both local working trees by raw Git blob bytes.
The stage has all 3,509 product paths: three Go source differences and one
`android/gradlew.bat` LF/CRLF checkout conversion. The three Go changes are retained
as a [non-active overlay](../pipeline/0.7.84/overlays/README.md), with successful
forward replay and exact comparison against those stage files. File timestamps
alone are not treated as proof of a binary's source.

The older developer tree is not the release baseline: the audit found 1,402 missing
release paths and 261 different raw blobs. Those differences and its untracked
work remain untouched. Large `working/` integration trees were not copied or retired
as part of patch-series archiving; they may contain unique build inputs.

## Test observations, not blanket compatibility claims

Android and macOS ARM packages had previous device checks. Windows TUN remained
problematic on the savedesktop test host; publication was authorized for wider testing.
Intel packages passed structural checks, but OldBookPro could not create a Metal
device; a second tester supplied an iMac hang report involving Metal compilation.
Neither result proves a universal Intel failure, a specific deadlock, or a safe
compatibility cutoff by model year. A different UI toolkit is not a proven fix.

macOS packages were ad-hoc signed, not Developer ID notarized. Windows packages
must not be described as Authenticode signed without inspecting their signatures.

No application builds, device installations, runtime tests or release mutations
were performed by the consolidation gate. See `VERIFICATION.json` for what ran.
