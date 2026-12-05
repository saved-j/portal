# Source-maintenance publication check

- Branch: `maintenance/consolidate-0.7.84`; baseline release/tag remains unchanged.
- Group replay: 15 patches, 1,900 changed paths, 3,509 product paths, zero differences.
- Reverse replay restored the exact pristine upstream tree.
- Validator regression suite: eight passing tests; shell syntax and diff whitespace passed.
- New publication candidates were scanned for private-key headers, GitHub/Telegram
  tokens, subscription URLs and literal password assignments. Matches were reviewed:
  vendored upstream configuration/test fixtures and existing URL-redaction tests.
  This is a targeted heuristic review, not a claim of exhaustive secret detection.
- No new file exceeds 50 MiB. Signing credentials and raw device/build logs are not added.
- Archive: 151 checksum-verified local copies; 114 included, 37 local-only raw logs/Finder metadata.
- Application source was not edited. Build and binary-equivalence gates are pending;
  source replay alone does not establish them. Later Windows source changes are
  preserved as a non-active overlay, not silently merged into the release baseline.
