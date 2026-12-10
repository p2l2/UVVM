# XY2-100 VVC — Implementation and verification report

| Field | Value |
|-------|-------|
| Revision | 0.19 |
| State | Phase 6 – Documentation: `doc/source/vip_xy2.rst` written and built (section 6). Change after approval of Phase 3 – VVC architecture, D-84 (section 7): full regression PASS on NVC and GHDL (31 test cases each), VSG 0 violations, 4 of 4 mutations detected. Release-audit fixes (section 8): full regression PASS on NVC, GHDL and Questa (31 test cases each), `.do` scripts PASS on Questa, VSG 0 violations, 4 of 4 mutations detected |
| Design | `xy2_100_vvc_design.md` rev 0.31 |
| Base | `p2l2_vip_xy2` @ `34bea9b2` (Stage 5.5 committed) + the Phase 6 files in section 6.1 + the D-84 changes in section 7.1; committed as `17cea422`, `2d9b179b`; + the release-audit fixes in section 8.1 (uncommitted) |

## 1. Skeleton

### 1.1 Generation

| Item | Value |
|------|-------|
| Generator | `uvvm_vvc_framework/script/vvc_generator/vvc_generator.py` (checkout above) |
| Run | from an empty scratch folder; answers on stdin: `xy2`, `y` (extended), `y` (scoreboard), `y` (Transaction Info), `n` (unwanted transaction detection), `1` (channels), `n` (multiple executors) — design 4.12 |
| Result | exit 0, no rejected answer, 7 files |
| Untouched output | `evidence/stage5_1_generator/output/`, with `gen.log` and `answers.txt` |

Applied after generation: the generator banner replaced by the Apache-2.0 header of `p2l2_vip_mdio` (design 4.2) in all 7 files; library `vip_xy2` → `p2l2_vip_xy2` in `vvc_context.vhd` (the only file naming it); `-- XY2` block with `C_XY2_VVC_CMD_STRING_MAX_LENGTH` and `C_XY2_VVC_MAX_INSTANCE_NUM` after Wishbone in `uvvm_util/src/adaptations_pkg.vhd` (D-53).

### 1.2 Inventory

| File | Source | `USER_INPUT` markers |
|------|--------|----------------------|
| `src/xy2_vvc.vhd` | generator | 5 (generics, ports, BFM-access check, BFM calls, `insert_delay` in clock periods) |
| `src/xy2_bfm_pkg.vhd` | generator | 11 (interface record, config record and defaults, procedures) |
| `src/vvc_methods_pkg.vhd` | generator | 5 (method declarations and bodies, operation lists for multicast/broadcast) |
| `src/vvc_cmd_pkg.vhd` | generator | 3 (command fields, defaults, `to_string` of the result) |
| `src/transaction_pkg.vhd` | generator | 4 (operations, size constants, base transaction fields and defaults) |
| `src/vvc_sb_pkg.vhd` | generator | 0 |
| `src/vvc_context.vhd` | generator | 0 |
| `LICENSE.TXT` | `p2l2_vip_mdio` | — |
| `README.TXT`, `CHANGES.TXT` | `bitvis_vip_spi` / `p2l2_vip_mdio` wording, XY2 content | — |
| `VERSION.TXT` | `1.0.0` | — |
| `.gitignore` | `bitvis_vip_spi` (unchanged) | — |
| `script/compile_src.do`, `script/compile_bfm.do`, `script/compile_order.txt`, `script/README.txt` | `bitvis_vip_spi`; changed only: copyright year 2026 (as `p2l2_vip_mdio`), library name, the two VIP file names | — |

28 markers in total. Each is replaced in the increment that implements its part; none is deleted before.

Not created by the generator: `script/maintenance_script/test.py` and the testbenches (Stage 5.2), `doc/xy2_bfm.html`, `doc/xy2_vvc.html` (Phase 6 – Documentation).

### 1.3 Compile check

Untouched skeleton (header and library name applied) compiled with NVC 1.23.1 through `script/multisim.sh` (`compile_component` for `uvvm_util`, `uvvm_vvc_framework`, `bitvis_vip_scoreboard`, `p2l2_vip_xy2`) into a scratch folder: **PASS** (exit 0). Only warnings: UVVM's `--relaxed` warnings (shared variables of non-protected type, non-static defaults), also for `shared_xy2_vvc_transaction_info`. Log: `evidence/stage5_1_generator/nvc_skeleton_compile.log`.

### 1.4 Differences to the architecture and to `bitvis_vip_spi`

| ID | Generator skeleton | Architecture / reference | Proposed resolution |
|----|--------------------|--------------------------|---------------------|
| S-1 | Port `clk : in std_logic`; no interface port | Design 5.2: only `xy2_vvc_if : inout t_xy2_if := init_xy2_if_signals(VOID)`; SENDCK is generated inside or sampled from the record | Follow the architecture: remove `clk` |
| S-2 | `GC_INSTANCE_IDX : natural` without default | Design 5.2 and SPI: `:= 1` | Follow the architecture |
| S-3 | Generic `GC_XY2_BFM_CONFIG`; no `GC_ROLE`, `GC_NUM_AXES`, `GC_STATUS_ENABLED` | Design 5.2: `GC_XY2_CONFIG` (SPI `GC_SPI_CONFIG`) and the three generics | Follow the architecture |
| S-4 | `t_vvc_config.inter_bfm_delay`, and the executor calls `insert_inter_bfm_delay_if_requested` | Design 4.1/D-35: field dropped. But the framework's `td_vvc_entity_support_pkg` reads the field, so the VIP does not compile without it (F-017) | Keep the field as `bitvis_vip_clock_generator` does ("required by the VVC Framework, not applicable for this VVC"); remove the call and the BFM-access timestamps from the executor (D-54) |
| S-5 | `t_vvc_config` has no `parent_msg_id_panel`; the command record and the method parameter have it | Design 4.1: kept in the config "as a framework field". The framework never reads it (F-018); SPI uses it for hierarchical VVCs; `p2l2_vip_mdio` omits it | Follow the generator and `p2l2_vip_mdio`: no config field; command field and method parameter stay (API preview 5.3) (D-55) |
| S-6 | Local constants in `transaction_pkg`: `C_VVC_CMD_DATA_MAX_LENGTH := 32`, `C_VVC_CMD_STRING_MAX_LENGTH := 300`, `C_VVC_MAX_INSTANCE_NUM` | SPI aliases `C_SPI_VVC_*` from `adaptations_pkg` | Alias `C_XY2_VVC_CMD_STRING_MAX_LENGTH` and `C_XY2_VVC_MAX_INSTANCE_NUM`; drop `C_VVC_CMD_DATA_MAX_LENGTH` (words are `t_xy2_word` records, no data width) |
| S-7 | `vvc_sb_pkg`: element `std_logic_vector(C_VVC_CMD_DATA_MAX_LENGTH - 1 downto 0)`, plus `vvc_sb_support_pkg` with `pad_xy2_sb` | Design 5.3: element `t_xy2_axis_words` (record, as `bitvis_vip_ethernet`) | Follow the architecture; remove `vvc_sb_support_pkg` and `pad_xy2_sb` (padding has no meaning for a record; `bitvis_vip_ethernet` has none) |
| S-8 | Executor blocks in `fetch_command_and_prepare_executor` on an empty queue | Design 4.8 / 4.13: idle action per frame | Follow the architecture, increment 5b |
| S-9 | No SENDCK process | Design 4.8: SENDCK process in the controller role | Follow the architecture, increment 5a |
| S-10 | `t_vvc_config` queue fields commented "DEPRECATED: will be removed in v3"; SPI has descriptive comments | The framework never reads these six fields (F-019), but every official VIP has them | Keep the fields with the generator's comments (D-56) |
| S-11 | `vvc_cmd_pkg` has a package body with a commented `to_string(t_vvc_result)`; SPI has no body | Design 5.3: `t_vvc_result` is the record `t_xy2_received_axis_words` | Keep the body and implement `to_string` for the result record (as `bitvis_vip_ethernet`) |
| S-12 | Transaction Info: `shared_xy2_vvc_transaction_info` with the global trigger | Design 5.4 ("as generated") | Keep the generator's form |

S-1 … S-3, S-6 … S-9, S-11, S-12 follow approved design sections. S-4, S-5 and S-10 were decided by the user (D-54…D-56, design rev 0.12).

## 2. First testbench and regression script

### 2.1 Files

| File | Content |
|------|---------|
| `script/maintenance_script/test.py` | Copied from `bitvis_vip_gpio`; changed only: the `print('Verify …')` line, the comment and the library name in the three `add_files` lines (diff below) |
| `tb/maintenance_tb/xy2_vvc_th.vhd` | `ti_uvvm_engine` and the three links of the test plan (A: instances 1–3, B: 4–5, C: 6–7) as `inout t_xy2_if` ports |
| `tb/maintenance_tb/xy2_vvc_tb.vhd` | Test sequencer with `GC_TESTCASE` dispatch; temporary test case `harness_startup` (all seven VVCs start, no line driven) |
| `tb/maintenance_tb/xy2_bfm_tb.vhd` | BFM testbench frame with `GC_TESTCASE` dispatch; temporary test case `interface_init` (`init_xy2_if_signals` releases every line) |

The two temporary test cases are not in the test plan. They make the flow run before any behavior exists. `interface_init` was replaced by the increment 1 test cases; `harness_startup` is replaced in increment 5a, where SENDCK starts driving.

`test.py` against `bitvis_vip_gpio`:

```
30c30
< print('Verify Bitvis VIP GPIO')
> print('Verify p2l2_vip_xy2')
40,42c40,42
< # Add GPIO VIP
< hr.add_files("../../src/*.vhd", "bitvis_vip_gpio")
< hr.add_files("../../../uvvm_vvc_framework/src_target_dependent/*.vhd", "bitvis_vip_gpio")
> # Add p2l2_vip_xy2 VIP
> hr.add_files("../../src/*.vhd", "p2l2_vip_xy2")
> hr.add_files("../../../uvvm_vvc_framework/src_target_dependent/*.vhd", "p2l2_vip_xy2")
44c44
< hr.add_files("../../tb/maintenance_tb/*.vhd", "bitvis_vip_gpio")
> hr.add_files("../../tb/maintenance_tb/*.vhd", "p2l2_vip_xy2")
```

