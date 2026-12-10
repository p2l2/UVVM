# XY2-100 VVC — Implementation audit

Revision 0.2 (2026-12-09). Stage 5.5 – Implementation audit of `p2l2_vip_xy2/src/*.vhd`, and the fixes applied after it.

## Method

- Audited tree: HEAD `43752bdc`, working tree clean; source hashes in `evidence/stage5_5/audited_state.txt`, identical
  to the Stage 5.4 tested state (`evidence/stage5_4/tested_state.txt`).
- Audit by a **separate agent** that got the source paths, the official VIPs to compare with (`bitvis_vip_spi`,
  `bitvis_vip_clock_generator`, `bitvis_vip_uart`, `bitvis_vip_i2c`, `bitvis_vip_gpio`) and the audit checklist. It had
  no access to `doc/`, `evidence/` or `literature/`; it used `grep` on `tb/` only to count call sites of public
  subprograms. Reading audit, no simulation. Its report: `evidence/stage5_5/implementation_audit_agent_report.md`.
- Every finding below was checked against the code by the implementer. Where the check changed a finding, the
  finding says so.
- The user decided per finding on 2026-12-09 (Q-31…Q-34). The "After" score is the implementer's re-rating of the
  changed source (same session, not re-audited by the agent); the fixes are verified in
  `xy2_100_vvc_implementation_report.md`, section 5.

## Score

| Criterion | Weight | Before | After | Reason (before → after) |
|-----------|-------:|-------:|------:|-------------------------|
| Dead and unused code | 10 | 9 | 9 | No dead subprogram, constant or field (lowest call-site counts: 2 incl. definition); unused `numeric_std` clauses (IA-14) and one dummy out-argument (IA-09) → both kept: the clauses for template parity, the out-argument is required by `transmit_frame` and now named and commented |
| Duplication | 20 | 14 | 18 | Received-to-axis-words conversion 3×, "axis in use" 5×, generic forcing 4×, status/role error texts 2× (IA-01…IA-06, IA-10) → each in one place; left: two forms of "0 ns = no timeout" (IA-11) and the frame-start condition in `p_status`, which cannot call the BFM's private `at_frame_start` |
| Control flow and structure | 20 | 15 | 18 | Three patterns for role/precondition checks, one check evaluated up to 3× per command, two exit paths in `transmit_frame` (IA-04, IA-05, IA-08) → one validity check before the `case`, one routing, one exit |
| Interfaces of internal helpers | 10 | 7 | 9 | Positional booleans and a dummy `v_status` argument (IA-09) → named association; `transmit_frame` still has 9 parameters (kept, see below) |
| Public API size vs. need | 15 | 12 | 12 | Error injection copied at call time needs a helper, an `ALL_INSTANCES` rule and a command field (IA-17) → kept (D-32); IA-18 adds two public names, which remove the VVC's copies |
| Algorithms | 10 | 9 | 9 | As simple as the features allow; non-obvious steps commented |
| Naming and comments | 15 | 12 | 14 | Wrong `max_receptions` comment, missing reasons, one constant name for two texts, `NO_WORD` with three meanings (IA-13) → comments fixed; `NO_WORD` as "nothing received" kept |
| **Total** | 100 | **78** | **89** | Before: below 80, API findings discussed (Q-31…Q-33). After: 80–89 band; the remaining points are kept by decision (IA-11, IA-14, IA-17) |

## Internal findings (no API change)

