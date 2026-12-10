# XY2-100 VVC — Release-readiness audit

| Field | Value |
|-------|-------|
| Revision | 0.2 (2026-12-10) |
| Audited tree | First audit: HEAD `2d9b179b`, clean (`evidence/phase7/tested_state.txt`). Re-audit after the fixes: HEAD `2d9b179b` + the fixes of `xy2_100_vvc_implementation_report.md` section 8.1, uncommitted (`evidence/phase7/remediation/tested_state.txt`) |
| Target | Release in the p2l2 fork now; upstream UVVM pull request later (user, 2026-12-10). The upstream items are reported separately and do not block the fork verdict |
| **Verdict (fork)** | **RELEASE-READY** on the re-audited tree: every mandatory gate passes. It holds for the commit only if the commit equals `evidence/phase7/remediation/tested_state.txt` |
| **Verdict (upstream PR)** | **NOT READY**: U-01…U-04 |
| Weighted score | **94 / 100** (84 in the first audit) |

## Method

- Fresh session, started from the files on disk (resume line), not from the implementer's memory.
- **Own audit** in that session: gates, mechanical traceability (`evidence/phase7/traceability.py`, checked with seeded
  errors: `seeded_checks.log`), Questa regression, `.do` scripts, compile-all, context and the doc-examples testbench on
  Questa, VSG, shared-file diff, PR scope.
- NVC and GHDL regression, Sphinx build, API coverage and the NVC/GHDL doc-examples runs are **reused** from the D-84 and
  Phase 6 evidence of the same day: their tested-state hashes equal the audited tree for every source, testbench, script
  and rst file (`evidence/phase7/tested_state.txt` vs. `evidence/change_f055/` and `evidence/phase6/`). The independent
  review reran the NVC and GHDL regressions on the audited tree: 31/31 each.
- **Independent review**: done, by a separate agent on the audited tree, without access to `doc/*.md`, `evidence/` or
  `literature/`. NVC and GHDL only. It ran its own regressions, compile-all, VSG, compiled every rst example, ran
  probes and 9 mutations. Report, probes, mutation diffs and logs: `evidence/phase7/independent_review_2026-12-10/`.
- **Customer-experience review**: done, by a separate agent that saw only the public declarations, the rst and
  official VIPs for comparison, and wrote a sequencer snippet per use case
  (`evidence/phase7/customer_review_2026-12-10/customer_review.md`).
- Every agent finding was checked against the code before it was taken over; see "Considered, not a defect".
- **Re-audit after the fixes** (same session as the fixes, not independent): the gates touched by the fixes were run
  again on all three simulators, plus VSG, mutations aimed at the new tests, Sphinx, API and example coverage
  (`evidence/phase7/remediation/`). The independent review was not repeated: the fixes are small (A-01 a variable
  copy, A-05 one boolean, tests and docs).

## Mandatory gates

| # | Gate | Status | Evidence / reason |
|---|------|--------|-------------------|
| 1 | Baseline and scope | PASS | UVVM v2 2026.10.27 checkout as confirmed at startup; `git diff master HEAD`: VIP, the 7 approved shared-file lines, `vip_xy2.rst`, the workflow documents (committed by startup decision); no merges. Upstream scope: U-01 |
| 2 | Specification and features | PASS (re-audited after D-85) | Spec rev 0.7; design rev 0.31; `traceability.py`: 30 features → 31 planned tests → 31 `GC_TESTCASE` names → 31 tests run on NVC, GHDL and Questa, no gaps |
| 3 | Implementation completeness | PASS | No `USER_INPUT`/TODO markers, no workflow-document references in code, no numbered test names; all config fields read except the deprecated queue fields (kept by decision, design 4.1) |
| 4 | Compile/build | PASS (re-audited after A-02) | HDLRegression compile, `compile_all` and doc-examples compile on NVC, GHDL, Questa; Questa `.do` scripts PASS ("TCL script test completed") |
| 5 | Functional verification | PASS (re-audited after A-01, A-03, D-85) | NVC, GHDL, Questa 31/31 each; doc-examples TB PASS on all three; 4 of 4 new mutations detected |
| 6 | Repository integration | PASS | Shared files as integration checklist 9.2; `uvvm_all_context` compiles on NVC, GHDL and Questa |
| 7 | Documentation consistency | PASS (re-audited after A-04, A-05, A-07, A-08) | Sphinx 0 warnings, API coverage 22/22, example coverage 86/86, examples run on all three simulators |
| 8 | Change safety and conventions | PASS | VSG 3.29: 10 files, Phase 7 of 7, 0 violations; headers as `p2l2_vip_mdio`; deviations recorded in design 4.13; implementation audit current (below) |