### 2.2 Skeleton changes applied

| ID | Change |
|----|--------|
| S-1, S-2, S-3 | `xy2_vvc` entity as design 5.2: generics `GC_ROLE`, `GC_NUM_AXES`, `GC_STATUS_ENABLED`, `GC_INSTANCE_IDX := 1`, `GC_XY2_CONFIG`; port `xy2_vvc_if`; no `clk`. The three role generics are not used yet (increment 5a). |
| S-6 | `transaction_pkg`: `C_VVC_CMD_STRING_MAX_LENGTH` and `C_VVC_MAX_INSTANCE_NUM` alias the `adaptations_pkg` constants. `C_VVC_CMD_DATA_MAX_LENGTH` stays, marked, until the scoreboard element changes (S-7, increment 8). |
| — | `xy2_bfm_pkg`: public types, constants and `C_XY2_BFM_CONFIG_DEFAULT` of design 5.1/4.9, and `init_xy2_if_signals`. Word constructors, `to_string` and the procedures follow in increment 1; their markers stay. |

Not yet applied: S-4 (executor, increment 5a), S-7 (increment 8), S-8 (increment 5b), S-9 (increment 5a), S-11 (with the result type, increment 1/5a).

### 2.3 Results

| Run | Result | Evidence |
|-----|--------|----------|
| `python3 ../script/maintenance_script/test.py -s nvc` from `p2l2_vip_xy2/sim` (NVC 1.23.1, HDLRegression 1.6.0) | **PASS**: 2 of 2 (`xy2_bfm_tb.func.interface_init`, `xy2_vvc_tb.func.harness_startup`); all four libraries compiled | `evidence/stage5_2/regression_nvc.log`, tested state `evidence/stage5_2/tested_state.txt` |
| GHDL, Questa | NOT RUN (Stage 5.4) | — |

## 3. Increments

### 3.1 Feature status

| Feature | Implemented | Verified (NVC, GHDL) | Test cases |
|---------|-------------|----------------|------------|
| REQ-001 Axes (2/3, unused axes) | increment 1 (BFM), 5a (VVC: `GC_NUM_AXES`) | yes | `transmit_and_receive_word_types`, `invalid_word_arguments`, `transmit_and_receive`, `role_and_argument_errors` |
| REQ-002 Role per instance | increment 5a | yes | `role_and_argument_errors`, `sendck_generation` |
| REQ-006 VVC basics | increment 5a (queue, transmit/receive/expect commands, `fetch_result`); 5b (`await_completion` and `insert_delay` with a running stream); 6 (transmit to `ALL_INSTANCES`); 7 (status commands through the queue and the stream); 8 (Transaction Info per command, `TO_SB`, terminate of `insert_delay`, insert-gap, a waiting receive and a started frame, `flush_command_queue`, multicast and broadcast framework methods) | yes | `transmit_and_receive`, `role_and_argument_errors`, `continuous_stream`, `framework_methods`, `scoreboard` |
| REQ-010 SENDCK from time 0 | increment 5a | yes | `sendck_generation` |
| REQ-011 Clock configuration | increment 5a | yes | `sendck_generation` |
| REQ-003 Word types and constructors | increment 1 | yes | `transmit_and_receive_word_types`, `invalid_word_arguments` |
| REQ-012 Controller transmit | increment 1 | yes | `transmit_and_receive_word_types`, `back_to_back_transmits`, `transmit_without_clock` |
| REQ-013 Back to back | increment 1 (BFM), 5b (VVC: queued frames), 7 (VVC: also after status commands) | yes | `back_to_back_transmits`, `continuous_stream`, `status_commands` |
| REQ-014 Continuous stream | increment 5b (gaps before the stream, repeat frames of position words); 6 (injected errors never repeated, also while the setting stays in the configuration) | yes | `continuous_stream`, `error_injection` |
| REQ-020 Scan-head receive | increment 1 | yes | all BFM test cases |
| REQ-015 Parity error injection | increment 2 (BFM), 6 (VVC: copied at call time) | yes | `parity_error_injection`, `error_injection` |
| REQ-016 Type-bit error injection | increment 2 (BFM), 6 (VVC) | yes | `type_bits_error_injection`, `error_injection` |
| REQ-017 SYNC-length error injection | increment 2 (BFM), 6 (VVC, 3 axes) | yes | `sync_length_error_injection`, `error_injection` |
| REQ-018 Insert gap | increment 6 | yes | `insert_gap` |
| REQ-021 Expect | increment 2 | yes | `expect_match_and_mismatch` |
| REQ-022 Word-error alert | increments 2 and 4 (`'X'`/`'Z'` samples); 8 (severity from `shared_xy2_vvc_config` through the VVC) | yes | `parity_error_injection`, `type_bits_error_injection`, `transmit_raw_words`, `invalid_line_levels`, `scan_head_checks` |
| REQ-023 Scoreboard (`TO_SB`) | increment 8 (scan-head receive, also from a passive scan head; controller status); Stage 5.5 (a receive without a frame sends nothing, D-82) | yes | `scoreboard`, `status_commands` |
| REQ-025 Framing alert | increments 2 and 4 (SYNC `'X'`); 8 (severity through the VVC) | yes | `sync_length_error_injection`, `invalid_line_levels`, `scan_head_checks` |
| REQ-028 Receive timeout | increment 2; 8 (VVC receive without frames, and with `skip_unchanged_frames` counting the skipped frames) | yes | `receive_timeout`, `expect_match_and_mismatch`, `stream_reception` |
| REQ-031 Receiving from a stream: (a) skip in expect (`max_receptions`), (b) `skip_unchanged_frames` | (a) increment 2, 8 (through the VVC over a repeating stream); (b) increment 8 | yes | `expect_match_and_mismatch`, `stream_reception`, `scoreboard` |
| REQ-029 Synchronization to the next word | increment 1; 8 (VVC receive started inside a frame) | yes | `receive_started_mid_word`, `stream_reception` |
| REQ-033 Raw words | increment 1; 5b (not repeated, does not start the stream) | yes | `transmit_raw_words`, `continuous_stream` |
| REQ-004 Clock rates | increment 3 (BFM), 7 (VVC: 250 ns and 100 ns on link A, with status) | yes | `clock_rates`, `clock_reconfiguration` |
| REQ-024 Clock period check | increment 4; 8 (through the VVC, `NO_ALERT` and `WARNING`) | yes | `clock_period_check`, `scan_head_checks` |
| REQ-026 Setup/hold check | increment 4 | yes | `setup_hold_check` |
| REQ-027 Clock-stop check | increment 4 | yes | `clock_period_check` |
| REQ-032 Gap check | increment 4 (BFM), 6 (through the VVC, default on, `NO_ALERT`) | yes | `gap_check`, `insert_gap` |
| REQ-007 Status enable | increment 3 (BFM), 7 (VVC: status commands raise `TB_ERROR` with status disabled, status lines undriven, passive scan head) | yes | `status_transfer`, `transmit_status_without_receive`, `status_disabled` |
| REQ-019 Receive status | increment 3 (BFM: `xy2_controller_transmit_and_receive_status`), 7 (VVC: transmit-and-receive-status and receive-status, back to back), 8 (`TO_SB`) | yes | `status_transfer`, `clock_rates`, `status_commands`, `clock_reconfiguration`, `scoreboard` |
| REQ-030 Drive status | increment 3 (BFM: `default_status` in receive and expect), 7 (BFM `xy2_scan_head_transmit_status`; VVC status process with the default status in every frame, transmit-status for one frame, consecutive ones in consecutive frames) | yes | `status_transfer`, `clock_rates`, `transmit_status_without_receive`, `status_commands`, `clock_reconfiguration` |

### 3.2 Increment 1 – BFM transfer

**Source** (`src/xy2_bfm_pkg.vhd`): word constructors `xy2_position_16`, `xy2_position_18`, `xy2_command`, `xy2_raw`, `xy2_axis_words`; three `to_string`; `xy2_controller_transmit`; `xy2_scan_head_receive`. Private helpers in the body: `encode` (parity computed once), `decode`, `make_word`, `words_are_valid`, `drive_channel`/`channel_value` (record fields by axis), `deadline_after` and one `wait_for_sendck_edge` (rising or falling edge until a deadline), `receive_frame` (shared later with expect; only its search for bit 19 reacts to `terminate_loop`).

UVVM utilities considered and not used: `normalize_and_check` (a too long value would raise up to two TB_ERRORs with generic names instead of one naming the constructor); the `wait_num_rising_edge` family (no timeout, no terminate); `is_x` (does not flag `'H'`/`'L'`, which design 4.6 treats as not `'0'`/`'1'`). `check_clock_period_margin` is planned for the period check (increment 4).

Implementation choices:
- After a frame the transmit leaves SYNC `'0'` and the parity bit on the channels until the next transmit (D-59).
- The receive recognizes bit 19 as the first sample with SYNC high whose rising edge is less than `config.clock_period` old, i.e. SYNC rose after the previous sample. A receive started inside a word therefore skips it.
- A word with a bit other than `'0'`/`'1'` is returned as `RAW` already; the word-error alert for it follows in increment 4.

Design change: the constructors are `impure function` (D-58, design 5.1 rev 0.14).

**Testbench** (`tb/maintenance_tb/xy2_bfm_tb.vhd`): `p_controller` and `p_scan_head` synchronized with `await_barrier` (D-57); `p_controller` drives SYNC and the channels to `'0'` before its first frame (the BFM only drives them during a transmit, and `init_xy2_if_signals` leaves them `'Z'`); `p_sendck`; `p_recorder` stores per frame the rising SYNC time, SYNC-high and gap bits and the raw channel bits. Line patterns of every test word are written out by hand (type bits, data, parity).