| ID | Where | Finding | Simpler alternative | Lines saved | Status |
|----|-------|---------|---------------------|------------:|--------|
| IA-01 | `xy2_bfm_pkg.vhd:978-982` | After a framing error, `receive_frame` builds the RAW words by hand, as `status_words` does (`words` is already reset to `C_NO_RECEIVED_WORD`, so the swap is equivalent) | `words := status_words(v_bits, config.num_axes)`, function renamed to `raw_words` | 4 | Applied |
| IA-02 | `xy2_vvc.vhd:129-139`, `vvc_methods_pkg.vhd:490-500`, `xy2_bfm_pkg.vhd:1192-1196` | The received-to-axis-words loop exists 3× | One function; where it lives depends on IA-18 (public in the BFM), else in `vvc_cmd_pkg` | 11 | Applied (one function, public in the BFM per IA-18) |
| IA-03 | `xy2_vvc.vhd:154, 668, 680, 696, 829`; `xy2_bfm_pkg.vhd:934` | "Axis in use" is written inline 5× in two forms; `receive_frame` repeats the condition of `at_frame_start` | VVC-local `axis_in_use(axis)`; call `at_frame_start` at bfm:934 | 1 | Applied |
| IA-04 | `xy2_vvc.vhd:141-191, 443-533` | Role and precondition checks use three patterns (`stream_request_error`, `if GC_ROLE`, `elsif` chain); the "GC_STATUS_ENABLED is false" text exists 2× (185, 530) | One `command_error(cmd)` returning the text, checked once before the `case` | 12 | Applied |
| IA-05 | `xy2_vvc.vhd:412, 444, 445` | `stream_request_error` (builds a string) is evaluated up to 3× per command | Evaluated once after the fetch (part of IA-04) | 1 | Applied |
| IA-06 | `xy2_vvc.vhd:387-388, 428-434, 477-478, 509-510, 732-733, 835-837` | `num_axes`/`status_enabled` are forced from the generics in 4 places; `status_enabled := false` for the receive in 2 | One function returning the effective BFM configuration | 6 | Applied |
| IA-08 | `xy2_bfm_pkg.vhd:1045-1050, 1071-1085` | `transmit_frame` has two "no SENDCK edge" exits; the first sets `status` even when `receive_status` is false | One exit path | 4 | Applied |
| IA-09 | `xy2_bfm_pkg.vhd:929, 932, 958, 1216, 1251` | Positional booleans `check_hold(…, false, …)`, `transmit_frame(words, true, …)`; `xy2_controller_transmit` passes a dummy `v_status` | Named association | 0 | Applied |
| IA-10 | `xy2_bfm_pkg.vhd:1219-1223, 1255-1260` | Both transmits branch only to append the error-injection note, in two wordings | `injection_note(config)` and one log each | 6 | Applied |
| IA-11 | `xy2_bfm_pkg.vhd:647-655`; `xy2_vvc.vhd:346, 354-357, 540-544` | "0 ns = no timeout" is implemented 4 ways; the BFM's `deadline_after` is private | VVC-local deadline function and `wait … for deadline - now` | 5 | Not applied: the VVC's two sites need different forms. `receive_new_frame` passes the remaining time to the BFM as `timeout`, where 0 ns must stay "no limit"; a `time'high` deadline would give an overflowing timeout there. A VVC copy of `deadline_after` for the one remaining wait would duplicate the BFM's private function (F-050) |
| IA-12 | `xy2_vvc.vhd:614-637` | `p_sendck` validates the clock pair twice with two alert texts; the comment does not say why the first low phase uses `GC_XY2_CONFIG` | One local `take_clock` procedure; reason in the comment | 6 | Applied |
| IA-13 | `vvc_methods_pkg.vhd:176, 188-190`; `xy2_bfm_pkg.vhd:733, 750, 1021, 1362` | "skipping up to max_receptions frames" is off by one: at most `max_receptions` frames are received, the match included (bfm:1343); line 176 is a 164-character comment line inside wrapped text; the `'last_event <= now` guards do not say they exclude signals without any event (`'last_event = time'high`); `C_NO_CLOCK_MSG` names two different texts | Fix the wording, add the reasons, rename one constant | 0 | Applied |
| IA-14 | `use ieee.numeric_std.all` in 6 units | Unused (no `unsigned`/`signed`/`to_integer` anywhere); the official templates carry the same clauses (7 in SPI). The agent also listed `std_logic_1164` in `vvc_sb_pkg` (at line 21, not 273 as reported) | Remove, or keep for template parity | 6 | Not applied: kept for template parity (Q-34) |

## API or behaviour findings

