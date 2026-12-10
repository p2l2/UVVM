# XY2-100 VVC — Workflow status manifest

Workflow: `/uvvm-vip:create-vvc` (UVVM VVC Architect). Protocol ID `xy2_100`, in-tree.

## Current state (2026-12-10)

| Field | Value |
|-------|-------|
| Phase | Phase 6 – Documentation APPROVED 2026-12-10 (with D-84 and spec rev 0.7); Phase 7 – Release-readiness audit authorized, not started |
| Next step | User cleans up `doc/build/` and commits the Phase 6 / D-84 files; Claude checks the commit against `evidence/phase6/tested_state.txt` and `evidence/change_f055/tested_state.txt` and records HEAD; then Phase 7 – Release-readiness audit in a fresh session, with the independent review and the customer-experience review (check whether the Stage 5.5 implementation audit is stale after D-84) |
| Commit policy | The user commits all files; Claude never commits (stated 2026-12-01) |
| Special request | Keep skill-improvement notes for a retrospective in memory `xy2-100-skill-retro.md` throughout the run; the user also invites questions about their opinion of the workflow during the run (2026-12-01) |

## Workspace and UVVM baseline (confirmed 2026-12-01)

| Field | Value |
|-------|-------|
| Checkout / Git root | `/home/rhintersteininger/Repositories/p2l2/UVVM` (`origin git@github.com:p2l2/UVVM.git`) |
| Branch / HEAD | `p2l2_vip_xy2` @ `34bea9b2` (user commit closing Stage 5.5, matches the tested state in `evidence/stage5_5/`); base master `b38e32d0`; untracked `p2l2_vip_xy2/literature/` only |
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
| Design | `xy2_100_vvc_design.md` | 0.30, Phases 2–4 APPROVED; D-58…D-84 approved (rev 0.30 APPROVED 2026-12-10) |
| Findings log | `xy2_100_vvc_findings.md` | F-001…F-055 |
| Implementation audit | `xy2_100_vvc_implementation_audit.md` | 0.2: score 78 (separate agent, `43752bdc`) → 89 after the fixes; IA-11, IA-14, IA-17 not applied (reasons in the file). Source changed since by D-84 (`xy2_bfm_pkg.vhd`, `xy2_vvc.vhd`): Phase 7 decides whether it is stale |
| Implementation report | `xy2_100_vvc_implementation_report.md` | 0.18, sections 1–7 (increments 1–8; Stage 5.4; Stage 5.5 fixes; Phase 6 documentation; D-84: NVC and GHDL PASS 31/31, VSG 0, mutations 4/4; Questa NOT RUN) |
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
| 6 – Documentation | APPROVED 2026-12-10: official RST "P2L2 VIP XY2-100" (structure as GPIO/SPI/MDIO), incl. XY2-100-E in the BFM intro and the plain-language pass. Change after approval of Phase 3 D-84 (scan-head clock-config check, option 1) APPROVED 2026-12-10. Commit pending (user) |

## Open items

- Questa: compile, full regression, `.do` script check and the doc-examples TB once at the very end (user, 2026-12-09).
- `xy2_bfm.html`/`xy2_vvc.html` resolve only after upstream's "html gen" commit rebuilds `doc/build/` (as for MDIO); `doc/build/` is not changed here.
- FuseSoC `.core` (D-51): none for now; revisit when the `p2l2_vip_pwm` PR decides on its `.core` file.
