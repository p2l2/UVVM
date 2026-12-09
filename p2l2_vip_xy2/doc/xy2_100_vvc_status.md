# XY2-100 VVC — Workflow status manifest

Workflow: `/uvvm-vip:create-vvc` (UVVM VVC Architect). Protocol ID `xy2_100`, in-tree.

## Current state (2026-12-09)

| Field | Value |
|-------|-------|
| Phase | Phase 5 – Implementation and verification: Stage 5.3 – Increment 8: VVC reception, scoreboard and Transaction Info — implemented and verified (with the "frame" rename, D-80/D-81), **awaiting approval** at the increment 8 boundary (incl. D-79) |
| Next step | Increment 8 boundary: user reviews report section 3.10, design rev 0.28 (D-79…D-81), spec rev 0.6 and the diff; commits `doc/xy2_100_spec.md`, `doc/xy2_100_vvc_design.md`, `doc/xy2_100_vvc_findings.md`, `doc/xy2_100_vvc_implementation_report.md`, `doc/xy2_100_vvc_status.md`, `src/transaction_pkg.vhd`, `src/vvc_methods_pkg.vhd`, `src/vvc_sb_pkg.vhd`, `src/xy2_bfm_pkg.vhd`, `src/xy2_vvc.vhd`, `tb/maintenance_tb/xy2_bfm_tb.vhd`, `tb/maintenance_tb/xy2_vvc_tb.vhd`; then Stage 5.4 – Integration and verification report |
| Commit policy | The user commits all files; Claude never commits (stated 2026-12-01) |
| Special request | Keep skill-improvement notes for a retrospective in memory `xy2-100-skill-retro.md` throughout the run; the user also invites questions about their opinion of the workflow during the run (2026-12-01) |

## Workspace and UVVM baseline (confirmed 2026-12-01)

| Field | Value |
|-------|-------|
| Checkout / Git root | `/home/rhintersteininger/Repositories/p2l2/UVVM` (`origin git@github.com:p2l2/UVVM.git`) |
| Branch / HEAD | `p2l2_vip_xy2` @ `d3088435` (user commit closing increment 7, matches the tested state in `evidence/increment_7/`); base master `b38e32d0`; untracked `p2l2_vip_xy2/literature/` only |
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
- Development simulator: NVC; all working simulators in Stage 5.4.
- Generator answers: design 4.12; used as is on 2026-12-02 (`xy2`, y, y, y, n, 1, n).
- Files written in Stage 5.1: `p2l2_vip_xy2/src/*.vhd` (7), `LICENSE.TXT`, `README.TXT`, `CHANGES.TXT`, `VERSION.TXT`, `.gitignore`, `script/compile_*.do`, `script/compile_order.txt`, `script/README.txt`; shared: `uvvm_util/src/adaptations_pkg.vhd` (`-- XY2` block).

## Artifacts

| Artifact | Path | Revision / status |
|----------|------|-------------------|
| Protocol spec | `xy2_100_spec.md` | 0.6, APPROVED 2026-12-01 (sources S1–S6, no open assumptions); "Frame" terminology entry approved 2026-12-09 (Q-29) |
| Design | `xy2_100_vvc_design.md` | 0.28, Phases 2–4 APPROVED; D-58…D-78, D-80, D-81 approved; D-79 pending at the increment 8 boundary |
| Findings log | `xy2_100_vvc_findings.md` | F-001…F-043 |
| Implementation report | `xy2_100_vvc_implementation_report.md` | 0.14, sections 1–3 (increments 1–8: NVC PASS, 31 test cases) |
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
| Increment 3 evidence | `evidence/increment_3/` | NVC regression log, tested state (HEAD `02d10567` + uncommitted files), 6 mutation logs, `mutate.py`, `run_mutations.sh` |

## Approvals

| Phase | Status |
|-------|--------|
| Startup baseline | APPROVED 2026-12-01 (workspace, paths, committed docs, `p2l2_` prefix) |
| 1 – Protocol specification | APPROVED 2026-12-01 (rev 0.5, route: external documents S1–S6 consolidated; A-3/A-4 as device behavior); change after approval rev 0.6 ("Frame" term) APPROVED 2026-12-09 |
| 2 – VVC features | APPROVED 2026-12-01 (design rev 0.5, 29 features) |
| 3 – VVC architecture | APPROVED 2026-12-02 (design rev 0.8, incl. feature changes U-12, REQ-011/015/017/019/027, new REQ-033); change after approval D-71 (stream/status processes) APPROVED 2026-12-03 (rev 0.23) |
| 4 – Testbench architecture | APPROVED 2026-12-02 (design rev 0.10; Q-16 a) |
| 5 – Implementation and verification | Started 2026-12-02 (increments, mode and shared-file scope approved, design rev 0.11); Stage 5.1 APPROVED 2026-12-02 (design rev 0.12, D-54…D-56); Stage 5.2 APPROVED 2026-12-02 (D-57); increments 1–4 APPROVED 2026-12-02 (D-58…D-65); increment 5a APPROVED 2026-12-03 (D-66…D-68); increment 5b APPROVED 2026-12-03 (D-70, D-71; REQ-014 start rule kept as is); increment 6 APPROVED 2026-12-09 (D-72, D-73, F-035 wording); increment 7 APPROVED 2026-12-09 (D-74…D-76, F-040, F-041); increment 8 **pending approval** (D-77, D-78, D-80, D-81 approved; D-79 pending); committed as `d649fb24`, `02d10567`, `36acbe82`, `a9fde8c0`, `943ed759`, `a20c748f`, `d5a713f3`, `a0ba8615`, `d3088435` |

## Open items

- Stage 5.4 report, "How to review manually": name the repeat-start log line (`Repeating <words> until the next command`, `id_for_bfm`, from `p_stream`) to look for in the regression log (D-78).
- FuseSoC `.core` (D-51): none for now; revisit when the `p2l2_vip_pwm` PR decides on its `.core` file.