| Test case | Result (NVC) |
|-----------|--------------|
| `transmit_and_receive_word_types` | PASS |
| `back_to_back_transmits` | PASS |
| `transmit_raw_words` | PASS |
| `receive_started_mid_word` | PASS |
| `invalid_word_arguments` | PASS (8 expected TB_ERRORs, each checked right after its call) |
| `xy2_vvc_tb.harness_startup` (temporary) | PASS |

Mutation (scratch copy): 18-bit positions sent with even instead of odd parity → 3 of 5 BFM test cases fail (`evidence/increment_1/mutation_parity_18_even.log`). The full mutation set runs in Stage 5.4.

Evidence: `evidence/increment_1/regression_nvc.log`, `evidence/increment_1/tested_state.txt`. Findings during the increment: F-021, F-022 (both known pitfalls); F-023, F-024: Questa 2025.3 crashed on a nested function in `to_string`, found by the user in a GUI run; the helper is now a private package-body function.

### 3.3 Increment 2 – BFM expect and error injection

**Source** (`src/xy2_bfm_pkg.vhd`):
- `xy2_controller_transmit` applies `config.error_injection`: word errors are applied in `encode` (type bits, then parity over the bits sent, then the inversion); the frame loop runs for `sync_high_bit_periods + 1` bits, cutting the word or adding `'0'` bits. A word error on a `RAW` axis raises `TB_ERROR` and sends nothing. The completion log says "with error injection" when it was set.
- `receive_frame` frames by SYNC (the frame ends at the first sample with SYNC low), raises the framing alert and returns the bits as sampled (D-60), or decodes and raises one word-error alert per axis (parity error, undefined type, bits other than `'0'`/`'1'`). It takes a deadline, so expect can share one timeout over several frames.
- `xy2_scan_head_expect`: timeout from the parameter or `config.timeout`; `TB_ERROR` for `max_receptions = 0` without timeout; compares the word (type and value) per axis; the mismatch alert lists every differing axis of the last frame.

**Test cases** (`xy2_bfm_tb`): `expect_match_and_mismatch`, `receive_timeout`, `parity_error_injection`, `type_bits_error_injection`, `sync_length_error_injection`. Expected alerts are counted right after the step that raises them; the expect steps also check that the alert comes after the frames and not at the timeout (F-025). `transmit_raw_words` now expects the three word-error alerts of its undefined words. `check_alerts` moved to the architecture so both role processes use it.

| Run | Result |
|-----|--------|
| NVC regression | **PASS**, 11 of 11 (`evidence/increment_2/regression_nvc.log`) |

Mutations (scratch copies, `evidence/increment_2/mutate.py`, one log each):

| Mutation | Detected by |
|----------|-------------|
| Type-bit error on an 18-bit position replaces bits 19..17 instead of bit 19 | `type_bits_error_injection` |
| `invert_parity` ignored | `parity_error_injection`, `type_bits_error_injection` |
| No framing check | `sync_length_error_injection` |
| Expect ignores `max_receptions` | `expect_match_and_mismatch` |
| Expect ignores its own timeout | `expect_match_and_mismatch`, `receive_timeout` |

### 3.4 Increment 3 – BFM status

**Source** (`src/xy2_bfm_pkg.vhd`):
- New `xy2_controller_transmit_and_receive_status`. Both transmit procedures share the private `transmit_frame`, which samples the status lines on the rising edges (status bit n with forward bit n + 1) and, for status, returns at the rising edge after the frame where status bit 0 is sampled. Status words are `RAW` on the axes in use, `NO_WORD` beyond. `TB_ERROR` and nothing sent with `status_enabled = false` (D-62) or a SYNC length other than 19.
- A transmit called at the time of a rising SENDCK edge starts on it (`at_rising_edge`, D-61), so frames after a status transmit stay back to back.
- `receive_frame` drives `config.default_status` with `status_enabled`: one bit per forward sample on the falling edge, bit 19 first, `'0'` after bit 0 in a too long frame, cut off when SYNC falls early; only the status lines of the axes in use. The lines keep the last bit between frames (D-63). Receive and expect raise `TB_ERROR` for a `default_status` word other than `RAW` on an axis in use and return at once.
- New private helpers `drive_status`, `status_value`, `default_status_is_valid`, `status_bit`, `sample_status`, `status_words`, `at_rising_edge`. They are package-level subprograms with explicit parameters, not nested ones (F-024).

**Testbench** (`xy2_bfm_tb`):
- The recorder now also samples the status lines on the rising edge after each forward sample, and stores a frame at the rising edge after its last sample (so status bit 0 is included).
- New `p_status_edge_check`: an alert if a status line changes anywhere other than on a falling SENDCK edge. It runs in every test case.
- `status_transfer`: status disabled (lines stay `'Z'`, transmit-and-receive-status raises `TB_ERROR` and sends nothing); 2 axes, back to back, with a different default status per frame (returned and recorded bit-exact, 20 periods between rising SYNC edges, `z_stat` stays `'Z'`); 3 axes; status in frames with SYNC 18 (cut off before bit 0) and 21 (`'0'` after bit 0); `TB_ERROR` for transmit-and-receive-status with SYNC 18 and for a non-`RAW` `default_status`.
- `clock_rates`: at 500, 250 and 100 ns, 3 axes with status, two back-to-back frames per rate: words and status bit-exact, frame spacing 20 periods. At 100 ns the scan head's `hold_time` is set to half the period, because the 10 MHz clock with 50 % duty cycle leaves only that.

| Run | Result |
|-----|--------|
| NVC regression | **PASS**, 13 of 13 (`evidence/increment_3/regression_nvc.log`, tested state `evidence/increment_3/tested_state.txt`) |

Mutations (scratch copies, `evidence/increment_3/mutate.py`, run by `evidence/increment_3/run_mutations.sh`, one log each):

| Mutation | Detected by |
|----------|-------------|
| Status bits driven bit 0 first | `status_transfer`, `clock_rates` |
| Status driven on the lines of unused axes | `status_transfer` |
| Transmit always waits for the next rising edge | `status_transfer`, `clock_rates` |
| Status bit 0 sampled on the falling edge where the frame ends | `status_transfer`, `clock_rates` |
| `status_enabled` not checked in transmit-and-receive-status | `status_transfer` |
| `default_status` not checked | `status_transfer` |

Findings during the increment: F-026 (testbench read a frame before the recorder had stored it).

### 3.5 Increment 4 – BFM timing checks

**Source** (`src/xy2_bfm_pkg.vhd`):
- `receive_frame` is now one loop over SENDCK edges and timed wakes, instead of waiting for falling edges only. The checks run while a receive or expect runs, in package-level helpers (no nested subprograms, F-024): `init_line_checks` (state at the call from the signal attributes; only real edges count, not `'Z'` → `'0'` at time 0), `check_period`, `check_clock_stop`, `check_setup`, `check_hold`, `track_sync_fall`, `check_gap`, `next_check_time`, `time_since_line_change`.
- Period: a period shorter than `clock_period - clock_period_margin` is checked at the rising edge; a too long period and a stopped clock give one alert when `clock_period + clock_period_margin` has passed, one resolution step after the limit (`std.env.resolution_limit`) so that an edge exactly at the limit is seen first (D-65).
- Setup at each falling edge from `'last_event` of SYNC and the channels in use; hold at `falling edge + hold_time` (or at the next falling edge), at most one of the two per edge.
- Gap: the falling SYNC transition is tracked at every wake, so a fall before the call counts; threshold `clock_period + clock_period_margin`.
- `'X'`/`'Z'`: a channel bit gives "Invalid line level" (word-error severity); SYNC other than `'0'`/`'1'` in a frame is a framing error.
- The declaration comment of `xy2_scan_head_receive` lists the checks.

**Testbench** (`xy2_bfm_tb`):
- New test cases `clock_period_check` (gap without clock alert, one long and one short period, both inside a 30 ns margin, stopped clock: alert between 1 ns before and 1 ns after one period, receive still ends at its timeout), `setup_hold_check` (data on the rising edge and a change 70 ns before the edge pass; 20 ns before on X, 70 ns after on Y, SYNC falling 20 ns before the edge fail; `NO_ALERT`), `gap_check`, `invalid_line_levels`, `transmit_without_clock`. The setup/hold values lie between the two limits, so swapped limits are noticed.
- `drive_frame_by_hand` drives `C_FRAME_A` without the BFM, with a late or `'X'` SYNC at the last bit; `change_one_period` changes one SENDCK period.
- The scan head uses `gap_severity => NO_ALERT` except in `gap_check`, because test steps leave gaps between frames.
- `check_alerts` now raises `TB_FAILURE` on a mismatch, and every step counts its alerts right after the BFM call, before checking the returned values (F-027).

| Run | Result |
|-----|--------|
| NVC regression | **PASS**, 18 of 18 (`evidence/increment_4/regression_nvc.log`, tested state `evidence/increment_4/tested_state.txt`) |

Mutations (scratch copies, `evidence/increment_4/mutate.py`, `run_mutations.sh`, one log each). The `earlier_` ones recheck the increment 2 and 3 mutations under the fixed alert counting:

| Mutation | Detected by |
|----------|-------------|
| No short-period check | `clock_period_check` |
| No clock-stop check | `clock_period_check` |
| Setup and hold limits swapped | `setup_hold_check` |
| No hold check | `setup_hold_check` |
| No gap check | `gap_check` |
| SYNC `'X'` not a framing error | `invalid_line_levels` |
| Transmit waits for SENDCK without limit | `transmit_without_clock` |
| 12 mutations of increments 2–3 (type bits, parity inversion, framing, expect, word-error alerts, status) | each by at least one test case, see the logs |

Not detected, and removed: tracking the SYNC fall at the call in addition to every wake; the first wake records the same fall, so the call was redundant.

