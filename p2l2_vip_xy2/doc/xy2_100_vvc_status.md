# XY2-100 VVC — Workflow status manifest

Workflow: `/uvvm-vip:create-vvc` (UVVM VVC Architect). Protocol ID `xy2_100`, in-tree.

## Current state (2026-12-10)

| Field | Value |
|-------|-------|
| Phase | Phase 7 – Release-readiness audit: audit rev 0.2 RELEASE-READY for the fork (score 94) after the fixes; upstream PR NOT READY (U-01…U-04). Waiting for approval |
| Next step | User: approve Phase 7 – Release-readiness audit (audit rev 0.2) and the change after approval of Phase 3 – VVC architecture D-85 (design rev 0.31); then commit the files listed under "Uncommitted" (user commits) and check the commit against `evidence/phase7/remediation/tested_state.txt`. Then the retrospective (memory `xy2-100-skill-retro.md`) |
| Commit policy | The user commits all files; Claude never commits (stated 2026-12-01) |
| Special request | Keep skill-improvement notes for a retrospective in memory `xy2-100-skill-retro.md` throughout the run; the user also invites questions about their opinion of the workflow during the run (2026-12-01) |

## Workspace and UVVM baseline (confirmed 2026-12-01)

| Field | Value |
|-------|-------|
| Checkout / Git root | `/home/rhintersteininger/Repositories/p2l2/UVVM` (`origin git@github.com:p2l2/UVVM.git`) |
| Branch / HEAD | `p2l2_vip_xy2` @ `2d9b179b` (user commits `17cea422` D-84 code and tests, `2d9b179b` documentation and workflow files); uncommitted: the Phase 7 fixes and workflow files (below); base master `b38e32d0`; untracked `p2l2_vip_xy2/literature/` |
| UVVM version | `versions.txt`: uvvm_util v2.22.0, uvvm_vvc_framework v2.12.16; `CHANGES.TXT` v2 2026.10.27 |
| VIP dir / library | `p2l2_vip_xy2/`, library `p2l2_vip_xy2`, VVC name `xy2` (renamed from `p2l2_vip_xy2_100` on 2026-12-01; workflow files keep the `xy2_100_` prefix) |
| `<doc_dir>` | `p2l2_vip_xy2/doc/` — workflow documents are committed and shipped |
| `<evidence_dir>` | `p2l2_vip_xy2/doc/evidence/` (own `.gitignore` = `*`) |
| Source literature | `p2l2_vip_xy2/literature/` — for Claude only, not committed, and not added to `.gitignore` (user, 2026-12-01); the spec must be self-contained |
| Generator | `uvvm_vvc_framework/script/vvc_generator/vvc_generator.py` |

## Toolchain (probed 2026-12-01)

NVC 1.23.1 PASS (development simulator); GHDL 6.0.0 PASS; Questa Altera Starter 2025.3 starts (final run only, ask
first); HDLRegression 1.6.0 PASS; VSG 3.29.0 PASS; Python 3.14.10 PASS; sphinx-build 9.1.0 PASS.

## Settings

- Implementation mode: **per increment** (user, 2026-12-02).
- Increments: 1–4 BFM, 5a VVC basics and SENDCK, 5b continuous stream, 6–8 VVC (design rev 0.11, D-52).
- Shared-file scope: design 9.2 approved; `adaptations_pkg` in Stage 5.1, the rest in Stage 5.4 (D-53).
- Development simulator: NVC; Stage 5.4 full regression on NVC and GHDL; Questa only once at the very end (user, 2026-12-09).
- Generator answers: design 4.12; used as is on 2026-12-02 (`xy2`, y, y, y, n, 1, n).
- Files written in Stage 5.1: `p2l2_vip_xy2/src/*.vhd` (7), `LICENSE.TXT`, `README.TXT`, `CHANGES.TXT`, `VERSION.TXT`, `.gitignore`, `script/compile_*.do`, `script/compile_order.txt`, `script/README.txt`; shared: `uvvm_util/src/adaptations_pkg.vhd` (`-- XY2` block).

## Artifacts

