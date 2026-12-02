# XY2-100 VVC — Workflow status manifest

Workflow: `/uvvm-vip:create-vvc` (UVVM VVC Architect). Protocol ID `xy2_100`, in-tree.

## Current state (2026-12-02)

| Field | Value |
|-------|-------|
| Phase | Phase 5 – Implementation and verification: not started |
| Next step | Phase 5 – Implementation and verification: show the increment overview (design section 8), ask implementation mode, confirm shared-file scope (section 9.2), development simulator (NVC), commit policy; then Stage 5.1 – Generate skeleton |
| Commit policy | The user commits all files; Claude never commits (stated 2026-12-01) |
| Special request | Keep skill-improvement notes for a retrospective in memory `xy2-100-skill-retro.md` throughout the run |

## Workspace and UVVM baseline (confirmed 2026-12-01)

| Field | Value |
|-------|-------|
| Checkout / Git root | `/home/rhintersteininger/Repositories/p2l2/UVVM` (`origin git@github.com:p2l2/UVVM.git`) |
| Branch / HEAD | `p2l2_vip_xy2` @ `b38e32d0` (clean apart from untracked `p2l2_vip_xy2/`) |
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

Implementation mode, shared-file scope, generator answers: not decided yet (Phase 5).

## Artifacts

| Artifact | Path | Revision / status |
|----------|------|-------------------|
| Protocol spec | `xy2_100_spec.md` | 0.5, APPROVED 2026-12-01 (sources S1–S6, no open assumptions) |
| Design | `xy2_100_vvc_design.md` | 0.10, Phases 2–4 APPROVED (REQ-001…033, D-1…D-51, 30 test cases, 8 increments); no open questions |
| Findings log | `xy2_100_vvc_findings.md` | F-001…F-016 |

## Approvals

| Phase | Status |
|-------|--------|
| Startup baseline | APPROVED 2026-12-01 (workspace, paths, committed docs, `p2l2_` prefix) |
| 1 – Protocol specification | APPROVED 2026-12-01 (rev 0.5, route: external documents S1–S6 consolidated; A-3/A-4 as device behavior) |
| 2 – VVC features | APPROVED 2026-12-01 (design rev 0.5, 29 features) |
| 3 – VVC architecture | APPROVED 2026-12-02 (design rev 0.8, incl. feature changes U-12, REQ-011/015/017/019/027, new REQ-033) |
| 4 – Testbench architecture | APPROVED 2026-12-02 (design rev 0.10; Q-16 a) |

## Open items

- FuseSoC `.core` (D-51): none for now; revisit when the `p2l2_vip_pwm` PR decides on its `.core` file.
