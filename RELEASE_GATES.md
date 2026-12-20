# Release gates / remaining gaps

- [x] All 55 included Phase24C files matched against original uploaded source archive SHA-256 hashes.
- [x] The blocked local-path binary digest was sanitized to a hash-only provenance record.
- [x] FT51 40 processed JSON entries agree with combined CSV and plan; paired analysis can be recomputed from this bundle.
- [x] PAD1 per-run byte conservation holds for four pilot summaries; original full raw logs excluded.
- [ ] Author/collaborator manually reviews ALL files for identifying details and IP restrictions.
- [ ] Validate licenses/permissions for OpenAirInterface-derived source patches.
- [ ] Verify complete build recipe and source/binary provenance on the live workstation.
- [ ] Verify raw logs -> processed metrics chain independently on the workstation where raw logs exist.
- [ ] Consider archival reproducibility requirements for raw data (controlled access or separate dataset release).
- [ ] Finish supervisor-comment mapping, figure citations, manuscript methods and limitations.
- [ ] Resolve or explicitly disclose historical October/December H16 variability and timing confounders.
- [ ] Obtain authorization before public GitHub release.

**GitHub status:** No repository created, no commit/push performed. This package is deliberately review-only.

## Phase 24D checks

- [x] Historical FT51 scripts recovered and archive-digest verified (9/9).
- [x] Five omitted launcher scripts included as private-review reference material.
- [x] Local test-host address redacted from two script copies; digests of edited versions documented.
- [x] The local pinned OAI HEAD, the fixed-TBS executable digest and two patch-context checks were reported as matching.
- [ ] Capture and inspect the current five-file `git diff` safely before any reset.
- [x] Recover exact instrumented scheduler source SHA `659aaedb...` from private source-audit archive.
- [x] Verify fixed patch applies to that archived instrumented source.
- [ ] Complete deterministic source-to-binary build provenance; archived fixed binary alone is insufficient.
- [ ] Make a separately tested, portable experiment replay, with non-secret sample configuration and setup documentation.
- [ ] License review, coauthor/institutional clearance, manual security review, and independent raw-to-metrics validation.