Findings during the increment: F-027 (alert counting could be masked by the testbench's own failing checks), F-028 (time-0 edge and gaps between test steps), F-029 (a too long period never reaches the period check).

### 3.6 Increment 5a – VVC basics and SENDCK

**Source:**
- `src/xy2_vvc.vhd`: executor operations `CONTROLLER_TRANSMIT`, `SCAN_HEAD_RECEIVE`, `SCAN_HEAD_EXPECT`, each calling the BFM with `vvc_config.bfm_config` and raising `TB_ERROR` in an instance of the other role. Receive stores the result in the result queue or, with `TO_SB`, sends type and value of each word to `xy2_vvc_sb`. At start the executor sets `num_axes`/`status_enabled` from the generics and, in the controller role, drives SYNC and the channels in use to `'0'`. A run-time change of those two fields raises `TB_ERROR` when the next command starts and is set back (D-67). `insert_delay` with a number of cycles uses `clock_period` and raises `TB_ERROR` without delay if it is not above 0 ns (D-68). The generator's inter-BFM delay handling is removed (D-54). New `g_sendck`/`p_sendck`: `'0'` at time 0, clock values read at every rising edge, an invalid pair reported once and the last valid values kept; an invalid pair in `GC_XY2_CONFIG` falls back to `C_XY2_BFM_CONFIG_DEFAULT` (D-66). Private helpers `is_valid_clock`, `clock_to_string`, `to_axis_words`, `other_role_msg`. The executor calls `set_global_vvc_transaction_info`, whose body and `t_base_transaction` are still the generated stubs (5 `USER_INPUT` markers left, increment 8).
- `src/vvc_methods_pkg.vhd`: `xy2_controller_transmit`, `xy2_scan_head_receive`, `xy2_scan_head_expect` as in the API preview; package comment on role, SENDCK and the generics.
- `src/vvc_cmd_pkg.vhd`: command fields `words`, `max_receptions`; `t_vvc_result` = `t_xy2_received_axis_words`; `to_string` alias to the BFM package.
- `src/vvc_sb_pkg.vhd`: scoreboard element `t_xy2_axis_words` compared with `"="`; the generated `vvc_sb_support_pkg` (padding) is removed.
- `src/transaction_pkg.vhd`: the three operations; the generated `C_VVC_CMD_DATA_MAX_LENGTH` is removed. `src/xy2_bfm_pkg.vhd`: generator markers removed.

**Testbench** (`tb/maintenance_tb/xy2_vvc_tb.vhd`, three links in `xy2_vvc_th`):
- `sendck_generation`: SENDCK `'0'` at time 0, the first low phase from the generic, a change at time 0 from the first rising edge, idle lines `'0'` (channel Z only with 3 axes), the configured period and high time without commands, a change during a word from the next rising edge, invalid pairs (high time equal to the period, 0 ns): one `TB_ERROR` each and the last valid values stay, then valid again.
- `transmit_and_receive`: links A (2 axes) and B (3 axes), every word type and raw words, received with receive + `fetch_result` and with expect; expect mismatch alert; `max_receptions` and its own timeout passed to the BFM.
- `role_and_argument_errors`: commands of the other role, words that do not fit `num_axes`, run-time change of `num_axes` and of `status_enabled`, `insert_delay` with a number of cycles at a 1 µs period (3 µs) and at 0 ns (`TB_ERROR`, no delay).

| Run | Result |
|-----|--------|
| NVC regression | **PASS**, 20 of 20 (`evidence/increment_5a/regression_nvc.log`, tested state `evidence/increment_5a/tested_state.txt`, HEAD `a9fde8c0` + uncommitted files) |

Mutations (scratch copies, `evidence/increment_5a/mutate.py`, `run_mutations.sh`, one log each, summary in `mutation_summary.txt`): all 23 detected.

| Mutation | Detected by |
|----------|-------------|
| SENDCK reads the configuration at the falling edge as well | `sendck_generation` |
| Valid-clock check accepts a 0 ns high time / a high time equal to the period | `sendck_generation` |
| Invalid pair reported at every period / used anyway | `sendck_generation` |
| No role check in transmit / receive / expect (3 mutations) | `role_and_argument_errors` |
| Generics not applied at start | `sendck_generation`, `transmit_and_receive`, `role_and_argument_errors` |
| Run-time change not detected / only `num_axes` detected / not set back (3 mutations) | `role_and_argument_errors` |
| SYNC not driven `'0'` before the first frame; channel Z driven with 2 axes | `sendck_generation` |
| Receive result routing inverted (results go to the scoreboard, `fetch_result` finds none) | `transmit_and_receive`, `role_and_argument_errors` |
| Expect ignores `alert_level` / `max_receptions` / its timeout (3 mutations) | `transmit_and_receive` |
| `insert_delay` without the `clock_period` check / check allows 0 ns / default period used instead of the configured one (3 mutations) | `role_and_argument_errors` |
| Transmit words / expected words not copied into the command | transmit: all three VVC test cases; expect: `transmit_and_receive` |

Decisions in this increment: D-66 (SENDCK with an invalid pair) and D-67 (run-time change of `num_axes`/`status_enabled`), taken by Claude and approved by the user; D-68 (`clock_period` check in `insert_delay`, Q-22). Findings during the increment: F-030 (the template's `clock_period` check for `insert_delay` was dropped; found in the user's review).

### 3.7 Increment 5b – VVC continuous stream

**Source** (`src/xy2_vvc.vhd`):
- New process `p_stream` (controller role, own generate): drives SYNC and the channels, `'0'` from time 0. At every rising SENDCK edge it sends the frame the executor has requested, if any; otherwise one gap bit (SYNC and the channels in use `'0'`) before every axis in use has sent a position word, and one repeat frame of each axis's last position word afterwards, sent with the BFM transmit and a copy of the configuration without error injection and with `ID_NEVER` for the BFM logs. "Repeating …" is logged once (`id_for_bfm`) when repeating starts.
- Request handshake as in `p2l2_vip_pwm`: signal `slot_req` (`idx`, the command record, the BFM configuration read when the command executes) and `slot_ack` (`idx` of the last frame sent). `CONTROLLER_TRANSMIT` posts the request and waits for the acknowledge; Transaction Info is `IN_PROGRESS` from posting to the acknowledge.
- After a sent frame, `remember_positions` keeps the position words (not command or raw words); a frame the BFM rejects (words that do not fit `num_axes`) is not kept.
- Executor as generated: blocks on an empty queue, activity register and `executor_is_busy` handled by the framework procedures; `C_EXECUTOR_ID` back in the executor. `INSERT_DELAY` is the generated wait, with the `clock_period` check of D-68; the stream keeps running meanwhile. The interpreter no longer writes the activity register.
- The scan-head role is unchanged; its status process comes with increment 7.

**Testbench** (`tb/maintenance_tb/xy2_vvc_tb.vhd`):
- New line recorder for links A and B (`record_frames`, a concurrent procedure call per link): SYNC rise time, SYNC-high bits, gap bits and the bits per channel of each frame, in a ring buffer of 64 frames; helpers `frame`, `await_frame`, `await_frame_from`, `check_repeats`.
- `continuous_stream`: no frame before the first command; a rejected frame (`TB_ERROR`) and a frame with a raw word on X do not start the stream; channels `'0'` in the gap; a frame before the stream starts at the next rising edge; `await_completion` returns after the frame; the stream starts after a frame with a command word, and the first repeat frame carries X from that frame and Y from the frame before (line bits from the recorder, decoded words by scan-head expect); link B (3 axes) the same with commands on Y and Z; four queued frames, issued in the middle of a repeat frame, follow back to back, the first within one frame, the repeat frame after them exactly 4 × 20 periods after the first, and `await_completion` returns only after the last; `insert_delay` of 5 frame times plus a quarter bit period (ending in the low phase before a boundary) and of 60 cycles (ending on a falling edge) gives exactly 5 and 3 repeat frames, back to back, with the next frame at the following boundary; with an `insert_delay` as the last command, the repeat frames continue back to back at the boundary where it ends, also after `await_completion` has returned. The scan heads run with `gap_severity => NO_ALERT` during the two stream-start steps (F-032).
- `transmit_and_receive`: the expect with its own timeout uses scan head 7 on link C, because link B now streams and would deliver a non-matching repeat frame before the timeout.

| Run | Result |
|-----|--------|
| NVC regression | **PASS**, 21 of 21 (`evidence/increment_5b/regression_nvc.log`, tested state `evidence/increment_5b/tested_state.txt`, HEAD `943ed759` + uncommitted files) |

Mutations (scratch copies of the final files, `evidence/increment_5b/mutate.py`, `run_mutations.sh`, one log each, summary in `mutation_summary.txt`): 11 of 11 detected.

| Mutation | Detected by |
|----------|-------------|
| Command words repeated / raw words start the stream | `continuous_stream` |
| A rejected frame (words that do not fit `num_axes`) counts for the repeat frames | `role_and_argument_errors`, `continuous_stream` |
| The stream starts once X alone has a position | `continuous_stream` |
| Channels not driven `'0'` in gap bits | `continuous_stream` |
| `p_stream` does not take requests while repeating / takes them one frame late | `continuous_stream` |
| Executor does not wait for the frame's acknowledge | `transmit_and_receive`, `role_and_argument_errors`, `continuous_stream` |
| Frame sent with the default instead of the VVC's BFM configuration | `transmit_and_receive`, `continuous_stream` |
| `insert_delay` with a time / with cycles ignored | `continuous_stream` (cycles also `role_and_argument_errors`) |

Decisions in this increment: D-70 (`insert_delay` with cycles uses the configured `clock_period` also on a controller, Q-23 a); D-71 (stream process fed by requests, executor as generated; change after approval of Phase 3 – VVC architecture, approved 2026-12-03). Findings: F-031 (`await_completion` returned before a queued command ran), F-032 (gap alert in the first test run, testbench), F-033 (three mutations survived the first test version), F-034 (stream architecture without a precedent comparison).

### 3.8 Increment 6 – VVC error injection and gaps

**Source:**
- `vvc_cmd_pkg.vhd`: command fields `error_injection` (transmit, as in the configuration when the method was called) and `num_bit_periods` (insert gap). `transaction_pkg.vhd`: operation `CONTROLLER_INSERT_GAP`.
- `vvc_methods_pkg.vhd`: `xy2_controller_transmit` copies `bfm_config.error_injection` of the addressed instance into the command; with `ALL_INSTANCES` it sends none and raises one `TB_ERROR`, naming the first instance with error injection set (D-73). New `xy2_controller_insert_gap(num_bit_periods)`; method comments state the copy at call time and when a gap completes.
- `xy2_vvc.vhd`: the request to `p_stream` (`stream_req`/`stream_ack`, renamed from `slot_req`/`slot_ack`) carries a frame or a gap. The executor builds the request configuration from the VVC configuration with the command's error injection. `p_stream` runs a gap request with `send_gap`: SYNC and the channels `'0'` from the frame boundary, completing at the falling edge of the last gap bit (D-72), at once when `terminate_current_cmd` is active; repeating is logged again after a gap. Repeat frames keep using a copy without error injection. Insert-gap on a scan head raises the other-role `TB_ERROR`.

**Testbench** (`xy2_vvc_tb.vhd`):
- `error_injection`: link A, P inverted on Y, set before and set back right after the call, queued behind another frame so the configuration has been restored before it executes: one parity alert, the recorder shows only Y bit 0 inverted, the repeat frame after it correct. Type bits `010` on X with the setting kept for three repeat frames: one word-error alert, X bits 19..17 = `010` in the injected frame and `001` in every repeat frame. Link B (3 axes) SYNC high for 21 bit periods: one framing alert, 22 bits per axis (the word, then `00`), the repeat frame back to back and correctly framed. Transmit to `ALL_INSTANCES` with error injection set: one `TB_ERROR` plus the five rejections of the other instances (`C_ALL_INSTANCES_REJECTIONS`), frame sent without the inverted P; without error injection only the rejections.
- `insert_gap`: transmit, gap of 5, transmit: SYNC and channels `'0'` at the falling edge of each of the 5 gap bits, SYNC high at the next; recorder: 5 gap bits and exactly 25 periods between the rising SYNC edges; one gap alert from scan head 2 with the default configuration. A gap of 3 as the last command: repeat frames of the frame before it, back to back after the gap; no alert with `gap_severity => NO_ALERT`. Insert-gap on a scan head: `TB_ERROR`.

| Run | Result |
|-----|--------|
| NVC regression | **PASS**, 23 of 23 (`evidence/increment_6/regression_nvc.log`, tested state `evidence/increment_6/tested_state.txt`, HEAD `a20c748f` + uncommitted files) |

Mutations (`evidence/increment_6/mutate.py`, `run_mutations.sh`, one log each, `mutation_summary.txt`): 9 of 9 detected; one planned survivor.

| Mutation | Detected by |
|----------|-------------|
| Error injection read at execution instead of the copy / not copied at all | `error_injection` |
| Repeat frames use the configured error injection | `error_injection` |
| No `TB_ERROR` for `ALL_INSTANCES` with error injection set | `error_injection` |
| Gap length not stored / one bit short / gap completes at the rising edge (one bit long) | `insert_gap` |
| Channels not driven `'0'` in the gap | `insert_gap` |
| Gap request sent as a transmit | `insert_gap` |
| Gap ignores `terminate_current_cmd` | survives: terminate is tested in `framework_methods` (increment 8) |

Decisions in this increment: D-72 (insert-gap completes at the falling edge of its last gap bit), D-73 (one `TB_ERROR` for a multicast transmit with error injection), both taken during implementation and approved by the user on 2026-12-09. Findings: F-035 (no broadcast for VVC-specific methods; design wording corrected), F-036 (ambiguous string literal in `check_value`).

### 3.9 Increment 7 – VVC status

**Source:**
- `xy2_bfm_pkg.vhd`: new public procedure `xy2_scan_head_transmit_status` (D-74): drives a RAW status word per axis in one status frame with the timing of `xy2_scan_head_receive`, without sampling or checking the forward words. Called at the falling edge that samples bit 19, it drives that frame, otherwise the next; a frame with SYNC falling early cuts the status off; `config.timeout` and `terminate_loop` end the wait for a frame; `TB_ERROR`, nothing driven, with status disabled or a word other than `RAW`.
- `vvc_methods_pkg.vhd`: `xy2_controller_transmit_and_receive_status`, `xy2_controller_receive_status` and `xy2_scan_head_transmit_status` as in the API preview. `transaction_pkg.vhd`: the three operations. `vvc_cmd_pkg.vhd`: the `words` field also carries the status of a transmit-status (comment only, no new field).
- `xy2_vvc.vhd`, controller role: the status commands go through `p_stream` like a transmit; receive-status sends a repeat frame of the last positions and returns its status, `TB_ERROR` before the stream has started. The acknowledge carries the status, which the executor stores as the command's result. After a status frame, which returns at the next frame boundary, `p_stream` waits within that time step until the executor posts the next request or reports through `stream_no_request` that none follows (D-75), so queued frames stay back to back.
- `xy2_vvc.vhd`, scan-head role: new process `p_status` (only with `GC_STATUS_ENABLED`): status lines of the axes in use `'0'` from time 0; at every frame start it drives the status armed by a transmit-status, else `bfm_config.default_status`, with `xy2_scan_head_transmit_status`. An invalid default status raises `TB_ERROR` once until it changes, and no status frame is driven meanwhile. Transmit-status arms the next frame; while an earlier armed status has not gone out, it waits for its frame, at most `bfm_config.timeout`, `terminate_current_command` ends the wait (D-76). Receive and expect run with the status disabled in the BFM configuration, because `p_status` drives the status lines. Status commands on the other role, with status disabled, or with a word other than `RAW` raise `TB_ERROR`.

**Testbench:**
- `xy2_bfm_tb.vhd`, `transmit_status_without_receive`: status read back bit-exact by transmit-and-receive-status; the frame chosen by the time of the call; SYNC 18 cuts the status off before bit 0, SYNC 21 gives the status word followed by two `'0'` bits; timeout alert without frames and `terminate_loop`; `TB_ERROR` with status disabled and for a word other than `RAW`.
- `xy2_vvc_tb.vhd`, `status_commands`: status lines `'0'` before the first frame; receive-status before the stream has started raises `TB_ERROR`; link B (3 axes): a second transmit-status waits for the frame of the first, with timeout and terminate; link A: the default status in every frame; two transmit-status in consecutive frames, with the status commands and transmits back to back (20 periods between rising SYNC edges), and a scan-head receive during the frame of the second status receiving its frame while the controller reads that status bit-exact (F-041); a delay after a status command holds the positions with repeat frames, without a gap; a changed default status from the next frame on; an invalid default status raises `TB_ERROR` once until it changes; invalid status commands raise `TB_ERROR`.
- `status_disabled`: link C, controller status commands raise `TB_ERROR` and the scan head leaves the status lines `'Z'`; link A, the passive scan head 3 receives the same frames as scan head 2 and drives nothing.
- `clock_reconfiguration`: link A reconfigured to 250 ns and 100 ns, transmit-status before the expects (F-039); words and status received, no checker alerts.
- Waits for a rising SYNC edge are bounded by `C_AWAIT_TIMEOUT` (helper `await_sync_rise`), so a VVC that stops sending frames fails the test instead of hanging while SENDCK keeps simulation time running.

| Run | Result |
|-----|--------|
| NVC regression | **PASS**, 27 of 27 (`evidence/increment_7/regression_nvc.log`, tested state `evidence/increment_7/tested_state.txt`, HEAD `a0ba8615` + `tb/maintenance_tb/xy2_vvc_tb.vhd`) |

Mutations (`evidence/increment_7/mutate.py`, `run_mutations.sh`, one log each, `mutation_summary.txt`): 16 of 16 detected, all run on the final testbench.

| Mutation | Detected by |
|----------|-------------|
| After a status frame `p_stream` neither waits for the executor nor marks the frame boundary / does not wait for the executor | `status_commands`, `clock_reconfiguration` |
| Executor does not report an empty queue after a status frame | `status_commands`, `clock_reconfiguration` |
| Executor does not report a command that `p_stream` does not run | `status_commands` |
| Status of the frame not returned as the result | `status_commands`, `status_disabled`, `clock_reconfiguration` |
| Armed status ignored / armed status never marked as taken | `status_commands`, `clock_reconfiguration` |
| A second transmit-status replaces the first | `status_commands` |
| Wait for the earlier armed status not ended by terminate | `status_commands` |
| Invalid default status reported in every frame | `status_commands` |
| Status lines not `'0'` before the first frame | `status_commands` |
| Expect drives the status lines as well | `clock_reconfiguration` |
| Receive drives the status lines as well | `status_commands` |
| BFM transmit-status: frame-start rule ignored (always the next frame) | `transmit_status_without_receive`, `status_commands`, `status_disabled`, `clock_reconfiguration` |
| BFM transmit-status: frame not ended when SYNC falls | `transmit_status_without_receive`, `status_commands`, `clock_reconfiguration` |
| BFM transmit-status: `terminate_loop` ignored | `transmit_status_without_receive` |

Decisions in this increment: D-74 (public BFM procedure `xy2_scan_head_transmit_status`), D-75 (back to back after status frames), D-76 (a transmit-status waits for an earlier armed status), all a change after approval of Phase 2 – VVC features and Phase 3 – VVC architecture, approved by the user on 2026-12-09 (design rev 0.25). Findings: F-037 (private helper not visible to the VVC), F-038 (repeat frame after every status command), F-039 (transmit-status queued behind the expects, testbench), F-040 (unbounded SYNC waits hung a mutation run), F-041 (receive driving the status lines not detected).

### 3.10 Increment 8 – VVC reception, scoreboard and Transaction Info

**Source:**
- `vvc_methods_pkg.vhd`: `t_vvc_config` field `skip_unchanged_frames` (default `false`), described at `xy2_scan_head_receive`. The Transaction Info procedures fill the fields per command (design 5.4, D-77): the configuration overload at `IN_PROGRESS` and `COMPLETED`, the result overload with the received words or status at `COMPLETED`; reset to the default after each VVC command.
- `transaction_pkg.vhd`: `t_base_transaction` with `words`, `words_exp`, `status`, `error_injection`, `num_bit_periods`.
- `xy2_vvc.vhd`: the scan-head receive with `skip_unchanged_frames` runs `receive_new_frame`, a loop over the public BFM receive with the time left until the timeout from the command start, one log line with the number of frames skipped and one timeout alert (D-79). The reference is the frame of the last receive that returned one; a command executed with the option off clears it. The stream acknowledge carries the words of a receive-status repeat frame for the Transaction Info. `C_NO_STATUS` renamed to `C_NOTHING_RECEIVED`, since it now also stands for "no frame received".
- Terminology (D-80, D-81): "frame" replaces "word slot" in every comment, log and alert message and identifier of the source and the testbenches (`receive_frame`, `transmit_frame`, `send_repeat_frame`, `receive_new_frame`, `C_FRAME_TIME`, …); the option is `skip_unchanged_frames`.

**Testbench** (`xy2_vvc_tb.vhd`):
- Transaction Info recorder for controller A and scan head A (`record_transactions`, a copy of the record at every trigger pulse) and `check_transaction`.
- `stream_reception`: expect with `max_receptions = 0` over four positions held by repeat frames; receive with `skip_unchanged_frames`: the first receive returns the next frame, an expect between two receives does not change the reference, the repeat frames of a position are skipped; a receive after the option was off for a command has no reference; the skipped frames count against `bfm_config.timeout` (alert between 5 and 6 frame times after the start, nothing returned); a receive started inside a frame returns the next frame; link C without frames: receive times out with and without the option.
- `scoreboard`: receive with `TO_SB` on scan head 2 and the passive scan head 3, with `skip_unchanged_frames`, each of four positions matched once; controller transmit-and-receive-status and receive-status with `TO_SB`; a mismatch is reported and counted; a receive with `TO_SB` that times out leaves the counters unchanged (Stage 5.5).
- `scan_head_checks`: word-error severity `WARNING` and framing severity `NOTE` from `shared_xy2_vvc_config` (one alert each); link C at 400 ns against an expected 500 ns: no alert with `NO_ALERT`, `WARNING` alerts with `WARNING`.
- `framework_methods`: Transaction Info: two updates (`IN_PROGRESS`, `COMPLETED`) per command with the fields of design 5.4, none for repeat frames or default status frames, for four controller and three scan-head commands; `terminate_current_command` ends `insert_delay`, an insert-gap (the next frame follows after 20 to 41 gap bits instead of 100) and a waiting receive with and without `skip_unchanged_frames`, without alert; a frame that has started is sent completely; `flush_command_queue` removes queued frames and the stream keeps repeating back to back; multicast `insert_delay`/`await_completion` with `ALL_INSTANCES`, broadcast `insert_delay` and `terminate_all_commands` (F-042: the broadcast `await_completion` is not supported by current VVCs; the test awaits with `ALL_INSTANCES`).

| Run | Result |
|-----|--------|
| NVC regression | **PASS**, 31 of 31 (`evidence/increment_8/regression_nvc.log`, tested state `evidence/increment_8/tested_state.txt`, HEAD `d3088435` + uncommitted files) |

Mutations (`evidence/increment_8/mutate.py`, `run_mutations.sh`, one log each, `mutation_summary.txt`): 18 of 18 detected, including the survivor of increment 6 (terminate of a gap).

| Mutation | Detected by |
|----------|-------------|
| `skip_unchanged_frames` ignored / reference not updated | `stream_reception`, `scoreboard` |
| Reference kept after a command with the option off | `stream_reception` |
| Timeout restarts for every skipped frame / no timeout alert while skipping | `stream_reception` |
| Timeout alert for a terminated receive with the option | `framework_methods` |
| Received words / controller status not sent to the scoreboard with `TO_SB` | `scoreboard` |
| Transaction Info: words of a transmit, error injection read from the configuration instead of the command, gap length, expected words, armed status, received status, words of a receive-status repeat frame missing; `COMPLETED` of a receive not published; not reset after a command | `framework_methods` |
| Insert-gap ignores `terminate_current_cmd` | `framework_methods` |

Decisions in this increment: D-77 (Transaction Info content per command) and D-78 (no test for the log message of the repeat start), approved by the user on 2026-12-09; D-79 (receive loop for `skip_unchanged_frames`), taken during implementation and approved by the user on 2026-12-09; D-80 (term "frame") and D-81 (name `skip_unchanged_frames`), a change after approval of Phases 1–3 asked for by the user and approved on 2026-12-09. Findings: F-042 (broadcast `await_completion` not supported by current VVCs), F-043 (two test errors in the first `scoreboard` run).

## 4. Integration and verification

### 4.1 Shared files

Scope per design 9.2 (D-53); pattern from the `p2l2_vip_mdio` merge `f866382d`.

| File | Change | Verified with | Result |
|------|--------|---------------|--------|
| `uvvm_util/src/adaptations_pkg.vhd` | `-- XY2` block (Stage 5.1) | VIP compile, regression | PASS |
| `script/component_list.txt` | `p2l2_vip_xy2` appended | `script/compile_all.sh nvc` and `ghdl` into a scratch folder | PASS (both) |
| `misc/context/uvvm_all_context.vhd` | `library p2l2_vip_xy2; context p2l2_vip_xy2.vvc_context;` at the end | compile all, then `uvvm_support_context.vhd` and `uvvm_all_context.vhd` into `uvvm_context` | PASS (NVC, GHDL) |
| `release/code_conventions/uvvm.yaml` | `'XY2_VVCT'` in `case_exceptions` | VSG run (4.5), YAML parse | PASS |
| `versions.txt` | `p2l2_vip_xy2, version v1.0.0` at the end (matches `VERSION.TXT`) | review | PASS |
| `vhdl_ls.toml` | `p2l2_vip_xy2.files` block | TOML parse, review | PASS |
| `doc/source/index.rst`, `doc/source/vip_xy2.rst` | `vip_xy2.rst` after `vip_wishbone.rst` in the toctree; new page (Phase 6) | Sphinx build into a scratch folder | PASS, 0 warnings (section 6) |

### 4.2 Changes in this stage

| File | Change | Why |
|------|--------|-----|
| `src/xy2_vvc.vhd` | Parameter `reference` of `receive_new_frame` renamed `reference_frame` (comment rewrapped) | GHDL's `-Wall` warns about the AMS-VHDL reserved word, and HDLRegression fails a compile on any GHDL warning (F-044) |
| `src/xy2_vvc.vhd` | Separator comment before `end architecture` at indent 0 | VSG `comment_010` |
| `src/xy2_bfm_pkg.vhd` | Parameter colons of `check_hold` aligned | VSG `procedure_410` |
| `src/xy2_bfm_pkg.vhd` | `C_TYPE_BITS_LOW` replaces `C_FIRST_BIT - 2` (three places) | No magic numbers |
| `tb/maintenance_tb/xy2_bfm_tb.vhd` | `C_WORD_TYPES_3_AXES`, `C_STATUS_3_AXES`: one argument per line | VSG `constant_014` |
| `tb/maintenance_tb/xy2_vvc_th.vhd`, `xy2_vvc_tb.vhd` | Test-harness architecture `struct_vvc` renamed `struct` | VSG `architecture_025` (allowed names); `struct` as in most official harnesses (e.g. `uart_vvc_th`, `wishbone_th`, `axi_th`) |

None of these changes behavior. The mutation results of increments 1–8 still apply; no new mutations run.

### 4.3 Commands and results

Tested state: `evidence/stage5_4/tested_state.txt` (HEAD `02c9ad96`, `git status --short`, SHA-256 of all VIP source, testbenches, scripts and the shared files).

| Check | Command (from) | NVC 1.23.1 | GHDL 6.0.0 | Questa 2025.3 |
|-------|----------------|------------|------------|---------------|
| Compile all | `bash script/compile_all.sh <sim> <scratch>` (repo root) | PASS (`compile_all_nvc.log`) | PASS (`compile_all_ghdl.log`) | NOT RUN |
| Context | `nvc -a --relaxed` / `ghdl -a -frelaxed` of `uvvm_support_context.vhd uvvm_all_context.vhd` into `uvvm_context` | PASS (`context_nvc.log`) | PASS (`context_ghdl.log`) | NOT RUN |
| Full regression | `python3 ../script/maintenance_script/test.py -s <sim>` (`p2l2_vip_xy2/sim`) | PASS 31/31 (`regression_nvc.log`) | PASS 31/31 (`regression_ghdl.log`) | NOT RUN |
| `.do` scripts (`compile_src.do`, `compile_bfm.do`) | run by `test.py` with Questa only | NOT APPLICABLE | NOT APPLICABLE | see section 8 |

Questa ran once at the very end (user, 2026-12-09), in Phase 7 – Release-readiness audit: see section 8.

Notes:
- NVC's compile of the VIP gives two `--relaxed` warnings (non-static default `shared_msg_id_panel`, non-protected `shared_xy2_vvc_transaction_info`), the same pattern as every official VIP.
- GHDL: every test reports `sim_errors=31, sim_warnings=0` and PASS. The 31 lines are the UVVM license banner, printed by `report note` to stderr, which HDLRegression counts as error lines (F-045). The result itself comes from the line `>> Simulation SUCCESS: No mismatch between counted and expected serious alerts`, present in every test.

### 4.4 Code and comments

| Check | Result |
|-------|--------|
| References to workflow documents (`REQ-`, `D-`, `F-`, `Q-`, `U-`, `§`, "spec", "increment n", "arch") in `src/`, `tb/`, `script/` | none |
| Generator placeholders (`USER_INPUT`, `TODO`, `FIXME`) | none |
| Test case names | 31 descriptive `GC_TESTCASE` names, no numbered IDs |
| Magic numbers in the source | `C_FIRST_BIT - 2` replaced (4.2); remaining literals are bit levels, loop starts, field widths in named constants, configuration defaults, and the framework's `-1` marker for `insert_delay` with a time |

### 4.5 Lint

VSG 3.29.0 with `evidence/stage5_4/uvvm_vsg329.yaml`: a copy of `release/code_conventions/uvvm.yaml` without the rules `file_500`, `interface_incomplete_type_declaration_501`, `type_mark_500`, which VSG 3.29 does not know (the shared file is unchanged apart from `XY2_VVCT`). Run over all 7 source files and 3 testbench files: every file reached "Phase 7 of 7", **0 violations** (`evidence/stage5_4/vsg.log`). The first run found 8 violations in 4 files, fixed per 4.2 (F-046).

### 4.6 How to review manually

Test cases that show best that the VVC works (all `xy2_vvc_tb`; link A: controller 1, scan head 2, passive scan head 3, 2 axes; link B: controller 4, scan head 5, 3 axes):

| Test case | What is visible in the waveform / log |
|-----------|----------------------------------------|
| `transmit_and_receive` | `link_a`/`link_b`: SENDCK from time 0, SYNC high for 19 bit periods and low for one, 20 bits per channel changing on rising SENDCK edges; every word type; the scan heads return the same words |
| `continuous_stream` | SYNC and channels `'0'` until every axis has sent a position, then the frames back to back and afterwards repeat frames of the last positions. Log line to look for: `Repeating (X: …, Y: …) until the next command` (`ID_BFM`, scope `XY2_VVC,1`/`XY2_VVC,4`), written once by `p_stream` when the repeat starts |
| `status_commands` | `x_stat`/`y_stat`/`z_stat` change on falling SENDCK edges, half a period after the forward bit; status commands stay back to back with the transmits (20 periods between rising SYNC edges) |
| `insert_gap` | SYNC low for exactly N + 1 bit periods between two frames; the next frame starts on a rising edge |
| `stream_reception` | receive with `skip_unchanged_frames`: the log line `xy2_scan_head_receive()=> (X: …, Y: …), <n> repeated frames skipped.` once per returned position, not one line per frame |

Run one test with a waveform (NVC and GHDL have no GUI here; `test.py` empties `sim/` after a passing run, so its output and any waveform are gone afterwards):

```
bash p2l2_vip_xy2/doc/evidence/stage5_4/wave_nvc.sh continuous_stream                     # xy2_vvc_tb
bash p2l2_vip_xy2/doc/evidence/stage5_4/wave_nvc.sh status_transfer xy2_bfm_tb            # BFM testbench
gtkwave /tmp/xy2_wave/continuous_stream.fst
```

The script (from the repository root or anywhere in it) compiles all of UVVM with `compile_all.sh nvc` into the output folder (default `/tmp/xy2_wave`), compiles the testbenches, runs the test with `--wave … --include='*'` (all signals, including VVC-internal ones) and keeps the log `nvc/<test case>_Log.txt`. Tried for `continuous_stream` and `status_transfer`: PASS, waveform written. With Questa, `python3 ../script/maintenance_script/test.py -s modelsim -tc xy2_vvc_tb.func.<test case> -g` from `p2l2_vip_xy2/sim` (not tried).

Signals for the wave window:
- Lines: `/xy2_vvc_tb/link_a`, `/xy2_vvc_tb/link_b`, `/xy2_vvc_tb/link_c` (records with `sendck`, `sync`, `channel_x`, `channel_y`, `channel_z`, `x_stat`, `y_stat`, `z_stat`).
- Controller stream: `/xy2_vvc_tb/i_test_harness/i_controller_a/stream_req` (frame the executor hands over), `stream_ack` (`idx` of the frame taken, received status), `stream_no_request`.
- Scan-head status: `/xy2_vvc_tb/i_test_harness/i_scan_head_a/status_req`, `status_taken`.
- Executor: `…/i_controller_a/executor_is_busy`, `last_cmd_idx_executed`, `terminate_current_cmd`.

### 4.7 Open and not verified

- Questa: compile, regression and the `.do` scripts ran in Phase 7 – Release-readiness audit (section 8).
- Implementation audit: done, see section 5 and `xy2_100_vvc_implementation_audit.md`.

## 5. Implementation audit fixes

The audit (`xy2_100_vvc_implementation_audit.md`, rev 0.2) and the user's decisions of 2026-12-09 (Q-31…Q-34) decide
what changed. Tested state: `evidence/stage5_5/tested_state.txt` (HEAD `43752bdc` + the changes below).

### 5.1 Changes

| File | Change | Finding |
|------|--------|---------|
| `src/xy2_bfm_pkg.vhd` | `C_XY2_NO_RECEIVED_WORD` and `to_axis_words` public; `to_string` of received words uses `to_axis_words` | IA-18, IA-02 (D-83) |
| `src/xy2_bfm_pkg.vhd` | `raw_words` (was `status_words`) also builds the words of a frame with a framing error; `receive_frame` calls `at_frame_start` | IA-01, IA-03 |
| `src/xy2_bfm_pkg.vhd` | `transmit_frame`: one exit path for a missing SENDCK edge; named association at the `transmit_frame` and `check_hold` calls; `injection_note` for both transmit logs | IA-08, IA-09, IA-10 |
| `src/xy2_bfm_pkg.vhd` | Comments on the `'last_event` guards; `C_TIMEOUT_MSG` in `xy2_scan_head_transmit_status` (was a second `C_NO_CLOCK_MSG`) | IA-13 |
| `src/xy2_vvc.vhd` | `command_error`: one validity check (role, status channels, SYNC length, RAW status) before the `case`, evaluated once per command | IA-04, IA-05 |
| `src/xy2_vvc.vhd` | `route_result`: one result routing; `TO_SB` only for a received frame | IA-07 (D-82) |
| `src/xy2_vvc.vhd` | `axis_in_use`, `bfm_config`, `receive_bfm_config` replace the inline forms; local copy of `to_axis_words` removed; `C_NOTHING_RECEIVED` from `C_XY2_NO_RECEIVED_WORD` | IA-03, IA-06, IA-02 |
| `src/xy2_vvc.vhd` | `p_sendck`: `take_clock` checks both the generic and the run-time pair; the comment gives the reason for the first low phase. Alert text now "Invalid SENDCK configuration in GC_XY2_CONFIG/bfm_config: …; using …" | IA-12 |
| `src/vvc_methods_pkg.vhd` | Local `to_words` removed (uses `to_axis_words`); `max_receptions` comment corrected; long comment line wrapped; receive comment states the `TO_SB` rule | IA-02, IA-13, D-82 |
| `tb/maintenance_tb/xy2_vvc_tb.vhd` | `scoreboard`: a receive with `TO_SB` that times out leaves the counters unchanged. `status_commands`: receive-status before the stream with `TO_SB` sends nothing. `role_and_argument_errors`: repeat frames keep `GC_NUM_AXES` while `num_axes` is changed between commands | D-82; mutation survivors |

Not changed: IA-11 (F-050), IA-14 (Q-34), IA-17 (Q-32, D-32).

### 5.2 Commands and results

| Check | NVC 1.23.1 | GHDL 6.0.0 | Questa 2025.3 |
|-------|------------|------------|---------------|
| Full regression, `python3 ../script/maintenance_script/test.py -s <sim>` from `p2l2_vip_xy2/sim` | PASS 31/31 (`evidence/stage5_5/regression_nvc.log`) | PASS 31/31 (`evidence/stage5_5/regression_ghdl.log`) | NOT RUN |
| VSG 3.29.0 with `evidence/stage5_4/uvvm_vsg329.yaml`, 7 source and 3 testbench files | 0 violations (`evidence/stage5_5/vsg.log`) | | |

The first regression run was started from `script/maintenance_script`, which left an HDLRegression output folder
there and broke the first mutation run (F-049); the folder was removed and every run since starts from `sim/`.

### 5.3 Mutation checks

`evidence/stage5_5/mutate.py`, `run_mutations.sh`, one log per mutation, `mutation_summary.txt`. 17 mutations aimed at
the restructured code, on scratch copies with NVC: **16 detected**.

| Mutation | Detected by |
|----------|-------------|
| A timed-out receive is sent to the scoreboard | `scoreboard` |
| Controller status routed to the scoreboard although no frame was sent | `status_commands` (test added after the first run, where it survived) |
| Role check missing for controller / scan-head commands | `role_and_argument_errors`, `error_injection`, `insert_gap`, `status_commands` |
| Status-channel check missing for transmit-status; RAW check missing | `status_disabled`; `status_commands` |
| Receive keeps `status_enabled`; `axis_in_use` off by one | 3 and 11 test cases |
| `num_axes` not forced in the BFM configuration | `role_and_argument_errors` (test added after the first run, where it survived) |
| Invalid clock pair taken; rejected pair not remembered | `sendck_generation` |
| Framing error returns nothing; frame start without the SYNC-rise condition | 2 and 6 test cases |
| Missing-edge alert silent; last-bit wait skipped | `transmit_without_clock`; 12 test cases |
| Received status missing in Transaction Info | `framework_methods` |
| **Survives:** an invalid stream command does not report "no request" to `p_stream` | Equivalent: whatever follows an invalid command reports in the same time step (the next fetch of a non-stream command, a valid request, or the empty-queue check at the top of the executor loop), so `p_stream` never waits past that time step. The clause stays as the explicit statement of the rule |

## 6. Documentation

### 6.1 Files

| File | Content |
|------|---------|
| `doc/source/vip_xy2.rst` (new) | "P2L2 VIP XY2-100", layout of `vip_gpio.rst`/`vip_spi.rst`/`vip_mdio.rst`: BFM (signal record, types, constants, configuration record, 6 procedures and functions, word functions, local overloads, compilation), Additional Documentation (protocol summary, protocol checks, error injection, terms), VVC (generics, signals, configuration and status record, 7 methods, activity watchdog, Transaction Info, scoreboard, compile order, SENDCK generation, continuous stream, status channels, error injection) |
| `doc/source/index.rst` | `vip_xy2.rst` after `vip_wishbone.rst` |
| `p2l2_vip_xy2/doc/xy2_bfm.html`, `xy2_vvc.html` (new) | Redirects to `vip_xy2.html#bfm` / `#vvc`, copied from `bitvis_vip_spi/doc/` with the names changed. They point into the tracked `doc/build/html/`, which is not rebuilt here (upstream's "html gen" commit does that after a merge, as `5dcf5a2a` did for MDIO), so they resolve only after that commit |

Not documented, as in the official VIP documentation: the parameter `parent_msg_id_panel` (for parent HVVCs only) and
`set_global_vvc_transaction_info`/`reset_vvc_transaction_info` (framework internals, described in `vvc_framework.rst`).
`data_routing` after `msg` (design 4.13) is stated in the VVC method notes.

### 6.2 Commands and results

Tested state: `evidence/phase6/tested_state.txt` (HEAD `34bea9b2` + the Phase 6 files + the D-84 changes, hashes of
the rst, the index, the VIP source and the check scripts). The checks below were rerun after D-84 (section 7).

| Check | Command | Result |
|-------|---------|--------|
| Sphinx build | `make html BUILDDIR=<scratch>` in `doc/` | PASS, 0 warnings; baseline before the change 0 warnings (`sphinx_baseline.log`, `sphinx_build.log`); tracked `doc/build/` unchanged |
| API coverage | `python3 evidence/phase6/api_coverage.py` | PASS, 22 of 22 public subprograms and overloads: object class, name, direction and type of every parameter, optional parameters, return type (`api_coverage.log`) |
| API-coverage self-check | 8 scratch copies of the rst, one seeded error each (parameter type, direction, class, missing brackets, function parameter type, return type, missing section, `init_xy2_if_signals` return type) | all 8 detected (`seeded_checks.log`) |
| Example coverage | `python3 evidence/phase6/check_doc_examples.py` | PASS, 22 example blocks (16 `-- Examples:` blocks, 6 literal blocks), 86 of 86 code lines in the doc-examples testbench (`check_doc_examples.log`); a seeded change in each kind of block detected |
| Doc-examples testbench | `bash evidence/phase6/run_doc_examples.sh <sim>` | NVC PASS, GHDL PASS: compile, run, 0 alerts, scoreboard 2 matches per instance (`doc_examples_nvc.log`, `doc_examples_ghdl.log`); Questa PASS (section 8) |

The doc-examples testbench `evidence/phase6/xy2_doc_examples_tb.vhd` runs every example in one scenario: a BFM link
(controller and scan-head process, SENDCK from `clock_generator`) and a VVC link (instances 1 and 2 as in the
instantiation example). The rendered page is kept in `evidence/phase6/html/vip_xy2.html`.

### 6.3 Documentation and code

Reading the draft back against the source found three statements that were less exact than the code (F-054); they were
reworded. At the user's request, the page was then rewritten in shorter, simpler sentences, without changing what it
states; the frame start is defined once in the protocol summary and used for every statement about which frame a
procedure takes. No code/specification mismatch was found, and no code was changed in this phase.

## 7. Change after approval: clock-configuration check (D-84)

Change after approval of Phase 3 – VVC architecture, from a user question about the clock fields in `bfm_config`
(F-055).

### 7.1 Changes

| File | Change |
|------|--------|
| `src/xy2_bfm_pkg.vhd` | Private `clock_config_is_valid`: `TB_ERROR` for `clock_period <= 0 ns` or `clock_period_margin < 0 ns`; called first in `xy2_scan_head_receive`, `xy2_scan_head_expect` and `xy2_scan_head_transmit_status`, which then return at once. Declaration comments name the new `TB_ERROR` |
| `src/xy2_vvc.vhd` | `receive_new_frame` (receive with `skip_unchanged_frames`) raises its timeout alert only after a real timeout, not when the BFM rejected the call at once |
| `tb/maintenance_tb/xy2_bfm_tb.vhd` | `clock_period_check`: receive, expect and transmit-status with `clock_period` 0 ns and with `clock_period_margin` -1 ns, each `TB_ERROR`, return at once, status lines not driven |
| `tb/maintenance_tb/xy2_vvc_tb.vhd` | `stream_reception`: VVC receive with `skip_unchanged_frames` and `clock_period` 0 ns raises only `TB_ERROR` and completes at once |
| `doc/source/vip_xy2.rst` | The new `TB_ERROR` in the three scan-head BFM procedures |

### 7.2 Commands and results

Tested state: `evidence/change_f055/tested_state.txt` (HEAD `34bea9b2` + uncommitted files; VIP source and
testbenches hashed).

| Check | Command | Result |
|-------|---------|--------|
| Regression NVC | `python3 ../script/maintenance_script/test.py -s nvc` in `sim/` | PASS, 31 of 31 (`evidence/change_f055/regression_nvc.log`) |
| Regression GHDL | `python3 ../script/maintenance_script/test.py -s ghdl` in `sim/` | PASS, 31 of 31 (`evidence/change_f055/regression_ghdl.log`) |
| VSG | VSG 3.29.0 with `evidence/stage5_4/uvvm_vsg329.yaml`, 7 source and 3 testbench files | 0 violations (`evidence/change_f055/vsg.log`) |
| Mutations | `bash evidence/change_f055/run_mutations.sh <scratch>` (NVC) | 4 of 4 detected: check removed (`clock_period_check`, `stream_reception`), margin part removed, transmit-status check removed (`clock_period_check`), false timeout alert back (`stream_reception`) (`mutation_summary.txt`) |
| Documentation | Sphinx, API coverage, example coverage, doc-examples testbench (section 6.2) | PASS: 0 warnings, 22 of 22, 86 of 86, NVC and GHDL PASS |
| Questa | — | see section 8 |

## 8. Release-audit fixes

Fixes of the Phase 7 – Release-readiness audit findings (`xy2_100_vvc_release_audit.md`), user decision 2026-12-10:
fix all; A-05 in code (D-85, change after approval of Phase 3 – VVC architecture); A-06 and A-10 kept.

### 8.1 Changes

| File | Change | Finding |
|------|--------|---------|
| `src/xy2_vvc.vhd` | `p_status` and `p_stream` copy the request signal into a process variable before the BFM call, so the BFM never reads a signal that changes while it waits | A-01 (F-056) |
| `script/compile_bfm.do` | Compiles `xy2_bfm_pkg.vhd` instead of `spi_bfm_pkg.vhd` | A-02 (F-057) |
| `src/xy2_bfm_pkg.vhd` | New field `clock_started` in the line-check state: the clock-stop limit is armed only if SENDCK changed before the call or at its first rising edge; declaration comment of the receive procedure | A-05 (D-85) |
| `src/xy2_bfm_pkg.vhd` | Comment of the frame loop: the deadline also ends a started frame | A-09 |
| `tb/maintenance_tb/xy2_bfm_tb.vhd` | `setup_hold_check`: changes exactly at setup_time and hold_time (no alert) and 1 ns inside them (alert); `gap_check`: a gap of one bit period (SYNC low for two) raises the alert; `clock_period_check`: SENDCK starts 10 periods after the receive call, no clock alert, the first frame is received | A-03, A-05 |
| `doc/source/vip_xy2.rst` | Note on when the protocol checks run and how to keep a link checked; clock check before SENDCK starts; parity error and expect/scoreboard; faster clocks and hold_time; TB_ERROR for an invalid GC_XY2_CONFIG; vector width of the word functions; link to the frame boundary; parity rule with replaced type bits | A-04, A-05, A-07, A-08 |

A-01 has no NVC/GHDL test of its own: both simulators copy the parameter, and Questa's `status_commands` is the
test that fails without the fix (`evidence/phase7/questa_status_commands/`, probe `evidence/phase7/a01_probe.diff`).

### 8.2 Commands and results

Tested state: `evidence/phase7/remediation/tested_state.txt` (HEAD `2d9b179b` + the files of 8.1). Questa ran in a
copy of the tracked tree in a scratch folder with equal hashes.

| Check | NVC 1.23.1 | GHDL 6.0.0 | Questa 2025.3 |
|-------|-----------|-----------|---------------|
| Regression, `test.py` from `sim/` | PASS 31/31 (`regression_nvc.log`) | PASS 31/31 (`regression_ghdl.log`) | PASS 31/31 (`regression_questa.log`) |
| `.do` scripts (run by `test.py`) | NOT APPLICABLE | NOT APPLICABLE | PASS ("TCL script test completed") |
| `compile_all` | PASS (doc-examples run) | PASS (doc-examples run) | PASS (`compile_all_questa.log`, 0 errors) |
| Doc-examples testbench | PASS | PASS | PASS (`doc_examples_*.log`) |
| Traceability (`evidence/phase7/traceability.py`) | 31 of 31 | 31 of 31 | 31 of 31, no gaps |

| Check | Result |
|-------|--------|
| VSG 3.29.0, 7 source and 3 testbench files | 0 violations, all files reached Phase 7 of 7 (`vsg.log`) |
| Mutations, `bash evidence/phase7/remediation/run_mutations.sh <scratch>` (NVC) | 4 of 4 detected: clock-stop check before SENDCK started (`clock_period_check`), setup limit halved, hold limit halved (`setup_hold_check`), gap threshold doubled (`gap_check`) (`mutation_summary.txt`) |
| Sphinx `make html BUILDDIR=<scratch>` | PASS, 0 warnings (`sphinx_build.log`); tracked `doc/build/` unchanged |
| API coverage, example coverage | 22 of 22, 86 of 86 (`api_coverage.log`, `check_doc_examples.log`) |

All logs in `evidence/phase7/remediation/` unless named otherwise.
