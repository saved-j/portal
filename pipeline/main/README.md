# Main build-system overlay

The frozen `pipeline/0.7.84` series remains immutable release-source history.
This directory registers the subsequent owner-approved packaging correction:

1. `01-xray-packaging.patch` — require desktop Xray, validate its OS format and
   architecture, and select ARM/Intel defaults correctly. Explicit invalid input
   cannot silently fall back. Runtime/UI/engine code is unchanged.
2. `02-private-build-workspaces.patch` — ignore private local inputs, archives and
   generated release workspaces in every clone, not just this workstation.

The patch includes behavioral packaging tests. Parent verification: 58 tests
passed across `test/setup_xray_packaging_test.dart` and `test/setup_test.dart`;
Dart analysis passed. The additional wrong-OS test was observed failing before
its guard was implemented, then passed in the combined suite.

Run `./apply.sh main verify` to verify pristine FlClashX -> frozen release ->
this overlay against the product tree of HEAD, and reverse the overlay exactly.
Run `./apply.sh 0.7.84 verify` for the historical release-source-only gate.
`pipeline/CURRENT` continues to identify the owner-designated stable baseline;
`main` adds the explicitly registered build-system overlay, not a new UI release.

The executable release driver is `pipeline/release/build_release.py`. It is
versioned directly in Git alongside its tests because pipeline management files
are intentionally outside the self-referential product patch series. Windows
also requires the separately checksummed runtime overlay in
`pipeline/0.7.84/overlays/windows-stage.patch`, applied only to an isolated build
copy by the release driver.

Source replay, successful packaging, byte-identical artifacts and device
acceptance are different gates. None implies the others.