**Implementation audit:** rev 0.2, score 89, open by decision IA-11, IA-14, IA-17. Since then the source changed by
D-84 (35 lines), and by the release-audit fixes A-01 (request signals copied into process variables) and D-85 (one
boolean in the line-check state). Each diff follows the existing patterns and was re-read in this audit (same session,
not by the audit agent), so the implementation audit counts as current.

## Weighted score

| Category | Max | Score | Rationale |
|----------|----:|------:|-----------|
| Protocol and feature completeness | 25 | 25 | All 30 features implemented and traced; the Questa status defect and the start-up false alarm are fixed |
| UVVM architecture, conventions, maintainability | 20 | 17 | Implementation audit 89; conventions followed, deviations approved |
| Verification breadth and traceability | 25 | 24 | Full traceability on three simulators, limit tests, mutations; A-01 is covered only by a Questa test (NVC and GHDL copy the parameter) |
| Documentation accuracy and usability | 15 | 14 | Accurate API; the strict `clock_period_margin` default (A-06) stays a point to know |
| Repository integration and change hygiene | 15 | 14 | Shared files clean; `CHANGES.TXT` date set by the maintainers' release script (A-10) |
| **Total** | 100 | **94** | |

## Open findings

None for the fork release.

## Resolved findings

| ID | What was wrong | Resolution |
|----|----------------|------------|
| A-01 | Questa: a status frame mixed two status words; `p_status`/`p_stream` passed request signals to waiting BFM calls (F-056) | Copied into process variables; Questa `status_commands` PASS (report 8.1) |
| A-02 | `compile_bfm.do` compiled `spi_bfm_pkg.vhd` (F-057) | Compiles `xy2_bfm_pkg.vhd`; Questa `.do` check PASS |
| A-03 | Setup/hold and gap tests far from the limits; two mutations survived | Tests at and 1 ns inside the limits, a gap of one bit period; 3 limit mutations detected |
| A-04 | Users expected the protocol checks to run between commands | Note in "Protocol checks" with how to keep a link checked |
| A-05 | False clock-stop ERROR for a receive called before SENDCK started | D-85: clock-stop check only after SENDCK has changed; test in `clock_period_check`; mutation detected |
| A-07 | Parity error and expect/scoreboard match not stated near the scoreboard | Stated in BFM expect and VVC receive |
| A-08 | Doc gaps: invalid `GC_XY2_CONFIG`, faster clocks and hold_time, vector width, frame boundary link, parity with replaced type bits | Added to `vip_xy2.rst` |
| A-09 | BFM comment said a started frame is always completed | Comment names the deadline |

## Accepted and kept

| ID | Point | Decision |
|----|-------|----------|
| A-06 | `clock_period_margin` defaults to 0 ns: a DUT that divides SENDCK unevenly gets one ERROR per period | Kept (user, 2026-12-10); documented as a requirement in the config description |
| A-10 | `CHANGES.TXT`: `Released: 2026-XX-XX` | Kept (user, 2026-12-10): the maintainers' release script sets the date |

**Upstream pull request only** (do not block the fork release):