| ID | Where | Finding | Simpler alternative | Lines saved | Cost to the user | Status |
|----|-------|---------|---------------------|------------:|------------------|--------|
| IA-07 | `xy2_vvc.vhd:460-466` vs `494-500` | Result routing exists 2× with different rules: a scan-head receive that timed out still goes to the scoreboard (an SB mismatch on top of the timeout alert); controller status goes there only if the frame was sent | One `route_result` procedure with one rule: `TO_SB` only when a frame was received/sent | 5 | Behaviour change: one fault gives one alert instead of two (as D-60 already does for framing errors); test alert counts may change | Applied: `route_result`, a receive without a frame sends nothing to the scoreboard (Q-31, D-82); test `scoreboard` extended |
| IA-17 | `vvc_methods_pkg.vhd:115-118, 252-274`; `vvc_cmd_pkg.vhd:43`; `xy2_vvc.vhd:448-451` | Error injection is copied from the shared config when the method is called; every other field, and UART, reads at execution. This takes `error_injection_at_call` (23 lines), its own `ALL_INSTANCES` rule, a command field and three comment paragraphs | Parameter `error_injection := C_XY2_NO_ERROR_INJECTION` on both transmit methods, or UART's read-at-execution | ~25 | Reverses D-32 (your decision of 2026-12-01: no extra call parameter, "set, call, set back" safe in queue order); ~25 testbench sites, design and docs | Not applied: D-32 kept (Q-32) |
| IA-18 | `xy2_vvc.vhd:80, 129-159, 834`; `vvc_methods_pkg.vhd:490-500` | The VVC re-implements private BFM rules: `C_NOTHING_RECEIVED` (= BFM's private `C_NO_RECEIVED_WORD`), the RAW-status check with another text, the frame-start condition, "axis in use", the received-to-axis-words conversion | Export from the BFM only `to_axis_words` and `C_XY2_NO_RECEIVED_WORD`; the rest via IA-02/IA-03 | 15–20 | Two new public names; no existing call changes. Change after approval of Phase 3 – VVC architecture (API preview) | Applied: `to_axis_words` and `C_XY2_NO_RECEIVED_WORD` public in `xy2_bfm_pkg` (Q-33, D-83) |

## Considered and kept

| Candidate | Where | Reason to keep |
|-----------|-------|----------------|
| Four case helpers `drive_channel`, `channel_value`, `drive_status`, `status_value` | `xy2_bfm_pkg.vhd:505-553` | One named field per line in the interface record (official convention); a record field cannot be indexed by axis |
| Three `if` blocks in `time_since_line_change` | `xy2_bfm_pkg.vhd:709-725` | `'last_event` needs a static signal name |
| `proc_call, msg, scope, config` repeated; 9-parameter `receive_frame`/`transmit_frame` | `xy2_bfm_pkg.vhd:765-1018` | Strings and signals cannot be bundled into a parameter record |
| `to_string(t_xy2_received_axis_words)` that only converts, and its alias | `xy2_bfm_pkg.vhd:1189`, `vvc_cmd_pkg.vhd:129` | The framework calls `to_string` of `t_vvc_result` through `vvc_cmd_pkg` |
| `no_terminate` signal as `terminate_loop` | `xy2_vvc.vhd:100, 844, 854` | Signal parameters have no defaults; `p_status` must not end on `terminate_current_command` |
| Two `set_global_vvc_transaction_info` overloads | `vvc_methods_pkg.vhd:221-237` | Same pattern as `bitvis_vip_avalon_mm` and `bitvis_vip_axistream` |
| `parent_msg_id_panel` block in every method; deprecated `gen_boolean`, `timeout` command fields; `init_xy2_if_signals(VOID)` | `vvc_methods_pkg.vhd`, `vvc_cmd_pkg.vhd`, `xy2_bfm_pkg.vhd:150` | Official template and UVVM conventions |
| `xy2_axis_words(x, y, z := NO_WORD)` | `xy2_bfm_pkg.vhd:181` | A conversion as a function; saves `AXIS_Z => C_XY2_NO_WORD` in every 2-axis aggregate |
| `xy2_controller_receive_status` next to `transmit_and_receive_status` | `vvc_methods_pkg.vhd:146` | A distinct operation (status of a repeat frame, no new words) |
| `receive_new_frame` | `xy2_vvc.vhd:337-378` | The BFM receive has no reference parameter; the VVC wraps it (shared timeout, one log) |
| Two `stream_no_request` assignments | `xy2_vvc.vhd:404-414` | One before a blocking fetch on an empty queue, one after a non-stream command; a single unconditional one would release `p_stream` a delta too early and insert a repeat frame |
| VVC prechecks that repeat BFM checks | `xy2_vvc.vhd:177-191, 529-533` | Without them the BFM returns at a frame boundary (hole in the stream) or `p_status` reports a frame late; only the texts are shared (IA-04) |
| `GC_NUM_AXES`, `GC_STATUS_ENABLED` next to the config fields | `xy2_vvc.vhd:44-47` | Structural, like SPI `GC_MASTER_MODE` (which lines are driven, `g_status` generate) |
| `NO_WORD` as "unused axis", "invalid argument" and "nothing received" | `xy2_vvc.vhd:313-319` | The BFM receive signature (UVVM convention) has no outcome output; the comment states the encoding |
| `make_word` as validator in `xy2_command`; `mismatch_text` called twice in expect | `xy2_bfm_pkg.vhd:1110-1116, 1339, 1345` | One range check and text; second call only on failure |
| `numeric_std` use clauses | 6 units | Template parity with the official VIPs (IA-14, Q-34) |
| Error injection copied at call time | `vvc_methods_pkg.vhd` `error_injection_at_call` | D-32: "set, call, set back" injects exactly one frame without an extra call parameter (IA-17, Q-32) |
| Two forms of "0 ns = no timeout" in the VVC | `xy2_vvc.vhd` `receive_new_frame`, `SCAN_HEAD_TRANSMIT_STATUS` | One passes a remaining timeout to the BFM (0 ns must stay "no limit"), the other waits itself (IA-11) |

## Size

Lines per file (script `evidence/stage5_5/vhdl_size.py`; signature = procedure/function headers and parameter lists):

| VIP | Total | Blank | Comment | Signature | Code |
|-----|------:|------:|--------:|----------:|-----:|
| `p2l2_vip_xy2` (audited) | 3123 | 267 | 516 | 560 | 1780 |
| `p2l2_vip_xy2` (after the fixes) | 3143 | 274 | 528 | 578 | 1763 |
| `bitvis_vip_spi` | 4431 | 373 | 714 | 1416 | 1928 |
| `bitvis_vip_uart` | 2551 | 372 | 552 | 238 | 1389 |

| `p2l2_vip_xy2` file | Total | Blank | Comment | Signature | Code |
|---------------------|------:|------:|--------:|----------:|-----:|
| `xy2_bfm_pkg.vhd` | 1406 | 90 | 179 | 341 | 796 |
| `xy2_vvc.vhd` | 870 | 84 | 135 | 50 | 601 |
| `vvc_methods_pkg.vhd` | 539 | 51 | 86 | 169 | 233 |
| `vvc_cmd_pkg.vhd` | 131 | 18 | 46 | 0 | 67 |
| `transaction_pkg.vhd` | 121 | 17 | 38 | 0 | 66 |
| `vvc_sb_pkg.vhd` | 33 | 5 | 18 | 0 | 10 |
| `vvc_context.vhd` | 23 | 2 | 14 | 0 | 7 |

After the fixes there are 17 code lines fewer but 20 lines more in total: the named association of the two
`transmit_frame` calls (+16 lines), the exported `to_axis_words` and `C_XY2_NO_RECEIVED_WORD`, the three VVC helpers
(`axis_in_use`, `bfm_config`, `receive_bfm_config`) and `route_result`, and the new comments (IA-13). Per file after
the fixes: `xy2_bfm_pkg.vhd` 1436, `xy2_vvc.vhd` 871, `vvc_methods_pkg.vhd` 528 (`evidence/stage5_5/size_after.md`).

Where the size comes from: the BFM's code (796 lines, SPI 668) is mostly the scan-head line checks (setup, hold,
period, gap; about 330 lines), not overloads (SPI's BFM size is 878 signature lines). The VVC's 601 code lines come
from the free-running stream (`p_sendck`, `p_stream`, about 200), `p_status` (about 45), `receive_new_frame` (about
40) and the role/precondition helpers (about 80, reduced by IA-04). The methods package is the size of UART's.

## Change history

| Rev | Date | Change | Approved |
|-----|------|--------|----------|
| 0.1 | 2026-12-09 | Audit of `43752bdc` by a separate agent, findings verified; score 78 | — |
| 0.2 | 2026-12-09 | Decisions Q-31…Q-34 applied: 11 internal findings and IA-07, IA-18 applied; IA-11, IA-14, IA-17 not applied, with reasons; score 89 | User, 2026-12-09 (Stage 5.5 approved) |