| Artifact | Path | Revision / status |
|----------|------|-------------------|
| Protocol spec | `xy2_100_spec.md` | 0.7, APPROVED 2026-12-01 (sources S1–S6, no open assumptions); "Frame" entry approved 2026-12-09 (Q-29); XY2-100-E additions list approved 2026-12-10 |
| Design | `xy2_100_vvc_design.md` | 0.31, Phases 2–4 APPROVED; D-58…D-84 approved; D-85 (clock-stop check after SENDCK started) chosen by the user 2026-12-10, rev 0.31 pending approval |
| Findings log | `xy2_100_vvc_findings.md` | F-001…F-058 |
| Release audit | `xy2_100_vvc_release_audit.md` | 0.2, 2026-12-10: RELEASE-READY (fork), score 94; upstream NOT READY; evidence `evidence/phase7/` (first audit, reviews) and `evidence/phase7/remediation/` (fixes) |
| Implementation audit | `xy2_100_vvc_implementation_audit.md` | 0.2: score 89, APPROVED 2026-12-09; IA-11, IA-14, IA-17 kept (confirmed by the user 2026-12-10); current (D-84, A-01 and D-85 diffs re-read in Phase 7, same session) |
| Implementation report | `xy2_100_vvc_implementation_report.md` | 0.19, sections 1–8 (8: release-audit fixes, NVC, GHDL and Questa PASS 31/31, `.do` PASS, VSG 0, mutations 4/4) |
| User documentation | `doc/source/vip_xy2.rst` (new), `doc/source/index.rst` (toctree entry), `p2l2_vip_xy2/doc/xy2_bfm.html`, `xy2_vvc.html` (redirects) | Sphinx PASS 0 warnings (baseline 0); API coverage 22/22; example coverage 86/86 lines; doc-examples TB PASS on NVC and GHDL; Questa NOT RUN |
| Skeleton evidence | `evidence/stage5_1_generator/` | untouched generator output, answers, NVC compile log (PASS) |
| Stage 5.2 evidence | `evidence/stage5_2/` | NVC regression log, tested state (HEAD `60db1397` + uncommitted files) |
| Increment 1 evidence | `evidence/increment_1/` | NVC regression log, tested state, one mutation log |
| Increment 2 evidence | `evidence/increment_2/` | NVC regression log, tested state, 5 mutation logs, `mutate.py` |
| Increment 4 evidence | `evidence/increment_4/` | NVC regression log, tested state (HEAD `36acbe82` + uncommitted files), 19 mutation logs, `mutate.py`, `run_mutations.sh` |
| Increment 5a evidence | `evidence/increment_5a/` | NVC regression log, tested state (HEAD `a9fde8c0` + uncommitted files), 23 mutation logs, `mutation_summary.txt`, `mutate.py`, `run_mutations.sh` |
| Increment 5b evidence | `evidence/increment_5b/` | NVC regression log, tested state (HEAD `943ed759` + uncommitted files, committed as `a20c748f`), 11 mutation logs, `mutation_summary.txt`, `mutate.py`, `run_mutations.sh` |
| Increment 6 evidence | `evidence/increment_6/` | NVC regression log, tested state (HEAD `a20c748f` + uncommitted files), 10 mutation logs (9 detected, terminate of a gap survives until increment 8), `mutation_summary.txt`, `mutate.py`, `run_mutations.sh` |
| Increment 7 evidence | `evidence/increment_7/` | NVC regression log, tested state (HEAD `a0ba8615` + `xy2_vvc_tb.vhd`, committed as `d3088435`), 16 mutation logs (16 detected), `mutation_summary.txt`, `mutate.py`, `run_mutations.sh` |
| Increment 8 evidence | `evidence/increment_8/` | NVC regression log, tested state (HEAD `d3088435` + uncommitted files, after the "frame" rename), 18 mutation logs (18 detected), `mutation_summary.txt`, `mutate.py`, `run_mutations.sh` (with a 15 min timeout per run) |
| Stage 5.5 evidence | `evidence/stage5_5/` | audited state (HEAD `43752bdc`, clean), agent report, `vhdl_size.py`, `size_table.md`, `size_after.md`; tested state of the fixes (HEAD `43752bdc` + uncommitted), regression logs (NVC, GHDL), `vsg.log`, 17 mutation logs, `mutation_summary.txt`, `mutate.py`, `run_mutations.sh` |
| Phase 6 evidence | `evidence/phase6/` | start and tested state (HEAD `34bea9b2` + Phase 6 files), Sphinx baseline and build logs, `api_coverage.py` + log, `check_doc_examples.py` + log, `seeded_checks.log`, `xy2_doc_examples_tb.vhd`, `run_doc_examples.sh`, NVC/GHDL logs, rendered `html/` |
| D-84 evidence | `evidence/change_f055/` | tested state (HEAD `34bea9b2` + uncommitted), regression logs (NVC, GHDL), `vsg.log`, 4 mutation logs, `mutation_summary.txt`, `mutate.py`, `run_mutations.sh` |
| Stage 5.4 evidence | `evidence/stage5_4/` | tested state (HEAD `02c9ad96` + Stage 5.4 changes), compile-all and context logs (NVC, GHDL), regression logs (NVC, GHDL), `vsg.log`, `uvvm_vsg329.yaml`, `wave_nvc.sh` (single test with FST waveform) |
| Increment 3 evidence | `evidence/increment_3/` | NVC regression log, tested state (HEAD `02d10567` + uncommitted files), 6 mutation logs, `mutate.py`, `run_mutations.sh` |

