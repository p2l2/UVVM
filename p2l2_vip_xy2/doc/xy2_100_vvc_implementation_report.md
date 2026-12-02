# XY2-100 VVC — Implementation and verification report

| Field | Value |
|-------|-------|
| Revision | 0.3 |
| State | Stage 5.2 – First testbench and regression script: regression runs on NVC (2 temporary test cases PASS) |
| Design | `xy2_100_vvc_design.md` rev 0.12 |
| Base | `p2l2_vip_xy2` @ `60db1397` |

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

Not yet created (later stages): `script/maintenance_script/test.py` and the testbenches (Stage 5.2), `doc/xy2_bfm.html`, `doc/xy2_vvc.html` (Phase 6 – Documentation).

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

The two temporary test cases are not in the test plan. They make the flow run before any behavior exists and are replaced by the planned test cases of increment 1 (`xy2_bfm_tb`) and increment 5a (`xy2_vvc_tb`, where SENDCK starts driving).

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

