# Uplink HARQ Process-Budget and Grant-Sizing Effects in GEO 5G-NTN — FT51 and Diagnostic Evidence

## Evidence status and publication approval

This repository holds a **curated, de-identified research evidence bundle** for *Uplink HARQ Process-Budget and Grant-Sizing Effects in GEO 5G-NTN: An OpenAirInterface RF-Simulation Study*.

**Important:** Public GitHub visibility is not proof that every contributor or data owner approved redistribution. Confirm supervisor/coauthor and applicable source-license approval before treating the repository as an authorized public release. If release approval is absent, the repository should be made private. This README describes the technical scope, not the approval decision.

This is **not** a complete, turnkey experimental reproduction environment.

## Primary experiment — FT51

- Four conditions: `N16`, `N32` (native allocation) and `F16`, `F32` (controlled fixed allocation).
- Ten matched experimental blocks; **40 completed runs** out of 45 attempts. Four N16 and one F16 attempts failed at attachment.
- Fixed-grant profile: **five PRBs, MCS index 4, 51-byte transport block** for verified new-transmission grants.
- **77,245 recorded fixed-profile grants** passed the recorded profile checks.
- Primary application endpoint: duration-weighted receiver goodput over the first **30 receiver seconds**. The experimental unit for the main inference is a **matched block**, not an individual grant.
- F16: approximately **22.061 kbit/s**; F32: **32.458 kbit/s**, paired difference **10.397 kbit/s** (95% CI: **6.328–14.466 kbit/s**), or approximately **47.1%** improvement.
- N16: approximately **34.376 kbit/s**; N32: **34.485 kbit/s**, difference approximately **0.109 kbit/s**.

The first experimental block was run before the protocol was fully documented. A sensitivity analysis excluding it is reported separately. The fixed-grant experiment tests **one 51-byte allocation profile** and does not establish an optimal TBS or a universal process-sizing rule.

## Additional diagnostic evidence

| Location | Included records | Important limitation |
| --- | --- | --- |
| [`evidence/ft51/`](evidence/ft51/) | 40 processed runs, condition/block plan, grant and timing summaries | New-transmission profile verification does not mean retransmissions were forced to the same grant profile. |
| [`evidence/pad1/`](evidence/pad1/) | 13,219 matched MAC transport blocks across four pilot transfers | One diagnostic execution per condition; padding percentages are descriptive. |
| [`evidence/bsr1/`](evidence/bsr1/) | Reduced buffer-status, scheduler demand, and grant-allocation diagnostics | Limited pilot replication. |
| [`evidence/act1/`](evidence/act1/) | Activity-dependent link-adaptation and rule-reconstruction checks | Four completed runs; observed association is not proof that process budget alone causes MCS changes. |
| [`evidence/phy/`](evidence/phy/) | PHY-level descriptive measurements | Does not independently isolate scheduling causality. |
| [`evidence/timing/`](evidence/timing/) | Timing-related diagnostics | Distinguish simulated radio time from host wall-clock time. |
| [`analysis/`](analysis/) | Numerical verification scripts | These scripts check selected derived records; they do not rerun OAI. |
| [`code/`](code/) | Selected source changes and historical launch/build scripts | Curated or privacy-edited; not safe turnkey automation. |
| [`provenance/`](provenance/) | Source commit identifiers, checksums, and archive lineage | Hash agreement establishes file identity, not scientific validity. |

## Numerical checks

With Python 3.10+ from the repository root:

```bash
python3 analysis/verify_ft51.py
python3 analysis/verify_pad1.py
sha256sum -c SHA256SUMS.txt
```

The SHA-256 check validates the curated package manifest, **not** successful reproduction of the source radio experiment.

## Software source and reproducibility limitations

The pinned upstream OpenAirInterface commit is `2b69bde6aeafe892cda1531a0f0cbba2e37792cd`. The included patches and selected source files may also depend on additional instrumented-source changes. The original launch scripts were retained for provenance and **some host addresses were replaced with variables** to protect local configuration details. Modified launchers are therefore not byte-identical copies of the original private scripts.

The repository does **not** include raw gNB/UE/iperf logs, SIM credentials, complete OAI source trees, prebuilt executables, private archives, or a guaranteed clean-room reproduction recipe. Do not run archived scripts on production machines or claim that the public records alone can reproduce all results.

Any included OpenAirInterface-derived source material remains subject to applicable upstream licensing and attribution conditions; this README does not relicense third-party materials.

## Interpretation and citation

Do not pool the historical and FT51 native campaigns as if they were one randomized experiment. The observed fixed-grant process-budget effect is **conditional on the tested grant allocation, offered traffic, channel, and execution environment**. PAD1 and activity-adaptation results support mechanism investigation but have limited replication.

Cite the associated manuscript and this repository using a version-pinned Git commit or tagged research release once redistribution authorization and final release scope have been confirmed. The companion historical numerical evidence is maintained in [`5G-NTN-HARQ-Process-Budget-Analysis`](https://github.com/tanjimahmed899/5G-NTN-HARQ-Process-Budget-Analysis).