| ID | Finding | Proposed fix |
|----|---------|--------------|
| U-01 | The branch tracks six workflow documents (`doc/xy2_100_*.md`, ~2 200 lines); no official or contributed VIP ships such files | Leave them out of the upstream PR branch (or move them out of the VIP) |
| U-02 | Library prefix `p2l2_`: upstream's only contributed VIP uses `external_vip_`; `p2l2_vip_mdio` (PR #309) may be upstream precedent, not verifiable without an upstream remote | Ask the UVVM maintainers before the PR (design 4.2) |
| U-03 | No FuseSoC `.core` (official VIPs and `external_vip_apb` have one; D-51) | Generate with `script/generate_fusesoc_cores.py` if upstream wants it |
| U-04 | 16 commits including workflow iterations | Squash; `literature/` is untracked and not ignored: keep it out |

## Considered, not a defect

| Source | Point | Why not a defect |
|--------|-------|------------------|
| CX F4 | Invalid `GC_XY2_CONFIG` clock pair "silently" falls back to 2 MHz | Not silent: `take_clock` in `xy2_vvc.vhd` raises TB_ERROR; the doc now says so (A-08) |
| CX F6 | VVC transmit-status completes before the status is on the line | Approved design (arming command, tested "completes at once"); documented |
| CX F7 | `skip_unchanged_frames` with timeout 0 ns can wait forever; reference kept across commands | 0 ns = no timeout everywhere (receive waits forever too); the reference is the documented behavior (REQ-031) |
| CX F8 | Expect cannot skip repeat frames | `max_receptions = 0` with a timeout is the documented way (REQ-031 a) |
| CX F9, F15 | No passive status monitoring; status bits not checked | Scope decision: status is raw, its meaning is out of scope (design 2) |
| CX F10, IR 6 | `data_routing` after `msg` | Approved deviation (design 4.13) |
| CX F11 | `timeout` with three meanings | Each documented per procedure; one meaning per role ("longest wait") |
| CX F13, F14 | Generic `num_axes` overrides `GC_XY2_CONFIG`; `ALL_INSTANCES` with mixed roles raises TB_ERROR | Documented at the generic and tested (`role_and_argument_errors`, `error_injection`) |
| IR 9 | No unwanted-transaction fields, no `parent_msg_id_panel` | UAD excluded (design 4.4); field not read by the framework (design 4.1) |
| IR Info | Command with inverted parity decodes as an 18-bit position | Protocol limit, documented in `vip_xy2.rst`, "Error injection" |

## Commands and results

After the fixes (`evidence/phase7/remediation/`):

| Check | NVC 1.23.1 | GHDL 6.0.0 | Questa 2025.3 |
|-------|-----------|-----------|---------------|
| Regression (`test.py` from `sim/`) | PASS 31/31 | PASS 31/31 | PASS 31/31 |
| `compile_all` | PASS | PASS | PASS |
| `.do` scripts | not applicable | not applicable | PASS |
| Doc-examples TB | PASS | PASS | PASS |
| VSG 3.29 | PASS, 0 violations | | |
| Sphinx, API coverage, example coverage | PASS, 0 warnings, 22/22, 86/86 | | |
| Mutations (NVC) | 4 of 4 detected | | |

First audit (`evidence/phase7/`): Questa regression 30/31 (A-01) and `.do` check FAIL (A-02); everything else as
above. Questa ran from a copy of the tracked tree in a scratch folder (hashes equal), because the independent review
used `p2l2_vip_xy2/sim/` at the same time.

## Accepted risks

None. A-06 and A-10 are design and process decisions, not risks to the verdict.

## Change history

| Rev | Date | Change | Approval |
|-----|------|--------|----------|
| 0.1 | 2026-12-10 | First audit: NOT RELEASE-READY (A-01, A-02), score 84 | User, 2026-12-10 (fix all) |
| 0.2 | 2026-12-10 | Fixes of A-01…A-05, A-07…A-09 (D-85); A-06, A-10 kept: RELEASE-READY for the fork, score 94 | pending |
