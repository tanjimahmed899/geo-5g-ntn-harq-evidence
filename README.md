# GEO 5G-NTN Uplink HARQ — curated evidence REVIEW BUNDLE

**Status: PRIVATE REVIEW ONLY. Not approved for public release or claimed to be a complete reproduction environment.**

This bundle reconstructs the 55 Phase 24C staged FT51 and PAD1 source files from the original uploaded archives. Each reconstructed source byte-stream was independently matched to the Phase 24C staging manifest SHA-256. One recorded binary-hash line was converted to its hash alone to eliminate the personal absolute path. Processed PAD1, BSR1, ACT1, PHY and October/December reconciliation summaries are included separately.

## Scientific priority

- Main independent paired study: FT51, 40 finalized runs, 10 blocks, with four arms N16, N32, F16, F32. The primary outcome here is `receiver_30s_kbps`.
- Native paired H32-H16 effect was small and uncertain in FT51. A larger fixed-TBS H32-H16 difference is visible, under the specified RFsim conditions.
- Padding measurements are one pilot per arm, descriptive only. The padding fraction is not receiver TCP goodput.
- BSR1 and ACT1 diagnostic summaries are pilots, not a randomized performance trial. ACT1 logged an MCS activity guard, but it does not establish PID budget as the sole cause of MCS differences.
- October and December native H16 first-30s throughput differed substantially; causes remain unproven. Do not pool historical October observations with the contemporary FT51 paired dataset.
- `mean_tbs` and radio-time grant rates do not by themselves prove real-time network throughput. Distinguish wall clock from simulated radio time.

## Structure

- `evidence/ft51`: 40 processed run results, block plan, consolidated results
- `evidence/pad1`: four validated MAC byte-accounting pilot summaries
- `evidence/bsr1`: four reduced BSR/grant pilot summaries
- `evidence/act1`: validated activity-guard per-run/pooled summaries and event-rule QA
- `evidence/phy`, `evidence/timing`: supplementary descriptive diagnostics
- `code/ft51`, `code/pad1`: selected scripts, source patches and historical launchers; not a complete automatic simulation setup
- `provenance`: OAI commit, existing code hashes, recorded binary digest (binary itself not included)
- `analysis/verify_ft51.py`, `analysis/verify_pad1.py`: Python standard-library checks

## Recheck locally

```bash
python3 analysis/verify_ft51.py
python3 analysis/verify_pad1.py
sha256sum -c SHA256SUMS.txt
```

The last check uses this package's manifest. It verifies file identity, not that the raw experiment was executed correctly.

## Exclusions

No SIM credentials, full OAI source tree, raw gNB/UE logs, complete raw experiment archives, host-specific configurations, binary files, or personal file paths are included intentionally. The reviewed artifacts have automated pattern checks, but human review is still mandatory before any GitHub push.

All source patches based on OpenAirInterface must follow the upstream's applicable licensing requirements. The pinned OAI source commit is `2b69bde6aeafe892cda1531a0f0cbba2e37792cd`.

## Phase 24D — historical launcher scripts

Five FT51 launch/build/run scripts are now included in `code/ft51/`. They were
extracted from the previously verified FT51 archive, with original SHA-256
digests preserved in `provenance/ft51_launcher_lineage.csv`.

`run.sh` and `runner.sh` have been **edited for privacy**: the embedded local
core/iperf test-host address was replaced with an explicit `HARQ_CORE_IP`
environment variable. Their curated checksums therefore intentionally differ
from original campaign hashes. The other three launcher files are byte-identical
to archived versions. **Never call these modified files byte-identical
reproductions of the historical run environment.**

The scripts are archival **reference material, not safe turnkey automation**.
They refer to locally installed OAI binaries, full OAI source and container
services, private gNB/UE config templates, a particular Linux folder layout,
and `sudo`/Docker commands. The original build script requires a specific instrumented scheduler-file SHA.
That **exact source file was recovered from the separate private
`Fixed_TBS_Source_Audit.zip`**, and its hash matches the FT51 build
prerequisite. The fixed-TBS patch was verified as applicable to it.
A deterministic rebuild producing the archived fixed executable digest
still has **not** been independently demonstrated.

Do not run scripts from this archive directly or against production services.
A separate clean-room reproduction recipe and explicit license/author checks
are required before claiming full reproducibility or publishing this repository.

On the tested workstation, Phase 24D found: HEAD at the pinned commit,
5 tracked source modifications, fixed executable digest matched, and 9/9
FT51 campaign-script hashes matched the recorded baseline. The pinned
upstream scheduler SHA differs from the recorded instrumented-source SHA;
this is expected given the archived instrumentation patch, and the exact
instrumented scheduler source was independently recovered and hash-matched.

No GitHub repository has been created and no remote upload has occurred.