## Approvals

| Phase | Status |
|-------|--------|
| Startup baseline | APPROVED 2026-12-01 (workspace, paths, committed docs, `p2l2_` prefix) |
| 1 – Protocol specification | APPROVED 2026-12-01 (rev 0.5, route: external documents S1–S6 consolidated; A-3/A-4 as device behavior); changes after approval rev 0.6 ("Frame" term) APPROVED 2026-12-09, rev 0.7 (XY2-100-E list names the status channels) APPROVED 2026-12-10 |
| 2 – VVC features | APPROVED 2026-12-01 (design rev 0.5, 29 features) |
| 3 – VVC architecture | APPROVED 2026-12-02 (design rev 0.8, incl. feature changes U-12, REQ-011/015/017/019/027, new REQ-033); change after approval D-71 (stream/status processes) APPROVED 2026-12-03 (rev 0.23) |
| 4 – Testbench architecture | APPROVED 2026-12-02 (design rev 0.10; Q-16 a) |
| 5 – Implementation and verification | Started 2026-12-02 (increments, mode and shared-file scope approved, design rev 0.11); Stage 5.1 APPROVED 2026-12-02 (design rev 0.12, D-54…D-56); Stage 5.2 APPROVED 2026-12-02 (D-57); increments 1–4 APPROVED 2026-12-02 (D-58…D-65); increment 5a APPROVED 2026-12-03 (D-66…D-68); increment 5b APPROVED 2026-12-03 (D-70, D-71; REQ-014 start rule kept as is); increment 6 APPROVED 2026-12-09 (D-72, D-73, F-035 wording); increment 7 APPROVED 2026-12-09 (D-74…D-76, F-040, F-041); increment 8 APPROVED 2026-12-09 (D-77…D-81); committed as `d649fb24`, `02d10567`, `36acbe82`, `a9fde8c0`, `943ed759`, `a20c748f`, `d5a713f3`, `a0ba8615`, `d3088435`, `02c9ad96`; Stage 5.4 APPROVED 2026-12-09, committed as `43752bdc` (matches tested state); Stage 5.5 APPROVED 2026-12-09 (Q-31…Q-34), committed as `34bea9b2` (matches tested state) |
| 6 – Documentation | APPROVED 2026-12-10: official RST "P2L2 VIP XY2-100" (structure as GPIO/SPI/MDIO), incl. XY2-100-E in the BFM intro and the plain-language pass. Change after approval of Phase 3 D-84 (scan-head clock-config check, option 1) APPROVED 2026-12-10. Committed as `17cea422`, `2d9b179b` (match the tested state) |
| 7 – Release-readiness audit | Started 2026-12-10 (fresh session; independent and customer reviews by agents; Questa run). Audit rev 0.1 (NOT RELEASE-READY, 84): user decided fix all, A-05 in code (D-85), A-06/A-10 kept. Rev 0.2 (RELEASE-READY fork, 94) pending approval |

## Open items

- Uncommitted (to commit together; all equal to `evidence/phase7/remediation/tested_state.txt` where hashed): `p2l2_vip_xy2/src/xy2_bfm_pkg.vhd`, `p2l2_vip_xy2/src/xy2_vvc.vhd`, `p2l2_vip_xy2/script/compile_bfm.do`, `p2l2_vip_xy2/tb/maintenance_tb/xy2_bfm_tb.vhd`, `doc/source/vip_xy2.rst`, `p2l2_vip_xy2/doc/xy2_100_vvc_design.md`, `xy2_100_vvc_findings.md`, `xy2_100_vvc_implementation_report.md`, `xy2_100_vvc_release_audit.md` (new), `xy2_100_vvc_implementation_audit.md`, `xy2_100_vvc_status.md`.
- Upstream PR later: U-01…U-04 in the release audit (workflow docs, prefix, `.core`, squash).
- `xy2_bfm.html`/`xy2_vvc.html` resolve only after upstream's "html gen" commit rebuilds `doc/build/` (as for MDIO); `doc/build/` is not changed here.
- FuseSoC `.core` (D-51): none for now; revisit when the `p2l2_vip_pwm` PR decides on its `.core` file.
