# XY2-100 VVC — Design

| Field | Value |
|-------|-------|
| Revision | 0.31 |
| Status | Use cases, Scope, Features, Architecture, API preview, Use-case walkthrough: approved rev 0.8 (Phase 3 – VVC architecture, 2026-12-02). Test plan, Increments, Integration checklist: approved rev 0.10 (Phase 4 – Testbench architecture, 2026-12-02); increment 5 split and shared-file timing approved rev 0.11 (Phase 5 start, 2026-12-02); config-record corrections from the skeleton comparison approved rev 0.12 (Stage 5.1, 2026-12-02). Increment 5b decisions (rev 0.22) and the stream and status processes (rev 0.23, change after approval of Phase 3 – VVC architecture) approved 2026-12-03. Increment 6 decisions and wording correction (rev 0.24) approved 2026-12-09. Status-frame BFM procedure, back to back after status frames and consecutive status commands (rev 0.25, change after approval of Phase 2 – VVC features and Phase 3 – VVC architecture) approved 2026-12-09. Transaction Info content per command, the log check in `framework_methods` (rev 0.26) and the receive loop for `skip_unchanged_frames` (rev 0.27), increment 8, approved 2026-12-09. Term "frame" and option `skip_unchanged_frames` (rev 0.28, change after approval of Phases 1–3) approved 2026-12-09. Audit changes D-82, D-83 (rev 0.29, change after approval of Phases 2–3) approved 2026-12-09. Clock-configuration check of the scan-head BFM procedures (rev 0.30, change after approval of Phase 3 – VVC architecture, D-84) approved 2026-12-10. Clock-stop check only after SENDCK has started (rev 0.31, change after approval of Phase 3 – VVC architecture, D-85) approved 2026-12-10. |
| Specification | `xy2_100_spec.md` rev 0.7 (approved 2026-12-01; "Frame" entry 2026-12-09; XY2-100-E list 2026-12-10) |

Spec sections are cited as "spec §n". Roles: **C** = controller role, **H** = scan-head role (spec §10). A **frame** is one SYNC cycle (spec §10): one 20-bit word on every axis channel of the instance. The **status frame** is the 20 bits on every status channel during the same SYNC cycle (spec §7.2).

## 1. Use cases

| ID | Role | Use case |
|----|------|----------|
| U-1 | C | Supply a scan-head DUT with a continuous back-to-back stream of frames, as a real controller does. The testbench sends a new frame only when the setpoint changes; in between the VVC repeats the last positions. |
| U-2 | C | Drive XY2-100-E words into a scan-head DUT: 18-bit positions, command words and a Z axis, with word types mixed freely per axis (spec §4.4). |
| U-3 | C | Inject gaps into the stream (clock running, SYNC low, spec §5) to check how the DUT handles a missing stream. |
| U-4 | C | Inject errors towards a scan-head DUT and check that it detects or ignores them: wrong parity, custom type bits, SYNC high for too few or too many bit periods. |
| U-5 | C | Receive the status words a scan-head DUT sends back per axis, as raw bits, and return them to the sequencer or send them to the scoreboard; the testbench interprets them. |
| U-6 | H | Receive the words a controller DUT sends and check them per axis (type, value, parity), including a DUT that streams continuously and repeats positions, or one that leaves gaps. |
| U-7 | H | Drive raw status words back to a controller DUT. |
| U-8 | H | Check the protocol timing a controller DUT produces — clock period, continuous clock, continuous stream (no gaps), SYNC framing, setup/hold around the sampling edge — with alerts while receiving. |
| U-9 | H | Start receiving while a stream is already running (after DUT reset or a late start) and synchronize on the next word start. |
| U-10 | C, H | Run at different clock rates: 2 MHz (XY2-100), 4 MHz (XY2-200), up to 10 MHz (spec §6); set the clock during initialization before the first test. |
| U-12 | C, H | Check received frames against expected ones through the VVC's scoreboard (`TO_SB`), also with a scan-head-role instance attached passively to a link between two DUTs. Status frames go to the scoreboard through a controller-role instance that drives the link (U-5). |

## 2. Scope

### Supported

- **Roles:** controller role and scan-head role, chosen per instance.
- **Axes:** two (X, Y) or three (X, Y, Z), chosen per instance. All axes of an instance share SENDCK and SYNC and are transferred in the same frame.
- **Word types:** 16-bit position, 18-bit position, command (spec §4), freely mixed per axis and per frame.
- **Stream:** the controller-role VVC streams continuously, repeating the last positions when no new frame is queued; `insert_delay` therefore holds the current positions for a time. Gaps occur only as error injection by an explicit command. The BFM sends one frame per call; a testbench using the BFM directly repeats frames itself.
- **Status channels (spec §7.2):** optional per instance, one per axis. Status words are raw 20-bit values; the VVC does not interpret their format or content.
- **Clock rates:** any period the simulator can represent, covering 2, 4 and 10 MHz.
- **Parity:** the rule of spec §4 only (P over bits 19..1).
- **Signal model:** single-ended, active-high logic levels as in spec §2. A differential pair is connected through an external adapter in the testbench.

### Out of scope

| Item | Reason |
|------|--------|
| STATUS level (spec §7.1) | A plain asynchronous level; the testbench drives or checks it directly (`check_value`, `await_value`). |
| Format and meaning of status words (spec §7.2 formats, spec §9) | Vendor specific; the VVC passes status words as raw bits and the testbench interprets them. |
| Meaning of command codes and positions (spec §9) | Device behavior; belongs to the testbench or a DUT model. |
| Separate passive monitor entity | A scan-head-role instance with status disabled drives no signals, so it can already observe a link passively (U-12). The only official passive monitor (`bitvis_vip_uart`) publishes Transaction Info only. |
| "Parity over data bits only" variant (spec §8) | Most projects compute P over all bits before P, as spec §4 states; the variant is only known from one hobby implementation. |
| Injecting setup/hold violations (skewing data against the clock) | Little value: the timing margins come from the electrical layer, which is out of scope (spec §9). |
| Electrical layer, XY3-100, non-compatible interfaces | Out of scope of the spec (spec §9). |

## 3. Features

Priorities: **Critical** — the VVC is useless without it; **High** — needed by a listed use case; **Medium** — needed by a use case but with a workaround in the testbench.

### 3.1 Common

| ID | Role | Feature | Priority | Spec | Use cases | Acceptance criteria | Verification | Status |
|----|------|---------|----------|------|-----------|---------------------|--------------|--------|
| REQ-001 | C, H | An instance handles two or three axes, set per instance. All axes share SENDCK and SYNC; one frame carries one word per axis. | Critical | §2, §3 | U-1, U-2, U-6 | An instance with 2 axes drives/samples only CHANNEL_X/Y (and X_STAT/Y_STAT); with 3 axes also CHANNEL_Z (and Z_STAT). Each frame carries exactly one word per axis. | Simulation, both axis counts | Proposed |
| REQ-002 | C, H | The role (controller or scan head) is set per instance. | Critical | §3, §10 | all | A controller-role instance drives SENDCK, SYNC and the axis channels; a scan-head-role instance drives only the status channels, and only when they are enabled (REQ-007). | Simulation; review of port directions | Proposed |
| REQ-003 | C, H | Each axis word in a frame has its own type: 16-bit position, 18-bit position or command. | Critical | §4.1–§4.4 | U-1, U-2, U-6 | Every type is sent/received with the bit layout and parity rule of spec §4, with boundary values (0, max) and mixed types across axes and consecutive frames. An 18-bit position with D17 = D16 = 1 is distinguished from a command by parity only (spec §4.3). | Simulation | Proposed |
| REQ-004 | C, H | The clock period is configurable. | High | §6 | U-10 | Words and status are sent/received correctly at 500 ns, 250 ns and 100 ns clock periods. | Simulation at the three periods | Proposed |
| REQ-006 | C, H | Standard UVVM VVC behavior: command queue, `await_completion`, `insert_delay`, `fetch_result`, multicast/broadcast, Transaction Info, logging with message IDs. | Critical | — | all | As in the official VVCs of the checkout. | Simulation; review against the structural reference VIP | Proposed |
| REQ-007 | C, H | The status channels are enabled or disabled per instance. When disabled, the VVC neither drives nor samples them. | High | §7.2 | U-5, U-7 | With status disabled, a controller-role instance ignores the status inputs and a scan-head-role instance leaves the status outputs undriven; with status enabled, REQ-019/REQ-030 apply. | Simulation, both settings | Proposed |

### 3.2 Controller role

| ID | Feature | Priority | Spec | Use cases | Acceptance criteria | Verification | Status |
|----|---------|----------|------|-----------|---------------------|--------------|--------|
| REQ-010 | The VVC generates SENDCK continuously from simulation start, without any clock command, and keeps it running whatever the stream does. | Critical | §6 | U-1, U-3, U-10 | SENDCK toggles with the configured period and duty cycle from the first clock period onward, also with no commands queued; no clock period is longer or shorter than configured. | Simulation | Proposed |
| REQ-011 | Clock period and duty cycle are configuration settings. A change takes effect at the start of the next clock period. | High | §6 | U-10 | A change made during initialization (before the first word) applies to all words. A change made at time 0 applies from the first rising SENDCK edge; the low phase before that edge comes from the configuration given as a generic. A change while a word is being sent is not blocked or delayed; it also takes effect at the next clock period (keeping the clock constant during traffic is the testbench's responsibility, spec §6). | Simulation | Proposed |
| REQ-012 | Transmit one frame: data and SYNC change on the rising SENDCK edge, bit 19 first; SYNC high for bits 19..1 and low for bit 0; P per spec §4. | Critical | §4, §5, §6 | U-1, U-2 | The scan-head-role receiver and an independent bit-level check in the testbench read back the sent type, data and P for every axis. | Simulation | Proposed |
| REQ-013 | Frames follow back to back (SYNC low for exactly one bit period). In the VVC, a transmit command's frame starts at the next frame boundary after the current frame. With the BFM, consecutive transmit calls without delay produce back-to-back frames. | Critical | §5 | U-1 | In the VVC, N queued frames take exactly N × 20 clock periods from their first rising SYNC to the end of the last P bit. Two BFM calls in a row produce exactly 20 clock periods between their rising SYNCs. | Simulation | Proposed |
| REQ-014 | Continuous stream: when no transmit command is ready at a frame boundary, the VVC sends a repeat frame. In a repeat frame each axis sends the last **position** word it sent; command words are never repeated, and injected errors (REQ-015…REQ-017) are never repeated. The stream starts once every axis has sent at least one position word; until then, frame boundaries without a transmit command are gaps (SYNC low, clock running). | Critical | §5, §8 | U-1, U-2 | Between two transmit commands separated by `insert_delay`, every frame boundary carries a repeat frame (so the delay holds the positions; the next frame starts at the first frame boundary after the delay); SYNC is never low for more than one bit period; transmit commands are not delayed by more than one frame. After a command word on an axis, the repeat frame carries that axis's last position. A frame sent with an injected error is followed by correct repeat frames. | Simulation | Proposed |
| REQ-015 | Error injection: invert P on chosen axes of one frame. | High | §4 | U-4 | Only the chosen axes carry the inverted P. For 16-bit positions and for 18-bit positions whose D17 and D16 are not both 1, the receiver reports a parity error for exactly those axes. On a command word, or an 18-bit position with D17 = D16 = 1, the inverted P turns the word into the other type without an error (spec §4.3); the receiver returns the other type. | Simulation (loopback) | Proposed |
| REQ-016 | Error injection: send custom type bits on chosen axes of one frame — bits 19..17 for 16-bit position and command words, bit 19 for 18-bit position words. P is computed over the bits actually sent unless REQ-015 is also applied. | High | §4 | U-4 | The bits sent equal the custom type bits; the remaining bits and P follow REQ-012. | Simulation (loopback, bit-level check) | Proposed |
| REQ-017 | Error injection: keep SYNC high for a chosen number of bit periods other than 19 in one frame (word too short or too long), shared by all axes. | High | §5 | U-4 | SYNC is high for exactly the chosen number M ≥ 1 of bit periods, followed by one low bit period; the data lines carry the word's bits from bit 19 downward, truncated after M + 1 bits or followed by `0` bits up to M + 1 bits (architecture 4.11); the receiver reports a framing error. | Simulation (loopback) | Proposed |
| REQ-018 | Error injection: gaps. A queued insert-gap command holds SYNC low for a chosen number N ≥ 1 of additional bit periods after the current frame (SYNC low for N + 1 bit periods including P), with SENDCK running and the data lines at a fixed idle level. It executes in command-queue order; afterwards the VVC continues with the next transmit command or with repeat frames (REQ-014). | High | §5 | U-3 | `transmit A; insert-gap N; transmit B` produces frame A, SYNC low for exactly N + 1 bit periods, then frame B correctly framed on a rising SENDCK edge. An insert-gap with no following transmit is followed by repeat frames of A. No gap occurs anywhere else. | Simulation | Proposed |
| REQ-019 | Receive one status frame: sample each enabled status channel on the rising SENDCK edge, framed by the instance's own SYNC (status bit n is the one the scan head changes on the falling edge half a clock period after forward bit n, spec §6). Status is received in the frame it belongs to: a transmit-and-receive-status command sends a frame and returns the status of the same frame; a receive-status command returns the status of the next frame without new words (a repeat frame). Both return 20 raw bits per axis, or send them to the scoreboard. There is no expect-status command. | High | §6, §7.2 | U-5, U-12 | A scan-head-role instance driving known status words (REQ-030) is read back bit-exact per axis, with and without `TO_SB`; the status returned by transmit-and-receive-status is the one driven in the frame of that frame. | Simulation (loopback) | Proposed |
| REQ-033 | Transmit a raw word: a `RAW` word in a transmit frame is sent as its 20 bits unchanged, bit 19 first, with no type bits or parity applied. A raw word is not a position word: it is never repeated and does not start the stream (REQ-014). | Medium | §4 | U-4 | The receiver returns the sent 20 bits as `line_bits`; a raw word that forms a valid word is decoded as that word. The repeat frame after it carries the axis's last position word. | Simulation (loopback) | Proposed |

### 3.3 Scan-head role

| ID | Feature | Priority | Spec | Use cases | Acceptance criteria | Verification | Status |
|----|---------|----------|------|-----------|---------------------|--------------|--------|
| REQ-020 | Receive one frame: sample SYNC and the axis channels on the falling SENDCK edge, start a word at the first bit sampled with SYNC high after SYNC low, end it at the bit sampled with SYNC low. Per axis, return the decoded type, data, raw 20 bits and the parity result. | Critical | §4, §5, §6 | U-6, U-12 | Every word sent per REQ-012 is returned unchanged, with back-to-back words and with gaps. A word whose type bits and parity match no type in spec §4 is returned as "undefined type" with its raw bits. | Simulation | Proposed |
| REQ-021 | Expect one frame: compare the received type and data per axis with expected values; alert with configurable severity on mismatch. | Critical | §4 | U-6 | Matching frames pass silently (logged); a mismatch on any axis raises one alert naming the axis, expected and received value. | Simulation, positive and negative | Proposed |
| REQ-022 | A word with a parity error or an undefined type raises an alert with configurable severity, in receive and expect. | High | §4 | U-4, U-6 | Each injected error from REQ-015/REQ-016 produces exactly one alert for the affected axis; the severity can be lowered to make the check non-fatal. | Simulation (loopback) | Proposed |
| REQ-023 | Received frames can be routed to the VVC scoreboard (`TO_SB`). | High | — | U-12 | Frames received with `TO_SB` are checked against `add_expected` entries; order and mismatches are reported by the scoreboard. A receive that gets no frame (timeout, terminate, no stream yet) sends nothing to the scoreboard; its own alert reports it. | Simulation | Proposed |
| REQ-024 | Clock period check: alert with configurable severity when a SENDCK period differs from the configured period by more than a configurable tolerance. | Medium | §6 | U-8 | A deliberately wrong period in the testbench raises the alert; the configured period does not. | Simulation, positive and negative | Proposed |
| REQ-025 | SYNC framing check: alert with configurable severity when SYNC is high for a number of bit periods other than 19. | High | §5 | U-4, U-8 | Each word injected per REQ-017 raises exactly one alert; correct words and gaps raise none. | Simulation (loopback) | Proposed |
| REQ-026 | Setup/hold check: alert with configurable severity when SYNC or an axis channel changes less than the configured setup time before, or less than the configured hold time after, the falling SENDCK edge. | Medium | §6 | U-8 | Data changing on the rising edge at the configured period passes; data changed closer to the falling edge than the configured setup or hold time raises the alert. | Simulation, positive and negative | Proposed |
| REQ-027 | Clock-stop check: while a receive or expect command is waiting, alert when no rising SENDCK edge comes within the configured clock period plus its tolerance (REQ-024) after the previous one; same severity as REQ-024. | Medium | §6 | U-8 | A stopped clock raises the alert one period plus tolerance after the last rising edge, without waiting for the receive timeout; a running clock with SYNC low (gap) does not. A clock that has not started yet when the call is made (SENDCK never changed) raises no clock-stop alert; the check starts at its first rising edge. | Simulation | Proposed |
| REQ-028 | Receive timeout: receive and expect raise an alert with configurable severity when no complete frame arrives within a configurable time. | High | — | U-6, U-9 | The alert comes at the timeout; a frame arriving before it completes the command. | Simulation | Proposed |
| REQ-029 | Synchronization: bits sampled before the first SYNC-high bit after SYNC low are ignored, so a receive started in the middle of a word completes with the next whole word. After a framing error the receiver resynchronizes the same way. | High | §5 | U-9 | A receive started at an arbitrary time returns the next complete word; a frame after an injected framing error is received correctly. | Simulation | Proposed |
| REQ-030 | Drive status frames on the enabled status channels: each bit changes on the falling SENDCK edge half a clock period after the corresponding forward bit, framed by the received SYNC; 20 raw bits per axis per frame. A default status frame (configuration, per axis) is driven in every frame. A status command sets the status for the next frame only; after that frame the VVC falls back to the default. Several status commands go out in consecutive frames, in command order. | High | §6, §7.2 | U-7 | A controller-role instance (REQ-019) reads back every driven status frame bit-exact: the commanded frame in exactly one frame, two commanded frames in two consecutive frames, the default frame in all others, and a changed default from the next frame on; the status lines change only on falling SENDCK edges. | Simulation (loopback) | Proposed |
| REQ-031 | Receiving from a continuous stream: (a) expect can skip non-matching frames until the expected frame arrives, up to a maximum number of frames (0 = any number before the timeout), as `uart_expect` does with `max_receptions`; (b) a configuration option "skip unchanged frames" (default off) makes receive return the next frame that differs from the frame the previous receive returned, which keeps repeats out of the scoreboard. The comparison is by content: a frame the controller sends again with the same words is skipped as well, since on the lines it cannot be told from a repeat frame. | High | §8 | U-6, U-12 | With a stream that repeats each position several times, an expect sequence of the distinct positions passes, and receive with `TO_SB` and the option enabled delivers each distinct position once; an expected frame that does not arrive within the maximum raises the mismatch alert. | Simulation | Proposed |
| REQ-032 | Gap check: alert with configurable severity when SYNC stays low for more than one bit period after the first word has been received. Enabled by default. | Medium | §5 | U-8 | Each gap injected per REQ-018 raises the alert with the default configuration; back-to-back frames and SYNC low before the first word never do; the check can be disabled for DUTs that leave gaps. | Simulation (loopback) | Proposed |

## 4. Architecture

### 4.1 References and convention profile

**Structural references**
- `bitvis_vip_spi` (primary): one VVC entity for both roles (generic `GC_MASTER_MODE`), one channel, an `inout` interface record of `std_logic` with `init_spi_if_signals`, role-named methods (`spi_master_*`, `spi_slave_*`), and a combined command for the two directions of one transfer (`spi_master_transmit_and_receive`). Template for the entity, methods and `test.py`.
- `bitvis_vip_clock_generator`: a free-running clock process in the VVC that reads `clock_period` and `clock_high_time` from the VVC configuration at each period. Template for the SENDCK process.
- `bitvis_vip_uart` for single features: `max_receptions` and `timeout` in expect, BFM error injection in the config, Transaction Info.

**Convention survey** (grep across all `bitvis_vip_*/src`):

| Topic | Majority / generator | Used here |
|-------|----------------------|-----------|
| BFM parameter order | data, `msg`, signals, extra options, `scope`, `msg_id_panel`, `config` (avalon, axilite, axistream, gmii, gpio, sbi, spi; UART puts `config` before `scope`) | majority order |
| Blocking receive | one form with a mandatory `terminate_loop` (`uart_receive`, `uart_expect`, `sbi_poll_until`) | same |
| Expect parameters | `uart_expect`: `max_receptions` (0 = any number before the timeout), `timeout` (`C_UNDEFINED_TIME` = from the config), `alert_level` | same names, order and meanings |
| Interface signals | record of `std_logic` with `init_<vip>_if_signals` (spi, sbi, i2c, axistream) | same |
| Roles in one VVC | generic plus role-named methods (spi `GC_MASTER_MODE` / `spi_master_*`; i2c `i2c_master_*` / `i2c_slave_*`) | `GC_ROLE`, `xy2_controller_*` / `xy2_scan_head_*` |
| Concurrent directions | separate channel entities (uart, gmii, rgmii, ethernet) or one command for both directions of one transfer (spi) | one channel; status shares the frame of the forward words like MISO/MOSI (D-27) |
| `data_routing` | an overload with and one without `data_routing`, which comes before `msg` (all VIPs with receive commands) | one method, `data_routing` after `msg` with default `NA` (4.13) |
| Scoreboard element | `std_logic_vector` in most VIPs; a record in `bitvis_vip_ethernet` (`t_ethernet_frame`) | record `t_xy2_axis_words` |
| Error injection | `bfm_config.error_injection` (uart) | same; the VVC method copies it into the command (4.11) |
| File header | Apache-2.0 UVVM header; `p2l2_vip_mdio` uses it with "Copyright 2026 UVVM" | same as `p2l2_vip_mdio` |

**Config records compared field by field with `bitvis_vip_spi` and `bitvis_vip_uart`:**

| Reference field | Here | Reason |
|-----------------|------|--------|
| `inter_bfm_delay` | kept, not applicable | The framework's `td_vvc_entity_support_pkg` reads the field, so `t_vvc_config` must have it; the executor never applies it, because the stream runs back to back by definition and spacing comes from repeat frames, `insert_delay` and `xy2_controller_insert_gap`. Documented as in `bitvis_vip_clock_generator`: "required by the VVC Framework, not applicable for this VVC" |
| `msg_id_panel`, `bfm_config` | kept | Read or written by the framework (`get_msg_id_panel`, `vvc_constructor`) |
| `cmd_queue_*`, `result_queue_*` | kept, with the generator's comment "DEPRECATED: will be removed in v3. Use entity generic constants instead." | The framework takes the queue limits from the entity generics and never reads these fields; every official VIP still has them, so testbenches that set them keep compiling |
| `parent_msg_id_panel` | dropped from `t_vvc_config` | Not read by the framework; SPI needs it only for hierarchical VVCs. It stays in the command record and as a method parameter (5.3), as generated and as in `p2l2_vip_mdio` |
| UART `error_injection` (VVC probabilities), `bit_rate_checker`, `unwanted_transaction_*` | dropped | Deterministic error injection only (4.11); period check in the BFM config; Unwanted Activity Detection excluded (4.4) |
| new: `skip_unchanged_frames` | added | REQ-031(b) |
| BFM `timeout`, `timeout_severity`, `id_for_bfm`, `id_for_bfm_wait`, `error_injection` | kept | Same use as in UART |
| BFM `id_for_bfm_poll`, `id_for_bfm_poll_summary`, `num_bytes_to_log_before_expected_data`, `match_strictness` | dropped | No polling log; expect compares word types and values exactly |

### 4.2 Naming and identity

| Item | Value |
|------|-------|
| VVC name (generator input) | `xy2` → entity `xy2_vvc`; packages `xy2_bfm_pkg`, `vvc_methods_pkg`, `vvc_cmd_pkg`, `transaction_pkg`, `vvc_sb_pkg`; target `XY2_VVCT`; scope `"XY2_VVC"`. `xy2` names the protocol family (XY2-100, XY2-200, XY2-100-E). |
| Method names | role prefix as in SPI/I2C: `xy2_controller_*`, `xy2_scan_head_*`; status operations keep the `_status` suffix |
| VIP library and directory | `p2l2_vip_xy2`. The prefix matches `p2l2_vip_mdio`, already merged in this fork. Upstream UVVM uses `external_vip_` for its one contributed VIP (`external_vip_apb`); if this VIP goes upstream, ask the UVVM maintainers which prefix they want before Phase 5. |
| File header | The Apache-2.0 header of `p2l2_vip_mdio` ("Copyright 2026 UVVM"), replacing the generator's banner; `LICENSE.TXT` copied from `p2l2_vip_mdio` |
| Signal type | `std_ulogic` / `std_ulogic_vector` for words, parameters, variables and internal signals; `std_logic` for the interface record (role-dependent directions need `inout` and resolution, 4.5) and for framework signals (`terminate_loop`, Transaction Info trigger). Deviation, 4.13. |
| Blocking BFM procedures | one form with a mandatory `terminate_loop` (UVVM default) |
| Several input forms | none: each value has one form; constructor functions build words (4.6) |
| Testbench numbers | literals with a comment where used once; named constants where shared or meaningful |
| Comments | short, English, no references to the workflow documents |

### 4.3 Term mapping

| Spec term (§) | VHDL identifier | Where | Note |
|---------------|-----------------|-------|------|
| Controller, scan head (§10) | `CONTROLLER`, `SCAN_HEAD` of `t_xy2_role`; `controller`, `scan_head` in method names | generic `GC_ROLE`, methods | |
| SENDCK, SYNC (§3) | `sendck`, `sync` | `t_xy2_if` fields | |
| CHANNEL_X/Y/Z (§3) | `channel_x`, `channel_y`, `channel_z` | `t_xy2_if` fields | |
| X_STAT, Y_STAT, Z_STAT (§3) | `x_stat`, `y_stat`, `z_stat` | `t_xy2_if` fields | |
| Axis X/Y/Z (§3) | `AXIS_X`, `AXIS_Y`, `AXIS_Z` of `t_xy2_axis` | index of `t_xy2_axis_words` | Plain `X`/`Y`/`Z` would clash with signals named `x`, `y`, `z` |
| Word (§10) | `t_xy2_word` | types, BFM, methods | |
| 16-bit / 18-bit position, command (§4) | `POSITION_16`, `POSITION_18`, `COMMAND` of `t_xy2_word_type` | word type | |
| Status word (§7.2), undefined word (§4) | `RAW` | word type | 20 bits as on the line, not interpreted; also a raw forward word (REQ-033) |
| (no word on an unused axis) | `NO_WORD`, `C_XY2_NO_WORD` | word type | Avoids `NONE`, which `uvvm_util` already uses |
| Setpoint D15..D0 / D17..D0 (§4.1, §4.2) | `value` | word field | Right-aligned |
| Command code, parameter (§4.3) | `code`, `param` | `xy2_command` arguments | `parameter` is a VHDL-2008 reserved word |
| Type bits (§10) | `type_bits` | error injection | |
| Parity bit P (§4) | `invert_parity`, `parity_error` | error injection, received word | |
| Frame / status frame (design header) | `t_xy2_axis_words` | types, BFM, methods | One word per axis |
| Gap (§10) | `xy2_controller_insert_gap`, `gap_severity` | method, config | |
| tDS, tDH (§6) | `setup_time`, `hold_time` | BFM config | |

### 4.4 Feature configuration

| Area | Configuration | Reason |
|------|---------------|--------|
| Roles | One VVC entity `xy2_vvc` with generic `GC_ROLE` (`CONTROLLER`, `SCAN_HEAD`); role-named methods | Same signals and types in both roles; SPI precedent |
| Channels and executors | One channel (`NA`, no channel argument), one command queue, one executor | A status word travels in the same SYNC frame as the forward words, so status is handled by the same commands, like MISO/MOSI in SPI (D-27) |
| Streaming | A separate process per role runs the continuous line activity, fed by requests from the executor, which stays as generated: the stream process (controller) sends queued frames, repeat frames and gap bits; the status process (scan head) drives a status frame in every frame. `insert_delay` keeps streaming. (4.8) | REQ-014, REQ-030; `bitvis_vip_clock_generator`, `p2l2_vip_pwm` (D-71) |
| SENDCK | A separate process, controller role only; reads `clock_period` and `clock_high_time` at every rising edge (4.8) | REQ-010, REQ-011; clock generator VVC precedent |
| BFM | Controller: transmit, transmit-and-receive-status. Scan head: receive and expect, which also drive the status of the frame they receive; transmit-status, which drives the status of one frame without receiving it (used by the VVC's status process). The BFM never drives SENDCK; BFM-only testbenches generate it, e.g. with `clock_generator` from `uvvm_util`. (4.7) | A procedure cannot run a clock alongside itself |
| Commands and results | Transmit commands complete when their last bit has been sampled by the receiver; receive commands when the last bit has been sampled; results are `t_xy2_received_axis_words` | 4.7 |
| Transaction Info | Included: operation, words, error injection, status | REQ-006 |
| Scoreboard | Included: one `t_generic_sb` instance `xy2_vvc_sb`, element `t_xy2_axis_words`; the scan head sends received frames, the controller sends status frames (`RAW` words) | REQ-019, REQ-023; one element type covers both because each instance has one role |
| Unwanted Activity Detection | Excluded | The forward stream and the status frames run continuously by design, so there is no idle period in which activity would be unwanted |
| Monitor | Excluded | D-11 |
| Protocol checks | Inside the scan-head BFM receive procedures, so they run while a receive or expect executes (D-9); each check has its own severity in the BFM config, `NO_ALERT` switches it off (4.10) | REQ-022, REQ-024…REQ-027, REQ-032 |
| Status channels | Generic `GC_STATUS_ENABLED` (default `false`), copied into `bfm_config.status_enabled` at start. When false, the scan head drives nothing (passive observation) and the controller's status commands raise `TB_ERROR`. | REQ-007; the BFM needs it as well |
| Number of axes | Generic `GC_NUM_AXES` (2 or 3, default 2), copied into `bfm_config.num_axes` at start | One generic per common instance setting; the BFM reads both fields from its config |
| Commands for the other role | `TB_ERROR` naming the role, e.g. `xy2_scan_head_expect` on a controller instance | |

### 4.5 Interface

```
xy2_vvc
  generics: GC_ROLE, GC_NUM_AXES, GC_STATUS_ENABLED, GC_INSTANCE_IDX, GC_XY2_CONFIG (BFM config), GC_CMD_QUEUE_*, GC_RESULT_QUEUE_*
  port:     xy2_vvc_if : inout t_xy2_if := init_xy2_if_signals(VOID)
  processes: interpreter, executor, SENDCK and stream (controller only), status (scan head with status_enabled)
```

| Field | Controller drives | Scan head drives |
|-------|-------------------|------------------|
| `sendck` | SENDCK process | — |
| `sync`, `channel_x`, `channel_y`, `channel_z` | stream process | — |
| `x_stat`, `y_stat`, `z_stat` | — | status process, if `status_enabled` |

All fields are `std_logic` and start as `'Z'`; a process leaves every field it does not drive at `'Z'`. Resolution is required: the record is `inout` because its directions depend on `GC_ROLE`; the testbench signal is also driven by the DUT; and every process that passes the whole record to a BFM procedure gets a driver on every field, including `sendck`. `channel_z` and `z_stat` stay `'Z'` with 2 axes.

Idle levels: in the controller role SENDCK is `'0'` at time 0; before the first frame and during gaps SYNC and the axis channels are `'0'`. In the scan-head role with status enabled, the VVC drives the status lines of the axes in use `'0'` from time 0 until the first status frame; after a frame they keep its last bit (4.7).

### 4.6 Types

- `t_xy2_word` = word type + 20-bit `value`, right-aligned: `POSITION_16` uses bits 15..0, `POSITION_18` bits 17..0, `COMMAND` code in 15..8 and param in 7..0, `RAW` all 20 bits in line order (bit 19 first). `NO_WORD` marks an unused axis.
- Words are built with `xy2_position_16`, `xy2_position_18`, `xy2_command`, `xy2_raw`. The position and command constructors take a `std_ulogic_vector` of at most the field width (shorter is zero-extended, longer raises `TB_ERROR`); `xy2_raw` takes exactly 20 bits, because zero-extending bits that are sent bit 19 first would silently shift them. `xy2_axis_words(x, y, z)` builds the words of one frame; `z` defaults to `C_XY2_NO_WORD`.
- `t_xy2_received_word` = decoded `word` + `line_bits` (the 20 bits as sampled, bit 19 first) + `parity_error`. For a `RAW` word, `word.value` and `line_bits` are equal. Decoding (spec §4):

| Bits 19..17 | P even | P odd |
|-------------|--------|-------|
| `001` | `POSITION_16` | `POSITION_16`, `parity_error` |
| `111` | `COMMAND` | `POSITION_18` |
| `1xx` other | `POSITION_18`, `parity_error` | `POSITION_18` |
| `000`, `010`, `011` | `RAW` (undefined type) | `RAW` (undefined type) |

- A frame with a framing error (SYNC high for other than 19 bit periods): every axis in use is `RAW` with `line_bits` = the samples from bit 19 downward (the first 20 of a too long frame), bits not sampled in a too short frame are `'U'`; the words are not decoded, so the framing alert is the only alert. Expect counts such a frame as a non-matching frame.
- A received status word is `RAW` with `parity_error = false` (status words have no parity, spec §7.2). Axes beyond `num_axes` are `C_XY2_NO_WORD`.
- A bit sampled as something other than `'0'`/`'1'` (`'X'`, `'Z'`, `'U'`, …): a forward word with such a bit is `RAW` with `line_bits` as sampled and raises the word-error alert (4.7); status bits are returned as sampled, without an alert, because status is not interpreted.
- Controller transmit accepts `POSITION_16`, `POSITION_18`, `COMMAND` and `RAW`; a `RAW` word is sent as its 20 bits unchanged (REQ-033). Status words (`xy2_scan_head_transmit_status`, `default_status`) are `RAW` only.
- Scoreboard and expect compare `word` only (type and value); a parity error is reported by its own alert (REQ-022), not as a mismatch.

### 4.7 BFM behavior

| Procedure | Timing |
|-----------|--------|
| `xy2_controller_transmit` | Starts at the next rising SENDCK edge, or at the current one when called at the time of a rising edge (D-61); drives SYNC and the `num_axes` channels on each rising edge, bit 19 first; returns at the falling edge where the receiver samples the last bit; afterwards SYNC stays `'0'` and the channels keep the parity bit until the next transmit (the data lines carry no information outside a word, spec §5; the VVC drives `'0'` in gaps, 4.8). Two calls without delay are therefore back to back (REQ-013). Each wait for a rising SENDCK edge lasts at most `config.timeout`; if no edge comes, the BFM raises an alert with `timeout_severity` ("SENDCK not running") and returns without finishing the frame. A gap of N bit periods in a BFM testbench = `wait for N * clock_period` between two calls. Applies `config.error_injection` (4.11). |
| `xy2_controller_transmit_and_receive_status` | As transmit; also samples the status lines on rising edges and returns the status of the same frame (status bit n is sampled with the SYNC level of forward bit n, spec §6). It returns half a bit period later than transmit, at the rising edge that samples status bit 0, which is also the next frame boundary. With `config.error_injection.sync_high_bit_periods` other than 19 it raises `TB_ERROR`, because that frame has no 20-bit status; framing errors are injected with transmit. With `config.status_enabled = false` it raises `TB_ERROR` and sends nothing (D-62). A transmit called right after it starts at the edge where it returned (D-61). |
| `xy2_scan_head_receive` | Samples SYNC and the channels on falling edges. Returns the first frame whose bit 19 is sampled after the call starts (REQ-029); a word that has already started is skipped. With `status_enabled` it drives `config.default_status` in the status frame of the received frame, from status bit 19 downward while the frame lasts: when SYNC falls early the rest is cut off, and in a too long frame the status lines are `'0'` after bit 0. Returns at the falling edge where P is sampled; after a framing error at the first sample with SYNC low, also after a too long frame. The status lines keep the last driven bit until the next status frame, so status bit 0 is still there when the controller samples it; lines never driven stay `'Z'` (D-63). |
| `xy2_scan_head_expect` | Receives frames as above until one matches (type and value on all `num_axes` axes) or `max_receptions` frames have been received (0 = any number until the timeout); then a mismatch alert with `alert_level`, naming each differing axis with expected and received word. |
| `xy2_scan_head_transmit_status` | Drives the given status words in one status frame, with the same timing as receive (status bit n on the falling edge where forward bit n is sampled, cut off when SYNC falls early, `'0'` after bit 0 in a too long frame, last bit kept afterwards), without sampling the forward words or running any check. The frame is the one whose bit 19 is sampled at the current time, when called at the time of that falling SENDCK edge, otherwise the first one whose bit 19 is sampled after the call (as D-61 for transmit), so a caller can choose the status at the frame start. Returns at the falling edge where P is sampled. The wait for the frame start is bounded by `config.timeout` (alert with `timeout_severity`) and ended by `terminate_loop`. `TB_ERROR` with `config.status_enabled = false` or a status word other than `RAW` on an axis in use (D-74). |

Before they wait for anything, the three scan-head procedures check the clock fields they use to find a frame and to check the timing: `config.clock_period <= 0 ns` or `config.clock_period_margin < 0 ns` raises `TB_ERROR`, and the call returns at once without receiving or driving anything (D-84).

Checks performed by the scan-head procedures while they run (severities in 4.9):
- **word error**: parity error, undefined type, or a bit that is not `'0'`/`'1'` (4.6) on any axis, one alert per axis;
- **framing**: SYNC high for a number of bit periods other than 19, or SYNC sampled as something other than `'0'`/`'1'`;
- **gap**: SYNC low for more than one bit period (`clock_period + clock_period_margin`) before a word start, when SYNC was high before (the low time is measured from the falling SYNC transition, also if it lies before the call);
- **clock period**: a rising-edge-to-rising-edge time shorter than `clock_period - clock_period_margin`, or no rising edge within `clock_period + clock_period_margin` after the previous one (or after the call, if SENDCK has changed before the call; if it has never changed, the clock has not started yet and the limit starts at its first rising edge, D-85). The second covers a stopped clock (REQ-027) and a too long period alike: it is raised when the limit has passed, once until the next rising edge, so a too long period gives one alert (D-65);
- **setup/hold**: SYNC or an axis channel changes less than `setup_time` before or less than `hold_time` after a falling SENDCK edge; at most one of the two per edge; the hold window of the edge where the procedure returns is not checked (the procedure has returned);
- **timeout**: no frame (receive) or no matching frame (expect) within the timeout.

Private helpers (package body only): encoding and parity, decoding, bit sampling with the checks, framing detection, `to_string` building blocks.

### 4.8 VVC structure

**Executor.** As generated: it blocks on an empty queue and reports itself inactive before fetching and active after, like every UVVM VVC, so `await_completion`, `executor_is_busy` and `terminate_current_command` work unchanged. The line activity that has to go on without commands runs in a separate process per role, fed by requests from the executor, as the clock in `bitvis_vip_clock_generator` (`p_clock_generator`) and the waveform in `p2l2_vip_pwm` (`p_waveform`) (D-71).

**Stream process** (controller role). Drives SYNC and the channels in use; `'0'` from time 0. At every frame boundary (rising SENDCK edge) it takes the pending request, if there is one, otherwise it runs an idle action:

| State | Idle action |
|-------|-------------|
| Before every axis has sent a position word | one bit period with SYNC and the channels in use `'0'` (gap) |
| Afterwards | one repeat frame: each axis's last position word, never a command word, never an injected error (D-18, D-19) |

| Request (executor → stream process) | Stream process | Acknowledged |
|-------------------------------------|----------------|--------------|
| Frame (`TRANSMIT`, `TRANSMIT_AND_RECEIVE_STATUS`) | The BFM procedure with the request's words and configuration | When the BFM returns, with the received status |
| Repeat frame with status (`RECEIVE_STATUS`) | One repeat frame with transmit-and-receive-status; `TB_ERROR` before the stream has started (there are no frames yet) | When the BFM returns, with the received status |
| Gap (`INSERT_GAP`) | N bit periods with SYNC and the channels `'0'`; ends at the next bit boundary when `terminate_current_cmd` is active | At the falling SENDCK edge of the last gap bit, where the scan head samples it, as for a frame; at once when terminated (D-72) |

- One request at a time: the executor posts it and waits for the acknowledge. A request carries the words, the BFM configuration as read when the command executes (with the error injection copied at call time, 4.11), the message for the BFM log and the message ID panel.
- A request posted before a rising SENDCK edge is taken at that edge; one posted in the same time step as the edge, but in a later delta cycle, waits for the next boundary. A frame request posted when the previous frame returns (at a falling edge) is taken half a bit period later, so queued frames stay back to back.
- A status frame (`TRANSMIT_AND_RECEIVE_STATUS`, `RECEIVE_STATUS`) returns at the rising edge that samples status bit 0, which is already the next frame boundary. The stream process acknowledges it and then waits, within that time step, until the executor has either posted the next request or reported that none follows (the queue was empty, or the next command posts no request); the framework fetches a queued command without letting time pass. Then it takes the request or runs the idle action at that same boundary, so queued frames stay back to back after status commands too (D-75).
- Only frames that were sent count for the repeat frames: a frame the BFM rejects with `TB_ERROR` (words that do not fit `num_axes`) leaves the last position words unchanged.
- Repeat frames are not logged one by one; the stream process logs once (`id_for_bfm`) when it starts repeating, and again after a requested frame or gap. A gap is logged (`id_for_bfm`) when it starts.

**Status process** (scan-head role, `status_enabled` only). Drives the status lines of the axes in use `'0'` from time 0; then at every frame start (the falling SENDCK edge that samples bit 19, after SYNC was low) it takes the armed status (see `TRANSMIT_STATUS`) if there is one, else `default_status`, and drives it with `xy2_scan_head_transmit_status` called at that edge (D-74). An armed status is logged (`id_for_bfm`) when its frame starts; default frames are not logged. A `default_status` with a word other than `RAW` on an axis in use raises `TB_ERROR` once until it changes again, and frames are not driven while it is invalid. With status disabled the process does not exist and nothing is driven.

| Command | Execution |
|---------|-----------|
| `TRANSMIT`, `TRANSMIT_AND_RECEIVE_STATUS` | Frame request: one frame from the next frame boundary |
| `RECEIVE_STATUS` (controller) | Repeat-frame request, returning its status |
| `INSERT_GAP` | Gap request: SYNC low for N bit periods from the next frame boundary, that is after the current frame |
| `RECEIVE`, `EXPECT` (scan head) | The BFM procedure, with `terminate_current_cmd.is_active` as `terminate_loop` and `status_enabled` off in its configuration copy, because the status process drives the status of that frame. With `skip_unchanged_frames`, a receive discards frames equal (`line_bits` on all axes) to the frame the previous receive returned; expect does not change that reference. The skipped frames are not logged one by one: one log line (`id_for_bfm`) names the frame returned and the number skipped, and a timeout raises one alert naming `bfm_config.timeout` (D-79); a receive the BFM rejects at once (invalid configuration) raises only the BFM's `TB_ERROR`, no timeout alert (D-84). |
| `TRANSMIT_STATUS` (scan head) | Arms the status in the status process for the next status frame and completes at once (zero time), so a `RECEIVE`/`EXPECT` queued right after it gets that frame. One frame only; then `default_status` again. If a status armed by an earlier command has not gone out yet, it first waits until that status's frame has started, so consecutive status commands go out in consecutive frames; the wait is bounded by `bfm_config.timeout` (alert with `timeout_severity`, the status is not armed) and ended by `terminate_current_command` (D-76). `TB_ERROR` for a status word other than `RAW` on an axis in use, and with status disabled. |
| `INSERT_DELAY` | As generated: waits for the delay or for `terminate_current_command`. The stream keeps running meanwhile, so the next frame request is taken at the first frame boundary after the delay |

- A queued command starts at once. A controller frame then starts at the next frame boundary, so it waits at most one bit period before the stream has started and at most one frame afterwards; a scan-head receive or expect starts, and times out (REQ-028), also when no frames arrive.
- `await_completion` returns when the queue is empty and the last command is done; the stream keeps running.
- Transaction Info: `IN_PROGRESS` when the executor posts the request, `COMPLETED` at the acknowledge.
- `terminate_current_command` ends an `INSERT_DELAY`, `INSERT_GAP`, a waiting receive/expect or a `TRANSMIT_STATUS` waiting for its frame; a frame request that has been posted is always sent and completed.
- Results go to the result queue (`TO_BUFFER`) or to `xy2_vvc_sb` (`TO_SB`, `word` part only, received frames only, REQ-023); one routing for every receiving command.

**SENDCK process** (controller role): `sendck <= '0'` at time 0; then loops: wait the low time, rising edge, read `clock_period` and `clock_high_time` from `shared_xy2_vvc_config(idx).bfm_config`, wait the high time, falling edge. The first low phase uses the generic configuration (REQ-011). An invalid configuration (`clock_high_time >= clock_period`, or 0 ns) raises `TB_ERROR` and keeps the last valid values, as the clock generator VVC does; an invalid pair is reported once, not at every rising edge, until the configuration changes again. An invalid pair in `GC_XY2_CONFIG` raises `TB_ERROR` at time 0 and SENDCK runs with the values of `C_XY2_BFM_CONFIG_DEFAULT` (D-66).

**Configuration.** One `shared_xy2_vvc_config(idx)` per instance; the generic `GC_XY2_CONFIG` initializes its `bfm_config`, and `GC_NUM_AXES` and `GC_STATUS_ENABLED` overwrite its `num_axes` and `status_enabled` (the values of these two fields in `GC_XY2_CONFIG` are ignored). They decide what the instance drives; a run-time change raises `TB_ERROR` when the next command starts, and the VVC sets both fields back to the generics, so that command runs as configured by the generics (D-67). `insert_delay` with a number of cycles waits that many `clock_period`s of the VVC configuration; with `clock_period` not above 0 ns it raises `TB_ERROR` and inserts no delay (D-68).

### 4.9 Configuration

`t_xy2_bfm_config` (default `C_XY2_BFM_CONFIG_DEFAULT`):

| Field | Default | Role | Meaning |
|-------|---------|------|---------|
| `num_axes` | 2 | both | 2 (X, Y) or 3 (X, Y, Z); in the VVC set by `GC_NUM_AXES` |
| `status_enabled` | `false` | both | Status channels in use; in the VVC set by `GC_STATUS_ENABLED` |
| `clock_period` | 500 ns (`C_XY2_CLOCK_PERIOD_DEFAULT`, 2 MHz) | both | Controller: generated period. Scan head: expected period (checks). |
| `clock_high_time` | 250 ns | controller | SENDCK high time; change it together with `clock_period` |
| `error_injection` | `C_XY2_NO_ERROR_INJECTION` | controller | Error injection for transmits (4.11) |
| `default_status` | all `RAW` zeros | scan head | Status driven in every frame without an armed status |
| `clock_period_margin` | 0 ns | scan head | Allowed deviation of a measured period from `clock_period` |
| `clock_period_severity` | `ERROR` | scan head | Period and clock-stop check (REQ-024, REQ-027) |
| `setup_time` | 50 ns (tDS) | scan head | REQ-026 |
| `hold_time` | 100 ns (tDH) | scan head | REQ-026; must be lowered for clocks above 5 MHz with 50 % duty cycle |
| `setup_hold_severity` | `ERROR` | scan head | REQ-026 |
| `framing_error_severity` | `ERROR` | scan head | REQ-025 |
| `gap_severity` | `ERROR` | scan head | REQ-032 |
| `word_error_severity` | `ERROR` | scan head | Parity error or undefined type, REQ-022 |
| `timeout` | 1 ms (`C_XY2_TIMEOUT_DEFAULT`; 100 frames at 2 MHz) | both | Scan head: longest wait of one receive or expect (unless the expect gives its own). Controller: longest wait for a rising SENDCK edge in a transmit. 0 ns = no timeout |
| `timeout_severity` | `ERROR` | both | REQ-028; controller: SENDCK not running |
| `id_for_bfm` | `ID_BFM` | both | Log of each transmitted/received frame |
| `id_for_bfm_wait` | `ID_BFM_WAIT` | both | Log while waiting for a frame start |

`t_vvc_config` adds to the framework fields: `skip_unchanged_frames : boolean` (scan head; default `false`).

### 4.10 Alerts and timeouts

- One rule per kind of parameter: **severity** fields and `alert_level` parameters are `t_alert_level`, and `NO_ALERT` switches that check off; **times that are requirements** (`setup_time`, `hold_time`, `clock_period_margin`) mean what they say, so 0 ns is a requirement of zero, not "off"; **limits** (`timeout` in the config and in expect) use 0 ns for "no timeout", and the expect parameter's default `C_UNDEFINED_TIME` means "use the config" (both as in UART). `xy2_scan_head_expect` with `max_receptions = 0` and an effective timeout of 0 ns raises `TB_ERROR` (it could wait forever), as `uart_expect` does.
- A controller transmit never hangs on a stopped SENDCK: each edge wait is bounded by `config.timeout` (4.7). In the VVC the clock comes from its own SENDCK process, so this matters only for BFM-only testbenches that drive SENDCK themselves.
- Alerts name the axis, the expected and the received word (in user terms, e.g. `POSITION_16 x"8000"`), and the measured time for timing checks.
- Invalid arguments raise `TB_ERROR`; nothing is clamped silently: a status word other than `RAW`, a value longer than its field, `NO_WORD` on an axis within `num_axes`, a word other than `NO_WORD` on an axis beyond `num_axes`, a `xy2_raw` value that is not 20 bits, a word error set for a `RAW` axis (4.11), `transmit_and_receive_status` with `sync_high_bit_periods` other than 19 (4.7), a command for the other role, a status command or `xy2_controller_transmit_and_receive_status` with `status_enabled = false`, a run-time change of `num_axes` or `status_enabled`.

### 4.11 Error injection

`config.error_injection : t_xy2_error_injection` applies to each transmit (BFM) or transmit command (VVC):
- `word(axis).invert_parity`: P of that axis is inverted (REQ-015);
- `word(axis).replace_type_bits` + `type_bits`: bits 19..17 are sent as `type_bits` for `POSITION_16` and `COMMAND`; for `POSITION_18` only bit 19 is replaced, by `type_bits(2)`. P is computed over the bits actually sent, then inverted if `invert_parity` is also set (REQ-016);
- A `RAW` word is already the line pattern, so the word errors above do not apply to it; setting one for a `RAW` axis raises `TB_ERROR`.
- `sync_high_bit_periods` (default 19 = correct): SYNC is high for M bit periods and low for one; the data lines carry the word's bits from bit 19 downward for M + 1 bit periods (the word is cut off when M + 1 < 20 and followed by `0` bits when M + 1 > 20) (REQ-017).

**When the VVC reads it.** UVVM VVCs read their configuration when a command executes. For error injection that would break the natural sequence "set the config, call transmit, set it back": the command executes later and would see the restored config. `xy2_controller_transmit` and `xy2_controller_transmit_and_receive_status` therefore copy `error_injection` from `shared_xy2_vvc_config(idx)` into the command **when they are called**; the executor uses that copy, and repeat frames never use it (D-19). With multicast (`ALL_INSTANCES`) there is no single instance to copy from: the transmit is sent without error injection, and one `TB_ERROR`, naming the first such instance, is raised if any instance has error injection set (D-73) (losing an intended error silently would let a test pass wrongly). All other config fields are read at execution, as usual.

`xy2_controller_insert_gap(num_bit_periods)` adds N ≥ 1 bit periods of SYNC low after the current frame (REQ-018).

### 4.12 Generator answers

| Question | Answer |
|----------|--------|
| Extended VVC | yes |
| Scoreboard | yes |
| Transaction Info | yes |
| Unwanted transaction detection | no |
| Number of channels | 1 (default) |
| Channels with multiple executors | 0 |
| VVC name | `xy2` |

After generation: library name `p2l2_vip_xy2` in `vvc_context.vhd`, file headers (4.2), adaptations constants `C_XY2_VVC_CMD_STRING_MAX_LENGTH` and `C_XY2_VVC_MAX_INSTANCE_NUM` (shared file, scope in Phase 4).

### 4.13 Convention deviations

| Convention | Alternative | Reason | Affects | Compatibility | Approval |
|------------|-------------|--------|---------|---------------|----------|
| `std_logic` everywhere | `std_ulogic` by default; `std_logic` only where resolution is needed (interface record, framework signals) | Project rule of the p2l2 VIPs; BFM formals of `std_ulogic` still accept `std_logic` actuals | All source, testbenches, docs | None for callers: `std_logic` actuals and values are accepted (VHDL-2008 subtypes) | User, 2026-12-01 |
| Helpers may be public (e.g. `odd_parity` in UART) | Helpers only in the package body; public functions are only the word constructors, `init_xy2_if_signals` and `to_string` (needed by `vvc_sb_pkg`) | Keeps the user namespace small | BFM package | None; fewer public names to keep stable | Project rule |
| VVC config read at execution | `error_injection` copied into the command when the method is called | "Set, call, set back" must work (4.11) | VVC methods, executor | Differs from other VVCs for this one field: changing `error_injection` after the call does not affect that command; stated in the method comment | User, 2026-12-01 |
| Receive methods: one overload with and one without `data_routing`, `data_routing` before `msg` | One method each, `data_routing` after `msg` with default `NA` (result queue) | UVVM added `data_routing` to existing receive/read methods in v2 2020.03.30 (`CHANGES.TXT`); the overload without it keeps the earlier signature, so older testbenches still compile. A new VVC has no such callers, so one method with a default is enough. Calls written in the official order (`TO_SB` before the message) fail to compile, so the change cannot be missed silently. | `xy2_controller_transmit_and_receive_status`, `xy2_controller_receive_status`, `xy2_scan_head_receive` | Users of official VIPs write `TO_SB` after the message here; the official order fails to compile | User, 2026-12-02 |

### 4.14 Acceptance criteria cross-check

| Feature | Finding | Resolution |
|---------|---------|------------|
| REQ-011 | A sequencer change at time 0 happens in a delta cycle after the SENDCK process has already scheduled its first low phase | Criterion says "from the first rising edge"; the first low phase uses the generic |
| REQ-013, REQ-014 | Deciding at the falling edge of P would delay a command arriving in the second half of P by one more frame | The decision is made at the rising edge that starts the frame (4.8) |
| REQ-015 | Inverting P of a command word, or of an 18-bit position with D17 = D16 = 1, gives a valid word of the other type (spec §4.3) | Criterion narrowed to the detectable cases; the test plan uses those |
| REQ-017 | Range and data were open | M ≥ 1; data rule in 4.11 |
| REQ-019 | Status bit 0 is sampled at the rising edge that starts the next frame | Transmit-and-receive-status returns there, which is also the next frame boundary, so back-to-back streaming is kept |
| REQ-026 | With the default `hold_time` (100 ns) a 10 MHz clock with 50 % duty cycle (50 ns low time) always violates hold | Defaults stay the 2 MHz values from the spec; documented in 4.9; tests at 10 MHz set `hold_time` |
| REQ-027 | A separate clock-stop time would be a second parameter for what the period check already knows | Derived from `clock_period + clock_period_margin`, same severity |
| REQ-029 | "Started in the middle of a word" needs a precise rule at the word boundary | A receive returns the first frame whose bit 19 is sampled after the call (4.7) |
| REQ-030 | With one queue, a status command that occupied its frame would push a following receive to the next frame | `TRANSMIT_STATUS` only arms the status and completes at once (4.8) |
| REQ-032 | The BFM cannot see SYNC before the call | The gap length is measured from the falling SYNC transition via signal attributes (4.7) |
| REQ-004 | 500, 250 and 100 ns periods and their half periods are exact in ps and fs resolution | none |

## 5. API preview

Public declarations; everything else is in the package bodies. Parameter order follows the majority of official BFMs (4.1).

### 5.1 `xy2_bfm_pkg`

```vhdl
constant C_BFM_SCOPE                : string   := "XY2 BFM";
constant C_XY2_WORD_LENGTH          : positive := 20;
constant C_XY2_SYNC_HIGH_BIT_PERIODS: positive := C_XY2_WORD_LENGTH - 1;
constant C_XY2_CLOCK_PERIOD_DEFAULT : time     := 500 ns;
constant C_XY2_TIMEOUT_DEFAULT      : time     := 1 ms;

type t_xy2_role      is (CONTROLLER, SCAN_HEAD);
type t_xy2_axis      is (AXIS_X, AXIS_Y, AXIS_Z);
type t_xy2_word_type is (NO_WORD, POSITION_16, POSITION_18, COMMAND, RAW);

type t_xy2_if is record
  sendck    : std_logic;
  sync      : std_logic;
  channel_x : std_logic;
  channel_y : std_logic;
  channel_z : std_logic;
  x_stat    : std_logic;
  y_stat    : std_logic;
  z_stat    : std_logic;
end record;

type t_xy2_word is record
  word_type : t_xy2_word_type;
  value     : std_ulogic_vector(C_XY2_WORD_LENGTH - 1 downto 0); -- right-aligned
end record;
constant C_XY2_NO_WORD : t_xy2_word := (word_type => NO_WORD, value => (others => '0'));

type t_xy2_axis_words is array (t_xy2_axis) of t_xy2_word;     -- the words of one frame

-- A received word whose type bits and parity match no type is RAW; status words are always RAW with
-- parity_error = false. Axes beyond num_axes are C_XY2_NO_WORD.
type t_xy2_received_word is record
  word         : t_xy2_word;
  line_bits    : std_ulogic_vector(C_XY2_WORD_LENGTH - 1 downto 0); -- as sampled, bit 19 first
  parity_error : boolean;
end record;
type t_xy2_received_axis_words is array (t_xy2_axis) of t_xy2_received_word;
constant C_XY2_NO_RECEIVED_WORD : t_xy2_received_word := (word => C_XY2_NO_WORD, line_bits => (others => '0'),
                                                           parity_error => false);  -- nothing received on this axis

type t_xy2_word_error is record
  invert_parity     : boolean;
  replace_type_bits : boolean;
  type_bits         : std_ulogic_vector(2 downto 0);
end record;
type t_xy2_word_error_array is array (t_xy2_axis) of t_xy2_word_error;

type t_xy2_error_injection is record
  word                  : t_xy2_word_error_array;
  sync_high_bit_periods : positive;
end record;
constant C_XY2_NO_ERROR_INJECTION : t_xy2_error_injection := (
  word                  => (others => (invert_parity => false, replace_type_bits => false, type_bits => "000")),
  sync_high_bit_periods => C_XY2_SYNC_HIGH_BIT_PERIODS);

type t_xy2_bfm_config is record
  num_axes               : natural range 2 to 3;
  status_enabled         : boolean;
  clock_period           : time;
  clock_high_time        : time;
  error_injection        : t_xy2_error_injection;
  default_status         : t_xy2_axis_words;
  clock_period_margin    : time;
  clock_period_severity  : t_alert_level;
  setup_time             : time;
  hold_time              : time;
  setup_hold_severity    : t_alert_level;
  framing_error_severity : t_alert_level;
  gap_severity           : t_alert_level;
  word_error_severity    : t_alert_level;
  timeout                : time;
  timeout_severity       : t_alert_level;
  id_for_bfm             : t_msg_id;
  id_for_bfm_wait        : t_msg_id;
end record;
constant C_XY2_BFM_CONFIG_DEFAULT : t_xy2_bfm_config; -- values in 4.9

function init_xy2_if_signals(constant dummy : t_void) return t_xy2_if;  -- all fields 'Z'

-- Words. Position and command values shorter than the field are zero-extended; longer ones raise TB_ERROR. Impure, because they raise
-- alerts.
-- xy2_command: use named association (code =>, param =>) to avoid swapping the two bytes.
impure function xy2_position_16(constant value : std_ulogic_vector) return t_xy2_word;
impure function xy2_position_18(constant value : std_ulogic_vector) return t_xy2_word;
impure function xy2_command(constant code : std_ulogic_vector; constant param : std_ulogic_vector) return t_xy2_word;
impure function xy2_raw(constant bits : std_ulogic_vector) return t_xy2_word;                -- exactly 20 bits, bit 19 first
function xy2_axis_words(constant x : t_xy2_word; constant y : t_xy2_word;
                        constant z : t_xy2_word := C_XY2_NO_WORD) return t_xy2_axis_words;
function to_string(constant word : t_xy2_word) return string;
function to_string(constant words : t_xy2_axis_words) return string;
function to_string(constant words : t_xy2_received_axis_words) return string;
function to_axis_words(constant received : t_xy2_received_axis_words) return t_xy2_axis_words; -- type and value per axis, as expect and the scoreboard compare

-- Controller role. SENDCK must be running (the BFM does not drive it); each edge wait is bounded by
-- config.timeout, then an alert with timeout_severity. Starts at the next rising edge (at the current one
-- when called at the time of a rising edge);
-- applies config.error_injection. Back to back when called again without delay. A RAW word is sent as
-- its 20 bits unchanged.
procedure xy2_controller_transmit(
  constant words        : in    t_xy2_axis_words;
  constant msg          : in    string;
  signal   xy2_if       : inout t_xy2_if;
  constant scope        : in    string           := C_BFM_SCOPE;
  constant msg_id_panel : in    t_msg_id_panel   := shared_msg_id_panel;
  constant config       : in    t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT);

-- As transmit, and returns the status words the scan head sent in the same frame (RAW words).
procedure xy2_controller_transmit_and_receive_status(
  constant words        : in    t_xy2_axis_words;
  variable status       : out   t_xy2_received_axis_words;
  constant msg          : in    string;
  signal   xy2_if       : inout t_xy2_if;
  constant scope        : in    string           := C_BFM_SCOPE;
  constant msg_id_panel : in    t_msg_id_panel   := shared_msg_id_panel;
  constant config       : in    t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT);

-- Scan-head role. Returns the first frame whose bit 19 is sampled after the call; drives
-- config.default_status in its status frame if config.status_enabled. Runs the protocol checks.
procedure xy2_scan_head_receive(
  variable words          : out   t_xy2_received_axis_words;
  constant msg            : in    string;
  signal   xy2_if         : inout t_xy2_if;
  signal   terminate_loop : in    std_logic;
  constant scope          : in    string           := C_BFM_SCOPE;
  constant msg_id_panel   : in    t_msg_id_panel   := shared_msg_id_panel;
  constant config         : in    t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT);

-- Compares type and value on the num_axes axes; skips non-matching frames up to max_receptions
-- (0 = until the timeout). A parity error is reported by its own alert, not as a mismatch.
procedure xy2_scan_head_expect(
  constant words_exp      : in    t_xy2_axis_words;
  constant msg            : in    string;
  signal   xy2_if         : inout t_xy2_if;
  signal   terminate_loop : in    std_logic;
  constant max_receptions : in    natural          := 1;
  constant timeout        : in    time             := C_UNDEFINED_TIME;   -- C_UNDEFINED_TIME: config.timeout; 0 ns: none
  constant alert_level    : in    t_alert_level    := ERROR;
  constant scope          : in    string           := C_BFM_SCOPE;
  constant msg_id_panel   : in    t_msg_id_panel   := shared_msg_id_panel;
  constant config         : in    t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT);

-- Drives status (RAW words) in one status frame without receiving it: the frame whose bit 19 is sampled at the
-- current time when called at that falling SENDCK edge, else the next one. No checks. Returns when P is sampled.
procedure xy2_scan_head_transmit_status(
  constant status         : in    t_xy2_axis_words;
  constant msg            : in    string;
  signal   xy2_if         : inout t_xy2_if;
  signal   terminate_loop : in    std_logic;
  constant scope          : in    string           := C_BFM_SCOPE;
  constant msg_id_panel   : in    t_msg_id_panel   := shared_msg_id_panel;
  constant config         : in    t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT);
```

### 5.2 `xy2_vvc` entity

```vhdl
entity xy2_vvc is
  generic(
    GC_ROLE                                  : t_xy2_role       := CONTROLLER;
    GC_NUM_AXES                              : natural range 2 to 3 := 2;
    GC_STATUS_ENABLED                        : boolean          := false;  -- false: status lines neither driven nor sampled
    GC_INSTANCE_IDX                          : natural          := 1;
    GC_XY2_CONFIG                            : t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT; -- num_axes, status_enabled: from the generics above
    GC_CMD_QUEUE_COUNT_MAX                   : natural          := C_CMD_QUEUE_COUNT_MAX;
    GC_CMD_QUEUE_COUNT_THRESHOLD             : natural          := C_CMD_QUEUE_COUNT_THRESHOLD;
    GC_CMD_QUEUE_COUNT_THRESHOLD_SEVERITY    : t_alert_level    := C_CMD_QUEUE_COUNT_THRESHOLD_SEVERITY;
    GC_RESULT_QUEUE_COUNT_MAX                : natural          := C_RESULT_QUEUE_COUNT_MAX;
    GC_RESULT_QUEUE_COUNT_THRESHOLD          : natural          := C_RESULT_QUEUE_COUNT_THRESHOLD;
    GC_RESULT_QUEUE_COUNT_THRESHOLD_SEVERITY : t_alert_level    := C_RESULT_QUEUE_COUNT_THRESHOLD_SEVERITY);
  port(
    xy2_vvc_if : inout t_xy2_if := init_xy2_if_signals(VOID));
end entity;
```

A scan-head instance with `GC_STATUS_ENABLED => false` drives no signal and can observe a link passively.

### 5.3 `vvc_methods_pkg`

```vhdl
constant C_VVC_NAME : string := "XY2_VVC";
signal   XY2_VVCT   : t_vvc_target_record := set_vvc_target_defaults(C_VVC_NAME);
shared variable shared_xy2_vvc_config : t_vvc_config_array(0 to C_VVC_MAX_INSTANCE_NUM - 1) := (others => C_XY2_VVC_CONFIG_DEFAULT);
-- t_vvc_config: framework fields (4.1) + bfm_config + skip_unchanged_frames
-- t_vvc_result is t_xy2_received_axis_words; xy2_vvc_sb : t_generic_sb (element t_xy2_axis_words) in vvc_sb_pkg

-- Controller role. The VVC streams continuously: SENDCK runs from time 0 and reads clock_period and
-- clock_high_time at every rising edge (change both together). Until every axis has sent a position word,
-- frame boundaries without a command are gaps (a frame with command words is still sent); afterwards each
-- frame without a command repeats each axis's last position word (never a command word, never an injected
-- error). insert_delay therefore holds the positions; it does not create a gap. A transmit completes when
-- its last bit has been sampled; await_completion returns when the queue is empty, the stream continues.
-- terminate_current_command and flush_command_queue do not stop the stream. One bit period = one SENDCK
-- period. A controller method on a scan-head instance (or the reverse) raises TB_ERROR.

-- Transmit one frame at the next frame boundary; a RAW word is sent as its 20 bits and never repeated. NO_WORD on an axis within num_axes, or a word on an axis
-- beyond it, raises TB_ERROR. bfm_config.error_injection is copied when this is called (all other config
-- fields are read at execution); with ALL_INSTANCES (multicast) it must be inactive, else TB_ERROR.
procedure xy2_controller_transmit(
  signal   VVCT                : inout t_vvc_target_record;
  constant vvc_instance_idx    : in    integer;
  constant words               : in    t_xy2_axis_words;
  constant msg                 : in    string;
  constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
  constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL);

-- As transmit, and receive the status of the same frame.
procedure xy2_controller_transmit_and_receive_status(
  signal   VVCT                : inout t_vvc_target_record;
  constant vvc_instance_idx    : in    integer;
  constant words               : in    t_xy2_axis_words;
  constant msg                 : in    string;
  constant data_routing        : in    t_data_routing := NA;               -- NA: result queue; TO_SB: scoreboard
  constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
  constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL);

-- Receive the status of the next frame without new words (one repeat frame). TB_ERROR before the stream
-- has started (no frames yet) or when status_enabled is false.
procedure xy2_controller_receive_status(
  signal   VVCT                : inout t_vvc_target_record;
  constant vvc_instance_idx    : in    integer;
  constant msg                 : in    string;
  constant data_routing        : in    t_data_routing := NA;               -- NA: result queue; TO_SB: scoreboard
  constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
  constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL);

-- SYNC low for num_bit_periods more bit periods after the current frame; then the next command or repeat frames.
procedure xy2_controller_insert_gap(
  signal   VVCT                : inout t_vvc_target_record;
  constant vvc_instance_idx    : in    integer;
  constant num_bit_periods     : in    positive;
  constant msg                 : in    string;
  constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
  constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL);

-- Scan-head role. The first frame whose bit 19 is sampled after the command starts. Protocol checks run
-- while a receive or expect executes; nothing is checked while the queue is empty. With skip_unchanged_frames,
-- a receive skips frames equal to the frame the previous receive returned (expect does not change that
-- reference). The comparison is by content, so a setpoint sent twice on purpose is seen once: on the lines
-- it cannot be told from a repeat frame. The first receive (after start, or after the
-- option is switched on) has no reference and returns the next frame. The skipped frames count against
-- bfm_config.timeout: set it above the longest time the DUT holds one position. Every frame carries
-- bfm_config.default_status unless a status is armed.
procedure xy2_scan_head_receive(
  signal   VVCT                : inout t_vvc_target_record;
  constant vvc_instance_idx    : in    integer;
  constant msg                 : in    string;
  constant data_routing        : in    t_data_routing := NA;               -- NA: result queue; TO_SB: scoreboard
  constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
  constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL);

procedure xy2_scan_head_expect(
  signal   VVCT                : inout t_vvc_target_record;
  constant vvc_instance_idx    : in    integer;
  constant words_exp           : in    t_xy2_axis_words;
  constant msg                 : in    string;
  constant max_receptions      : in    natural        := 1;                 -- 0 = until the timeout
  constant timeout             : in    time           := C_UNDEFINED_TIME;  -- C_UNDEFINED_TIME: bfm_config.timeout; 0 ns: none
  constant alert_level         : in    t_alert_level  := ERROR;
  constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
  constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL);

-- Status for the next status frame only; completes at once, so a receive or expect queued right after it
-- receives that frame. A second one waits until the first one's frame has started (at most bfm_config.timeout),
-- so consecutive calls go out in consecutive frames.
procedure xy2_scan_head_transmit_status(
  signal   VVCT                : inout t_vvc_target_record;
  constant vvc_instance_idx    : in    integer;
  constant status              : in    t_xy2_axis_words;
  constant msg                 : in    string;
  constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
  constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL);
```

Plus the framework methods every VVC has (`await_completion`, `insert_delay`, `fetch_result`, `flush_command_queue`, `terminate_current_command`, log enable/disable) and the generated Transaction Info support procedures.

### 5.4 `transaction_pkg` (Transaction Info)

Same structure as `bitvis_vip_spi`; one base transaction, published for every command. Repeat frames and idle status frames are not commands and are not published.

```vhdl
type t_operation is (NO_OPERATION, AWAIT_COMPLETION, AWAIT_ANY_COMPLETION, ENABLE_LOG_MSG, DISABLE_LOG_MSG,
                     FLUSH_COMMAND_QUEUE, FETCH_RESULT, INSERT_DELAY, TERMINATE_CURRENT_COMMAND,
                     CONTROLLER_TRANSMIT, CONTROLLER_TRANSMIT_AND_RECEIVE_STATUS, CONTROLLER_RECEIVE_STATUS,
                     CONTROLLER_INSERT_GAP, SCAN_HEAD_RECEIVE, SCAN_HEAD_EXPECT, SCAN_HEAD_TRANSMIT_STATUS);

type t_base_transaction is record
  operation          : t_operation;
  words              : t_xy2_axis_words;       -- per command, see the table below
  words_exp          : t_xy2_axis_words;       -- expect only
  status             : t_xy2_axis_words;       -- per command, see the table below
  error_injection    : t_xy2_error_injection;  -- as copied into the command
  num_bit_periods    : natural;                -- insert gap only
  vvc_meta           : t_vvc_meta;
  transaction_status : t_transaction_status;
end record;

type t_transaction_group is record
  bt : t_base_transaction;
end record;
-- global_xy2_vvc_transaction : array of t_transaction_group per instance, with trigger signal, as generated
```

Fields hold what the executor itself sends or receives; a field a command does not set keeps its default (D-77):

| Command | `words` | `status` | Other fields |
|---------|---------|----------|--------------|
| `CONTROLLER_TRANSMIT` | words sent | — | `error_injection` |
| `CONTROLLER_TRANSMIT_AND_RECEIVE_STATUS` | words sent | status received (at `COMPLETED`) | `error_injection` |
| `CONTROLLER_RECEIVE_STATUS` | words of the repeat frame (at `COMPLETED`) | status received (at `COMPLETED`) | — |
| `CONTROLLER_INSERT_GAP` | — | — | `num_bit_periods` |
| `SCAN_HEAD_RECEIVE` | words received (at `COMPLETED`) | — | — |
| `SCAN_HEAD_EXPECT` | — | — | `words_exp` |
| `SCAN_HEAD_TRANSMIT_STATUS` | — | status armed | — |

### 5.5 Size

| | BFM procedures | BFM functions | VVC methods | Total |
|---|---|---|---|---|
| `p2l2_vip_xy2` | 5 | 10 (word constructors 4, `xy2_axis_words`, `to_axis_words`, `init_…`, `to_string` 3) | 7 | 22 |
| `bitvis_vip_uart` | 3 | 1 | 5 | 9 |
| `bitvis_vip_sbi` | 16 | 2 | 6 | 24 |
| `bitvis_vip_gpio` | 14 | 0 | 10 | 24 |

XY2 has two roles, each with status; UART has one role. Besides the three `to_string` functions, one per type, the only overload is `xy2_scan_head_transmit_status`, which exists as a BFM procedure and as a VVC method, as `uart_transmit` does. `data_routing` is a defaulted parameter instead of a second overload (4.13).

## 6. Use-case walkthrough

Instances below: controller `GC_INSTANCE_IDX => 1`, scan head `GC_INSTANCE_IDX => 2`; status examples set `GC_STATUS_ENABLED => true`.

**U-1 Continuous stream into a scan-head DUT** — convenient
```vhdl
for i in C_PATH'range loop                           -- C_PATH: array of (x, y) setpoints
  xy2_controller_transmit(XY2_VVCT, 1,
                          xy2_axis_words(xy2_position_16(C_PATH(i).x), xy2_position_16(C_PATH(i).y)),
                          "setpoint " & to_string(i));
  insert_delay(XY2_VVCT, 1, C_HOLD_TIME);           -- repeat frames hold the position
end loop;
await_completion(XY2_VVCT, 1, 10 ms);
```

**U-2 XY2-100-E words, 3 axes** — convenient (`GC_NUM_AXES => 3`)
```vhdl
xy2_controller_transmit(XY2_VVCT, 1,
                        xy2_axis_words(xy2_position_18(18x"3FFFF"),
                                       xy2_command(x"05", x"01"),
                                       xy2_position_16(x"8000")),
                        "max X, command on Y, center Z");
```

**U-3 Gap in the stream** — convenient
```vhdl
xy2_controller_transmit(XY2_VVCT, 1, C_WORDS_A, "frame A");
xy2_controller_insert_gap(XY2_VVCT, 1, 100, "100 bit periods without a word");
xy2_controller_transmit(XY2_VVCT, 1, C_WORDS_B, "frame B");
```

**U-4 Error injection** — convenient
```vhdl
shared_xy2_vvc_config(1).bfm_config.error_injection.word(AXIS_Y).invert_parity := true;
xy2_controller_transmit(XY2_VVCT, 1, C_WORDS_A, "parity error on Y");
shared_xy2_vvc_config(1).bfm_config.error_injection := C_XY2_NO_ERROR_INJECTION;  -- already copied
shared_xy2_vvc_config(1).bfm_config.error_injection.sync_high_bit_periods := 18;
xy2_controller_transmit(XY2_VVCT, 1, C_WORDS_A, "word one bit short");
shared_xy2_vvc_config(1).bfm_config.error_injection := C_XY2_NO_ERROR_INJECTION;
```

**U-5 Status from a scan-head DUT** — convenient
```vhdl
xy2_controller_transmit_and_receive_status(XY2_VVCT, 1, C_WORDS_A, "move and read status");
v_cmd_idx := get_last_received_cmd_idx(XY2_VVCT, 1);
xy2_controller_receive_status(XY2_VVCT, 1, "status while holding", TO_SB);   -- after xy2_vvc_sb.add_expected
await_completion(XY2_VVCT, 1, 1 ms);
fetch_result(XY2_VVCT, 1, v_cmd_idx, v_status);
check_value(v_status(AXIS_X).line_bits(19 downto 18), "01", ERROR, "X status uses the 16-bit format");
```

**U-6 Check words from a controller DUT** — convenient
```vhdl
xy2_scan_head_expect(XY2_VVCT, 2, C_WORDS_A, "first setpoint");
xy2_scan_head_expect(XY2_VVCT, 2, C_WORDS_B, "next setpoint, skipping repeats",
                     max_receptions => 0, timeout => 5 ms);
xy2_scan_head_receive(XY2_VVCT, 2, "any frame");
```

**U-7 Status towards a controller DUT** — convenient
```vhdl
shared_xy2_vvc_config(2).bfm_config.default_status := xy2_axis_words(xy2_raw(C_STATUS_OK), xy2_raw(C_STATUS_OK));
xy2_scan_head_transmit_status(XY2_VVCT, 2, xy2_axis_words(xy2_raw(C_STATUS_WARNING), xy2_raw(C_STATUS_OK)),
                              "warning on X in the next frame");
xy2_scan_head_expect(XY2_VVCT, 2, C_WORDS_A, "the setpoint sent in that frame");
```

**U-8 Timing checks on a controller DUT** — convenient
```vhdl
shared_xy2_vvc_config(2).bfm_config.clock_period_margin := 1 ns;   -- DUT clock from a divided system clock
shared_xy2_vvc_config(2).bfm_config.setup_time          := 20 ns;
-- framing, gap, word-error and clock checks are on by default; then receive or expect as in U-6
```

**U-9 Late start** — convenient: nothing extra; `xy2_scan_head_receive` / `xy2_scan_head_expect` issued at any time return the first frame whose bit 19 is sampled after the command starts.

**U-10 Clock rate** — convenient
```vhdl
-- in the instance: GC_XY2_CONFIG => C_CONFIG_4_MHZ   (clock_period => 250 ns, clock_high_time => 125 ns)
-- or at run time, from the next rising edge on:
shared_xy2_vvc_config(1).bfm_config.clock_period    := 100 ns;
shared_xy2_vvc_config(1).bfm_config.clock_high_time := 50 ns;
shared_xy2_vvc_config(2).bfm_config.clock_period    := 100 ns;   -- the checking scan-head instance
shared_xy2_vvc_config(2).bfm_config.hold_time       := 40 ns;
```

**U-12 Scoreboard** — convenient
```vhdl
shared_xy2_vvc_config(2).skip_unchanged_frames := true;
shared_xy2_vvc_config(2).bfm_config.timeout := 10 ms;  -- above the longest hold of one setpoint
for i in C_PATH'range loop
  xy2_vvc_sb.add_expected(2, C_PATH_WORDS(i));
  xy2_scan_head_receive(XY2_VVCT, 2, "setpoint " & to_string(i), TO_SB);
end loop;
await_completion(XY2_VVCT, 2, 10 ms);
xy2_vvc_sb.report_counters(2);
```
The scan-head instance has `GC_STATUS_ENABLED => false`, so it drives nothing and can sit on a link between two DUTs. Status frames reach the scoreboard through a controller-role instance that drives the link itself (U-5).

## 7. Test plan

### 7.1 Counterpart

**VVC↔VVC and BFM↔BFM loopback**, plus testbench-driven signals where the VIP itself cannot produce the condition. No DUT, so the VIP has no build dependency beyond UVVM.

| What is checked | Counterpart |
|-----------------|-------------|
| Controller output (bit layout, parity, framing, stream) | The scan-head side of the VIP, and an **independent line recorder** in the testbench: a process that samples SYNC and the axis channels on the falling SENDCK edge and records per frame the SYNC-high length, the bits per axis, the time of the rising SYNC edge and the gap length. It decodes nothing; the test compares its bits with bit patterns written out by hand in the test (literal with a comment). This keeps an encoder error that the VIP's own decoder mirrors from passing unseen. |
| Scan-head checks that the controller cannot provoke (wrong or stopped clock, setup/hold violations, `'X'`/`'Z'` on the lines) | The BFM testbench drives SENDCK, SYNC and the channels itself |
| Status (both roles) | Loopback; the recorder also records status bits and the time of each status edge |

No randomized stimulus: the VVC has no random features, so no statistical checks are needed.

### 7.2 Layout

| File | Content |
|------|---------|
| `tb/maintenance_tb/xy2_bfm_tb.vhd` | BFM tests. One process per role (controller BFM, scan-head BFM), synchronized with `await_barrier`, one barrier per step (the two-process pattern of `p2l2_vip_mdio/tb/maintenance_tb/mdio_bfm_tb.vhd`); a SENDCK process with enable, period and high time set by the test; the line recorder. The axis count and status setting come from the BFM config, so one testbench covers 2 and 3 axes. |
| `tb/maintenance_tb/xy2_vvc_tb.vhd` | VVC test sequencer, the line recorder, `GC_TESTCASE` dispatch |
| `tb/maintenance_tb/xy2_vvc_th.vhd` | Test harness: `ti_uvvm_engine` and three links (below) |

Test cases are selected with `GC_TESTCASE` (`if GC_TESTCASE = "…" then`), which HDLRegression discovers from the `--hdlregression:tb` marker, as in the official testbenches.

**Harness links** (all at 500 ns unless a test reconfigures them):

| Link | Axes | Status | Instances |
|------|------|--------|-----------|
| A | 2 | enabled | controller 1, scan head 2, passive scan head 3 (status disabled, drives nothing) |
| B | 3 | enabled | controller 4, scan head 5 |
| C | 2 | disabled | controller 6, scan head 7 |

Three fixed links cover both axis counts, both status settings and passive observation in every run, without a generic sweep in `test.py` (D-49).

### 7.3 Regression infrastructure

- `script/maintenance_script/test.py` copied from `bitvis_vip_gpio` with only the permitted edits: the `print('Verify …')` line, the VIP's library name `p2l2_vip_xy2` in `add_files`. Dependencies are the same as GPIO's (`uvvm_util`, `uvvm_vvc_framework`, `bitvis_vip_scoreboard`, the target-dependent packages); no DUT line. The structural reference's script (`bitvis_vip_spi`) is not used because it carries SPI-only parts: the SBI dependency, the opencores DUT and its `-fsynopsys` options, and a generic sweep over SPI modes (D-48, F-015).
- `script/compile_src.do`, `script/compile_bfm.do`, `script/compile_order.txt`, `script/README.txt` copied from `bitvis_vip_spi`, names adapted only.
- Run from `p2l2_vip_xy2/sim`: `python ../script/maintenance_script/test.py` (HDLRegression picks the simulator; NVC with `-s nvc`).
- Simulators: NVC during development (Stages 5.2–5.3); NVC and GHDL in the final run (Stage 5.4); whether Questa is part of the final run is asked then.

### 7.4 Test cases

Test cases that check an invalid call count the expected `TB_ERROR`/`ERROR` alerts with `increment_expected_alerts`, so the run ends with zero unexpected alerts.

**`xy2_bfm_tb`**

| Test case | Checks | Features | Increment |
|-----------|--------|----------|-----------|
| `transmit_and_receive_word_types` | Every word type with boundary values (0, max), mixed across axes and consecutive frames, with 2 and 3 axes; an 18-bit position with D17 = D16 = 1 vs. a command; recorder bits equal the hand-written patterns | REQ-001, REQ-003, REQ-012, REQ-020 | 1 |
| `back_to_back_transmits` | Two transmits without delay: exactly 20 clock periods between their rising SYNC edges; SYNC low for one bit period; both frames received | REQ-013, REQ-020 | 1 |
| `transmit_raw_words` | A `RAW` word is sent unchanged and returned as `line_bits`; a raw word that forms a valid word is decoded as that word; an undefined type is returned as `RAW` | REQ-033, REQ-020 | 1 |
| `receive_started_mid_word` | A receive started inside a word returns the next whole word | REQ-029 | 1 |
| `invalid_word_arguments` | `TB_ERROR` for: a value longer than its field, `xy2_raw` not 20 bits, `NO_WORD` within `num_axes`, a word beyond `num_axes`; shorter values are zero-extended | REQ-001, REQ-003, REQ-033 | 1 |
| `expect_match_and_mismatch` | Matching frame passes; a mismatch raises one alert naming the axis with expected and received word; `max_receptions` skips non-matching frames; a missing frame raises the alert after `max_receptions`; `max_receptions = 0` with a timeout; `TB_ERROR` for 0 and 0 ns | REQ-021, REQ-031 | 2 |
| `receive_timeout` | Receive and expect alert at the timeout when no frame comes; a frame before it completes the call; expect's own timeout overrides the config | REQ-028 | 2 |
| `parity_error_injection` | Inverted P on chosen axes: a parity-error alert for exactly those axes (16-bit; 18-bit without D17 = D16 = 1); on a command and on an 18-bit position with D17 = D16 = 1 the other type is returned without alert; `NO_ALERT` makes it silent | REQ-015, REQ-022 | 2 |
| `type_bits_error_injection` | Custom type bits on 16-bit, 18-bit and command words: recorder bits equal the custom bits with P over the bits sent; combined with inverted P; undefined types raise the word-error alert; `TB_ERROR` for a word error on a `RAW` axis | REQ-016, REQ-022 | 2 |
| `sync_length_error_injection` | SYNC high for M = 1, 18 and 21 bit periods: exact SYNC length and data bits per the truncate/zero rule; exactly one framing alert each; the next frame is received correctly | REQ-017, REQ-025, REQ-029 | 2 |
| `status_transfer` | Transmit-and-receive-status returns the status of the same frame bit-exact with 2 and 3 axes; status lines change only on falling edges half a period after the forward bit; status cut off when SYNC falls early and `'0'` after bit 0 in a long frame; `TB_ERROR` for transmit-and-receive-status with a SYNC length other than 19; two transmit-and-receive-status calls are back to back (20 periods between the rising SYNC edges); `TB_ERROR` for transmit-and-receive-status with status disabled and for a `default_status` word other than `RAW` on an axis in use; with status disabled the status lines stay `'Z'` | REQ-007, REQ-019, REQ-030 | 3 |
| `clock_rates` | Words and status at 500, 250 and 100 ns (at 100 ns with `hold_time` lowered) | REQ-004 | 3 |
| `clock_period_check` | A period outside `clock_period ± clock_period_margin` raises one alert; inside the margin none; a stopped clock raises the alert one period plus margin after the last rising edge, before the receive timeout; a receive called before SENDCK has started raises no clock alert and receives the first frame; a gap with the clock running raises no clock alert; receive, expect and transmit-status raise `TB_ERROR` and return at once without driving the status lines with `clock_period` 0 ns or `clock_period_margin` < 0 ns | REQ-024, REQ-027 | 4 |
| `setup_hold_check` | Data changing on the rising edge passes; SYNC or a channel changing closer to the falling edge than `setup_time` or `hold_time` raises the alert; `NO_ALERT` switches it off | REQ-026 | 4 |
| `gap_check` | A gap raises one alert, also when SYNC fell before the call; back-to-back frames and SYNC low before the first word raise none; `NO_ALERT` switches it off | REQ-032 | 4 |
| `invalid_line_levels` | `'X'`/`'Z'` on a channel: `RAW` with the sampled bits and a word-error alert; on SYNC: framing alert; on a status line: returned as sampled, no alert | REQ-020, REQ-022, REQ-025 | 4 |
| `transmit_without_clock` | A controller transmit with SENDCK stopped raises the timeout alert and returns | REQ-012 | 4 |
| `transmit_status_without_receive` | Transmit-status drives the given status in one frame, read back bit-exact by transmit-and-receive-status; called at the falling edge that samples bit 19 it drives that frame, otherwise the next; cut off when SYNC falls early; timeout alert without frames; `TB_ERROR` with status disabled and for a word other than `RAW` | REQ-030 | 7 |

**`xy2_vvc_tb`**

| Test case | Checks | Features | Increment |
|-----------|--------|----------|-----------|
| `sendck_generation` | SENDCK runs from time 0 with no commands, with the configured period and high time; a change at time 0 applies from the first rising edge, a change during a word at the next period; an invalid pair raises `TB_ERROR` and the last valid values stay | REQ-010, REQ-011 | 5a |
| `transmit_and_receive` | VVC transmit to VVC receive/expect on links A (2 axes) and B (3 axes), all word types, `fetch_result` | REQ-001, REQ-002, REQ-003, REQ-006, REQ-012, REQ-020 | 5a |
| `continuous_stream` | Gaps (SYNC and channels `'0'`) until every axis has sent a position, with 2 and 3 axes, also after a frame with command words, a raw word or a rejected frame; then repeat frames of the last position words only; N queued frames take exactly N × 20 periods; `insert_delay` (time and cycles, ending on a falling edge and in the low phase before a boundary, also as the last command) holds the positions and the next frame starts at the first frame boundary after it; a command waits at most one bit period before and at most one frame after the stream has started; `await_completion` waits for commands queued in a gap or during a repeat frame and returns while the stream runs | REQ-013, REQ-014, REQ-033, REQ-006 | 5b |
| `role_and_argument_errors` | `TB_ERROR` for a command of the other role, `NO_WORD` within `num_axes`, a word beyond it, a run-time change of `num_axes` or `status_enabled`, also while repeat frames run between commands; `insert_delay` with a number of cycles uses the configured `clock_period`, and raises `TB_ERROR` with 0 ns | REQ-001, REQ-002, REQ-006 | 5a |
| `error_injection` | Parity, type-bit and SYNC-length injection through the VVC; the copy at call time ("set, call, set back" injects exactly one frame); the repeat frames after it are correct; a transmit to `ALL_INSTANCES` with error injection set raises `TB_ERROR` and is sent without it; without error injection it is sent | REQ-014, REQ-015, REQ-016, REQ-017 | 6 |
| `insert_gap` | `transmit A; insert-gap N; transmit B` gives SYNC low for exactly N + 1 bit periods and B framed on a rising edge; a gap without a following transmit continues with repeat frames of A; the scan head's gap alert fires with the default configuration and not with `NO_ALERT` | REQ-018, REQ-032 | 6 |
| `status_commands` | Transmit-and-receive-status and receive-status return the status of their frame; queued status commands and transmits stay back to back (20 periods between rising SYNC edges); receive-status before the stream has started raises `TB_ERROR` and sends nothing to the scoreboard (`TO_SB`); `default_status` in every frame; transmit-status for exactly one frame, then the default; two transmit-status in a row go out in consecutive frames; a changed default from the next frame on; an invalid `default_status` raises one `TB_ERROR`; transmit-status with a word other than `RAW` raises `TB_ERROR` | REQ-013, REQ-019, REQ-030 | 7 |
| `status_disabled` | Link C: controller status commands raise `TB_ERROR`; the scan head leaves the status lines `'Z'`; link A: the passive scan head 3 drives nothing and receives the same frames as scan head 2 | REQ-007, REQ-002 | 7 |
| `clock_reconfiguration` | Link A reconfigured during initialization to 250 ns and 100 ns: words and status received, no checker alerts | REQ-004, REQ-011 | 7 |
| `stream_reception` | Against a repeating stream: expect with `max_receptions = 0` over the distinct positions; receive with `skip_unchanged_frames`; skipped frames count against the timeout; a receive queued with no frames (link C before the first position) times out; a receive started late returns the next whole frame; with `clock_period` 0 ns a receive with `skip_unchanged_frames` raises only `TB_ERROR` and completes at once | REQ-028, REQ-029, REQ-031 | 8 |
| `scoreboard` | Scan-head receive with `TO_SB` (also from the passive scan head 3) against `add_expected`; controller status with `TO_SB`; mismatches counted by the scoreboard; a receive with `TO_SB` that times out leaves the scoreboard counters unchanged | REQ-019, REQ-023 | 8 |
| `scan_head_checks` | Through the VVC: the scan head's period check fires when link C's controller runs at another period; severities set in `shared_xy2_vvc_config` take effect | REQ-022, REQ-024, REQ-025 | 8 |
| `framework_methods` | `terminate_current_command` ends `insert_delay`, insert-gap and a waiting receive, a started frame completes; `flush_command_queue` keeps the stream running; multicast/broadcast; Transaction Info published once per command, with the fields of 5.4, and not for repeat frames or idle frames. The log message of the repeat start is not checked by a test (D-78) | REQ-006 | 8 |

### 7.5 Mutation checks

Run in Stage 5.4, each on a scratch copy of the source; each must make at least one test case fail: P over bits 18..1 only; bit 0 sent first; a command word repeated in repeat frames; an injected error repeated; SYNC high for 18 instead of 19 bits; status driven on the rising instead of the falling edge; error injection read at execution instead of at call time; setup and hold limits swapped.

## 8. Increments

| Increment | Goal (one sentence) | Features | Size |
|-----------|---------------------|----------|------|
| 1 – BFM transfer | Send and receive frames of every type with the BFMs, back to back and from the middle of a word. | Axes (REQ-001), word types (REQ-003), transmit (REQ-012, REQ-013 BFM part), receive (REQ-020), synchronization (REQ-029), raw words (REQ-033) | M |
| 2 – BFM expect and error injection | Check received frames and inject and detect parity, type-bit and SYNC-length errors. | Expect (REQ-021), error injection (REQ-015, REQ-016, REQ-017), word-error and framing alerts (REQ-022, REQ-025), timeout (REQ-028), skip in expect (REQ-031 a) | M |
| 3 – BFM status | Drive and receive status in the frame of the forward words, at all clock rates. | Status enable (REQ-007), receive status (REQ-019), drive status (REQ-030), clock rates (REQ-004) | S |
| 4 – BFM timing checks | Report clock, setup/hold, gap and line-level problems while receiving. | Period and clock stop (REQ-024, REQ-027), setup/hold (REQ-026), gaps (REQ-032), `'X'`/`'Z'` samples, transmit without clock | M |
| 5a – VVC basics and SENDCK | Generate SENDCK in the VVC and transfer queued frames from controller to scan head with transmit, receive and expect commands. | Role (REQ-002), VVC basics (REQ-006), SENDCK (REQ-010, REQ-011) | M |
| 5b – VVC continuous stream | Run the stream process: gaps before the first positions, then repeat frames, back to back with queued frames that the executor posts as requests. | Back to back and repeat frames (REQ-013, REQ-014), REQ-006 with a running stream | M |
| 6 – VVC error injection and gaps | Inject errors and gaps through VVC commands without disturbing the stream. | Error injection copied at call time (REQ-015…REQ-017), insert-gap (REQ-018), gap check in the VVC (REQ-032) | M |
| 7 – VVC status | Transfer status in both roles through the VVC; the scan head's status process drives the status frames (4.8). | Status commands (REQ-019, REQ-030), BFM transmit-status, status disabled and passive observation (REQ-007), clock rates (REQ-004) | M |
| 8 – VVC reception, scoreboard and Transaction Info | Receive a repeating stream, send results to the scoreboard, publish Transaction Info and complete the framework methods. | Skip repeated frames (REQ-031), scoreboard (REQ-023), checks through the VVC (REQ-022, REQ-024, REQ-025), REQ-006 remainder | M |

The `-- XY2` block in `adaptations_pkg` is added in Stage 5.1, because the generated VVC needs its constants from the first compile; the other shared files (section 9.2) follow in Stage 5.4.

## 9. Integration checklist

Precedent: merge `f866382d` (`p2l2_vip_mdio`, the most recent VIP added to this repository). Per-VIP files are taken from official VIPs first.

### 9.1 VIP's own files

| File | Source | Note |
|------|--------|------|
| `src/*.vhd` | generator, then implementation | headers per 4.2 |
| `tb/maintenance_tb/xy2_bfm_tb.vhd`, `xy2_vvc_tb.vhd`, `xy2_vvc_th.vhd` | new (7.2) | |
| `script/maintenance_script/test.py` | `bitvis_vip_gpio` | permitted edits only (7.3) |
| `script/compile_src.do`, `script/compile_bfm.do`, `script/compile_order.txt`, `script/README.txt` | `bitvis_vip_spi` | names only |
| `LICENSE.TXT` | `p2l2_vip_mdio` | 4.2 |
| `README.TXT`, `CHANGES.TXT`, `VERSION.TXT` | `bitvis_vip_spi` wording | `VERSION.TXT` 1.0.0; `CHANGES.TXT` v1.0.0 with `Released: 2026-XX-XX` as in `p2l2_vip_mdio` |
| `.gitignore` | `bitvis_vip_spi` (`sim/*`) | |
| `doc/xy2_bfm.html`, `doc/xy2_vvc.html` | `bitvis_vip_spi/doc/` | redirects to `vip_xy2.html#bfm` / `#vvc` (Phase 6) |
| `doc/xy2_100_*.md` | workflow documents | committed (startup decision); `doc/evidence/` is ignored by its own `.gitignore` |
| `literature/` | — | **not committed and not ignored**: add files to Git individually, not with `git add p2l2_vip_xy2` |

### 9.2 Shared files (scope for approval)

| File | Change (pattern from the precedent) | Read by / verified with |
|------|-------------------------------------|-------------------------|
| `script/component_list.txt` | append `p2l2_vip_xy2` | `script/compile_all.sh`, `compile_all.do`: compile all with NVC from a scratch folder |
| `uvvm_util/src/adaptations_pkg.vhd` | block `-- XY2` with `C_XY2_VVC_CMD_STRING_MAX_LENGTH` and `C_XY2_VVC_MAX_INSTANCE_NUM`, after `WISHBONE` (alphabetical, as MDIO) | VIP compile; regression |
| `misc/context/uvvm_all_context.vhd` | `library p2l2_vip_xy2; context p2l2_vip_xy2.vvc_context;` at the end | compile all, then compile the context |
| `release/code_conventions/uvvm.yaml` | `'XY2_VVCT'` in `case_exceptions` | VSG run over the VIP |
| `versions.txt` | `p2l2_vip_xy2, version v1.0.0` at the end | review |
| `vhdl_ls.toml` | `p2l2_vip_xy2.files` block (target-dependent packages + `p2l2_vip_xy2/**/*.vhd`) | review (TOML syntax) |
| `doc/source/index.rst` | `vip_xy2.rst` after `vip_wishbone.rst` | Sphinx build (Phase 6) |
| `doc/source/vip_xy2.rst` | new (Phase 6) | Sphinx build |

Not in scope: FuseSoC `.core` files (D-51), CI workflows (they list no VIPs), `script/copy_td_files_to_vips.py`.

**Merge conflicts:** branch `p2l2_vip_pwm` changes the same seven shared files. Appends at the end (`component_list.txt`, `versions.txt`, context, `vhdl_ls.toml`, `uvvm.yaml`) will conflict at the same line; the conflict is resolved by keeping both entries.

## 10. Open questions

None.

## 11. Decision log

| ID | Question | Decision | Reason | Date / approval |
|----|----------|----------|--------|-----------------|
| D-1 | Which roles? | Controller and scan head, chosen per instance | General-purpose VVC: DUTs exist on both sides | User, 2026-12-01 |
| D-3 | How many axes? | 2 (X/Y) or 3 (X/Y/Z) per instance, all axes in one frame | Axes share clock and SYNC (spec §2) | User, 2026-12-01 |
| D-4 | Which word types? | 16-bit position, 18-bit position, command | XY2-100 and XY2-100-E both in use | User, 2026-12-01 |
| D-5 | How is SENDCK controlled in the controller role? | Generated continuously by the VVC from configuration, without clock commands; reconfigurable at least during initialization | The user does not want separate clock commands; the spec requires a continuously running clock (§6) | User, 2026-12-01 |
| D-7 | How is the duty cycle set? | As a configuration setting | Spec §6: fixed per link, not specified by the sources | User, 2026-12-01 |
| D-8 | Which errors can be injected? | Inverted parity, custom type bits, SYNC high too long or too short; gaps per D-17 | User's test needs (U-3, U-4); setup/hold injection is out of scope | User, 2026-12-01 |
| D-9 | How are DUT timing problems reported in the scan-head role? | As alerts with configurable severity while receiving | User, U-8 | User, 2026-12-01 |
| D-11 | Passive monitoring and scoreboard? | Scoreboard via `TO_SB` on the scan-head role; no separate monitor entity | With status disabled, the scan-head role drives no signals, so it already observes passively; this matches the official VIPs | User, 2026-12-01 |
| D-12 | Signal model? | Single-ended, active high; a differential adapter stays outside the VVC | General-purpose VVC (spec §2) | User, 2026-12-01 |
| D-13 | Support the "data bits only" parity variant? | No; P is always computed over bits 19..1 (spec §4) | The majority of projects implement and specify it that way; the variant comes only from S3 | User, 2026-12-01 |
| D-14 | What happens when the clock is reconfigured while a word is being sent? | The change takes effect at the next clock period; the VVC does not block or delay it | Simple and predictable; spec §6 already requires a constant clock during operation, so this is the testbench's responsibility | User, 2026-12-01 |
| D-15 | What does the controller-role VVC send when no transmit command is ready? | It streams continuously, repeating the last positions back to back; the BFM sends one frame per call and the testbench repeats | Real controllers stream continuously; the VVC should behave the same without the testbench feeding every frame | User, 2026-12-01 |
| D-16 | Support status from the scan head? | Serial status channels (spec §7.2) optional per instance, in both roles, as raw 20-bit values (or to the scoreboard); no format or meaning. The STATUS level (§7.1) stays out of scope. | Status is needed in some testbenches, but its format and content are vendor specific | User, 2026-12-01 |
| D-18 | What does a repeat frame contain? | Each axis's last position word; commands are not repeated; the stream starts once every axis has sent a position, with gaps before | No invented default position; the DUT does not execute a command twice | User, 2026-12-01 |
| D-19 | Are injected errors repeated? | No; repeat frames are always correct | An injected error affects exactly one frame | User, 2026-12-01 |
| D-21 | How does the controller-role sequencer get status frames? | A separate receive-status command, concurrent with the stream, returning raw bits or sending them to the scoreboard; no expect-status | The testbench interprets status anyway | User, 2026-12-01 |
| D-22 | What does the scan-head role drive on the status channels? | A configurable default status frame in every frame; a status command overrides it for the next frame only | Matches a scan head reporting a steady state with occasional events | User, 2026-12-01 |
| D-23 | How are repeats handled when receiving a stream? | Expect with a maximum number of skipped frames; receive with an optional "skip unchanged frames" setting (default off) | `uart_expect` precedent (`max_receptions`); keeps repeats out of the scoreboard | User, 2026-12-01 |
| D-24 | Is the gap check on by default? | Yes | The VVC itself streams continuously, so a gap usually means a DUT problem; testbenches for gap-producing DUTs disable it | User, 2026-12-01 |
| D-25 | How are gaps produced? | Only by a queued insert-gap command with a length in bit periods; no configuration switch | A config switch takes effect outside queue order (easy to switch back before the gap happens), turns every empty-queue moment into a gap, and gives `insert_delay` two meanings; the command is ordered and exact. Chosen over a gap field in the transmit error injection because it can also be placed during a repeat phase. | User, 2026-12-01 |
| D-26 | Is an exact repeat count per frame needed? | No; `insert_delay` holds positions for a time, quantized to whole frames. An exact count is obtained by queuing the same frame several times. | Time-based holding covers trajectory pacing; queued transmits are already back to back | User, 2026-12-01 |
| D-27 | One VVC or one per role; how are the two directions handled? | One `xy2_vvc` with generic `GC_ROLE` and one channel. Status is handled in the frame it belongs to: `xy2_controller_transmit_and_receive_status` and `xy2_controller_receive_status`; on the scan head, receive/expect drive the frame's status and `xy2_scan_head_transmit_status` arms the next frame. | Status shares the SYNC frame with the forward words (like MISO/MOSI in SPI); one queue, one config per instance, no channel argument. Considered: TX/RX channel entities (UART), which run status in parallel but need a channel argument and per-channel configs. | User, 2026-12-01 |
| D-29 | How is SENDCK generated and how does a config at time 0 reach it? | A process reads `clock_period`/`clock_high_time` at every rising edge; initial values from the generic; the first low phase uses the generic | Clock generator VVC precedent; a delta-cycle race at time 0 cannot be avoided otherwise (REQ-011 adjusted) | User, 2026-12-02 (Phase 3 approved) |
| D-30 | Signal types? | Interface record `t_xy2_if` of `std_logic`, `inout`, all fields `'Z'` initially; `std_ulogic` everywhere else | Role-dependent directions need `inout`, and several drivers need resolution; this is the project rule "std_logic only where resolution is needed". Considered: two role entities with fixed `std_ulogic` ports. | User, 2026-12-01 |
| D-31 | How are words represented? | Word = type (`NO_WORD`, `POSITION_16`, `POSITION_18`, `COMMAND`, `RAW`) + 20-bit right-aligned value, built by constructor functions; the words of one frame = `t_xy2_axis_words`; status words are `RAW` | One type for forward words, status, results and the scoreboard element; "axis words" instead of "frame" or "frame" (S4 calls one word a frame) | User, 2026-12-01 |
| D-32 | Error injection per call or in the config? | Config field `bfm_config.error_injection`; the VVC transmit methods copy it into the command when called | No extra parameter in the call; copying at call time keeps "set, call, set back" correct and keeps queue order (D-25) | User, 2026-12-01 |
| D-33 | Where do the protocol checks run, and how is a check switched off? | Inside the scan-head BFM procedures (active while receiving, D-9); each check has a severity field, `NO_ALERT` switches it off; clock stop is detected by the period check | One meaning per kind of parameter; no extra enable flags or special time values | User, 2026-12-01 (Q-4 a) |
| D-34 | Receive timeout as parameter or config? | Config field `timeout` (default 1 ms) and a `timeout` parameter of expect with `C_UNDEFINED_TIME` = use the config; 0 ns = no timeout | `uart_expect` precedent; long holds with `max_receptions => 0` need a per-call timeout | User, 2026-12-01 (Q-3 b) |
| D-35 | Which optional UVVM features? | Scoreboard and Transaction Info included; Unwanted Activity Detection, monitor, `inter_bfm_delay` and VVC error-injection probabilities excluded | 4.4; the stream and status run continuously, so there is no idle period for UAD | User, 2026-12-02 (Phase 3 approved) |
| D-36 | How are status channels and the axis count set? | Generics `GC_NUM_AXES` and `GC_STATUS_ENABLED`, copied into `bfm_config` at start (those fields of `GC_XY2_CONFIG` are ignored); a run-time change raises `TB_ERROR` | One generic per common instance setting instead of a full config constant; the BFM still reads them from its config; SPI `GC_MASTER_MODE` precedent | User, 2026-12-01 (Q-6 b) |
| D-37 | Naming, library, header | Name `xy2` (VVC, packages, target, library `p2l2_vip_xy2`); methods `xy2_controller_*` / `xy2_scan_head_*` with `_status` for status operations; Apache-2.0 header of `p2l2_vip_mdio` | `xy2` covers the protocol family (XY2-100/-200/-100-E) and reads better; role names as in SPI/I2C | User, 2026-12-01 (Q-5) |
| D-38 | Passive observation of status? | Not supported; status reaches the scoreboard through a controller-role instance that drives the link (U-12 narrowed) | No use case needs a passive controller; can be added later without changing the API | User, 2026-12-01 (Q-1 a) |
| D-39 | Duty cycle form? | `clock_high_time`, as in the clock generator VVC | Official precedent; an invalid pair raises `TB_ERROR` | User, 2026-12-01 (Q-2 a) |
| D-40 | Guard the controller transmit against a stopped SENDCK, and how? | Each wait for a rising SENDCK edge is bounded by `config.timeout`, then an alert with `timeout_severity`; no `terminate_loop` | No official transmit/write BFM takes `terminate_loop` (only receive, expect, poll); terminating would leave a half-sent frame. The timeout turns a hang in a BFM-only testbench into an alert without changing the API. | User, 2026-12-02 |
| D-41 | Overloads with and without `data_routing`? | One method each; `data_routing` after `msg`, default `NA` | The official overloads keep the signature from before `data_routing` was added (UVVM v2 2020.03.30); a new VVC has no earlier callers. Deviation from all official VIPs, caught at compile time (4.13) | User, 2026-12-02 |
| D-42 | Can a scan-head receive hang when no frames arrive? | No: a receive or expect starts at once; status frames are driven by the status process alongside (D-71) | Otherwise a queued receive never starts and its timeout never fires | User, 2026-12-02 (Q-10 a) |
| D-43 | Sampled values other than `'0'`/`'1'`? | Forward word: `RAW` with the bits as sampled plus word-error alert; SYNC: framing alert; status: returned as sampled, no alert | Reports a broken line instead of hiding it with `to_x01`; status is not interpreted | User, 2026-12-02 (Q-11 a) |
| D-44 | Status in a frame with injected SYNC length? | Controller: `transmit_and_receive_status` with `sync_high_bit_periods` other than 19 raises `TB_ERROR`; scan head drives status while the frame lasts, cut off early or `'0'` after bit 0 | No 20-bit status exists in such a frame; framing errors are injected with transmit | User, 2026-12-02 (Q-12 a) |
| D-45 | Which word types may a controller transmit? | `POSITION_16`, `POSITION_18`, `COMMAND` and `RAW`; `RAW` is sent as its 20 bits unchanged, never repeated, word errors do not apply to it (REQ-033) | Any line pattern can be sent directly, also ones error injection cannot produce | User, 2026-12-02 (Q-13 b) |
| D-46 | What does Transaction Info publish? | One base transaction per command (operation, words, expected words, status, error injection, gap length); repeat frames and idle frames are not published | Same structure as `bitvis_vip_spi`; idle actions are not commands | User, 2026-12-02 (Q-15) |
| D-47 | How do `skip_unchanged_frames` and `timeout` work together? | Skipped frames count against `timeout`; documented in the receive comment and U-12 (set `timeout` above the longest hold); the first receive has no reference and returns the next frame | No extra parameter (per-call receive timeout declined); the trap is visible where the option is used | User, 2026-12-02 (Q-14 a) |
| D-48 | Which regression script? | `test.py` from `bitvis_vip_gpio` with the permitted edits; `.do` scripts and `compile_order.txt` from `bitvis_vip_spi` | SPI's `test.py` carries SPI-only dependencies, DUT options and a generic sweep (F-015); GPIO's needs only name/library edits, as for `p2l2_vip_mdio` | User, 2026-12-02 (Phase 4 approved) |
| D-49 | How are both axis counts and status settings covered? | Three fixed links in the harness (2 axes + status + passive observer, 3 axes + status, 2 axes without status); no generic sweep | Every run covers every combination; `test.py` stays within the permitted edits | User, 2026-12-02 (Phase 4 approved) |
| D-50 | How is the controller output checked independently of the VIP's decoder? | A line recorder process in each testbench that only collects bits and times; tests compare with hand-written bit patterns | An encoder error that the decoder mirrors would otherwise pass loopback | User, 2026-12-02 (Phase 4 approved) |
| D-51 | FuseSoC `.core` file for XY2? | None for now, as `p2l2_vip_mdio` | The open `p2l2_vip_pwm` PR adds a `.core` file; follow the decision made there | User, 2026-12-02 (Q-16 a) |
| D-52 | Increment 5 in one piece? | Split into 5a (VVC basics and SENDCK) and 5b (continuous stream) | The continuous stream gets a diff of its own for review | User, 2026-12-02 (Phase 5 start) |
| D-53 | When are the XY2 constants added to `adaptations_pkg`? | In Stage 5.1, the other shared files in Stage 5.4 | The generated VVC aliases them from the first compile; a local copy first would be one more edit to undo | User, 2026-12-02 (Phase 5 start) |
| D-54 | `inter_bfm_delay` is read by the framework: drop it anyway? | Kept in `t_vvc_config`, not applied by the executor, documented as not applicable | Without it the VIP does not compile (F-017); `bitvis_vip_clock_generator` precedent | User, 2026-12-02 (Stage 5.1, S-4) |
| D-55 | `parent_msg_id_panel` in `t_vvc_config`? | Left out; kept in the command record and the method parameter | The framework never reads the config field (F-018); generator and `p2l2_vip_mdio` omit it | User, 2026-12-02 (Stage 5.1, S-5) |
| D-56 | Keep the deprecated `cmd_queue_*`/`result_queue_*` config fields? | Kept, with the generator's "DEPRECATED" comments | The framework does not read them (F-019), but every official VIP has them; keeping them avoids a convention deviation | User, 2026-12-02 (Stage 5.1, S-10) |
| D-57 | How do the two processes of `xy2_bfm_tb` synchronize? | `await_barrier`, one barrier per step | The pattern `p2l2_vip_mdio/tb/maintenance_tb/mdio_bfm_tb.vhd` actually uses (F-020) | User, 2026-12-02 (Q-17) |
| D-58 | Word constructors pure or impure? | `impure function` | They raise TB_ERROR through UVVM's alert handling (shared variables), which a pure function may not call; UVVM declares `normalize_and_check` impure for the same reason. Callers see no difference | User, 2026-12-02 (increment 1) |
| D-59 | What does a BFM transmit leave on the channels after its frame? | The parity bit, until the next transmit; SYNC `'0'` | Driving `'0'` at the next rising edge needed a scheduled assignment timed from the config (wrong when the testbench clock differs) and a cancel by re-driving the resolved line value for back-to-back calls; the lines carry no information outside a word | User, 2026-12-02 (increment 1 review) |
| D-60 | What do receive and expect return for a frame with a framing error? | `RAW` with the sampled bits from bit 19 down (unsampled `'U'`), no decoding; receive returns at the end of the frame; expect counts it as non-matching | One injected framing error gives exactly one alert (REQ-025); decoding a cut or long frame would add parity or word-error alerts | User, 2026-12-02 (Q-18) |
| D-61 | A transmit after transmit-and-receive-status, which returns at the rising edge that starts the next frame, would start one edge late | A transmit (both procedures) called at the time of a rising SENDCK edge starts at that edge; otherwise at the next one | Keeps back-to-back frames after status transmits (REQ-013); a testbench calling transmit right after a rising edge also starts at once | User, 2026-12-02 (Q-19, increment 3) |
| D-62 | What does the BFM transmit-and-receive-status do with `status_enabled = false`? | `TB_ERROR`, nothing sent | Same rule as the VVC status commands; the VVC can rely on the BFM check | User, 2026-12-02 (Q-20, increment 3) |
| D-63 | What does the scan head leave on the status lines between frames? | The last driven bit until the next status frame (`'Z'` if never driven) | Status bit 0 must stay until the controller samples it at the next rising edge, after the receive has returned; driving `'0'` later would need an assignment timed from the config, as in D-59 | User, 2026-12-02 (Q-21, increment 3) |
| D-64 | Should `t_xy2_if` hold the axis lines as arrays indexed by `t_xy2_axis` (`channel(AXIS_X)`, `status(AXIS_X)`), so the BFM needs no per-axis access helpers? | No: named fields `channel_x` … `z_stat` stay | A purely internal array view is not possible in VHDL (no signals in a package body or procedure; an alias cannot join separate fields; an aggregate target would also drive unused axes). The public array form would shorten the BFM by four small helpers but give users longer names that no longer match the spec's signal names | User, 2026-12-02 (increment 3 review) |
| D-65 | How do the scan-head timing checks decide in cases the rules leave open? | A too long period is reported by the clock-stop alert when `clock_period + clock_period_margin` has passed (one alert, same severity); the gap threshold is `clock_period + clock_period_margin`; at most one setup/hold alert per edge; the hold window of the returning edge is not checked | A period cannot be known to be too long before its edge comes, and reporting it again at the edge would give two alerts for one fault; the margin applies to every timing comparison | Claude, 2026-12-02 (increment 4); approved by the user, 2026-12-02 |
| D-66 | What does the SENDCK process do with an invalid clock pair, beyond keeping the last valid values? | An invalid pair is reported once, until the configuration changes again; an invalid pair in `GC_XY2_CONFIG` raises `TB_ERROR` at time 0 and SENDCK uses the `C_XY2_BFM_CONFIG_DEFAULT` values | A report at every rising edge would fill the log with the same alert and make the count depend on how long the test waits; at time 0 there are no last valid values to keep | Claude, 2026-12-02 (increment 5a); approved by the user, 2026-12-03 |
| D-67 | When is a run-time change of `num_axes` or `status_enabled` detected, and what does the VVC use afterwards? | When the next command starts; `TB_ERROR`, then both fields are set back to the generics and the command runs with them | The executor reads the configuration when a command starts; setting the fields back gives one alert per change and keeps the instance consistent with what its generics say it drives | Claude, 2026-12-02 (increment 5a); approved by the user, 2026-12-03 |
| D-68 | What does `insert_delay` with a number of cycles do with an unusable `clock_period`? | `TB_ERROR` and no delay when `clock_period` is not above 0 ns, in both roles; otherwise cycles × `clock_period` of the VVC configuration | The generator template checks only for `C_UNDEFINED_TIME`; 0 ns would silently give no delay and a negative value stops the simulator without a UVVM alert. Using the period SENDCK actually runs is left to increment 5b, which reworks `insert_delay` for the stream (F-030) | User, 2026-12-03 (Q-22 a, increment 5a) |
| D-70 | Which period does `insert_delay` with a number of cycles use on a controller, given that SENDCK keeps the last valid values after rejecting an invalid pair? | Cycles × `clock_period` of the VVC configuration, as D-68, in both roles | The delay ends at a frame boundary anyway, so the difference only shows after an invalid pair, which has already raised `TB_ERROR`; one rule for both roles. Considered: counting rising SENDCK edges on a controller, exact on the line but different from the scan head | User, 2026-12-03 (Q-23 a, increment 5b) |
| D-71 | Where does the line activity run that goes on without commands (repeat frames, gap bits, status frames)? | In a separate process per role (stream process: controller; status process: scan head with status enabled), fed by requests from the executor, which stays as generated | Precedent: `bitvis_vip_clock_generator` and the p2l2 PWM and rotary-encoder VVCs run their continuous output in a separate process; no official executor acts while its queue is empty. Running the stream in the executor replaced the generated fetch and with it the framework bookkeeping: `await_completion` returned before a queued command (F-031, fixed only by an interpreter writing the activity register), `executor_is_busy` had to be managed by hand (F-033), and `INSERT_DELAY` needed its own loop. Considered: keeping the idle actions in the executor (fewer processes, no handshake) | User, 2026-12-03 (change after approval of Phase 3 – VVC architecture, F-034); design approved by the user, 2026-12-03 |
| D-72 | When does an insert-gap command complete? | At the falling SENDCK edge of the last gap bit (where the scan head samples it), as a frame completes at the falling edge of its parity bit; terminated: at once, and the gap ends at the next bit boundary | A request posted at the rising edge where the gap ends would wait for the next boundary and lengthen the gap by one bit period; completing half a bit earlier keeps `transmit; insert-gap N; transmit` at exactly N + 1 bit periods of SYNC low | Claude, 2026-12-03 (increment 6); approved by the user, 2026-12-09 |
| D-73 | How many `TB_ERROR` does a transmit to `ALL_INSTANCES` raise when several instances have error injection set? | One, naming the first instance found | The error is about the call, not about each instance; one alert per instance would make the expected-alert count depend on the configuration of unrelated instances | Claude, 2026-12-03 (increment 6); approved by the user, 2026-12-09 |
| D-74 | Where does the code that drives one status frame for the VVC's status process live? A private BFM helper is not visible to the VVC (F-037) | Public BFM procedure `xy2_scan_head_transmit_status`; called at the falling edge that samples bit 19 it drives that frame, otherwise the next | One implementation of the status timing for receive and the VVC, and BFM users can drive a status without receiving. The rule for a call at the frame-start edge lets the status process choose between the armed and the default status at the frame start; a status chosen when the call starts waiting would miss a status armed later. Considered: a procedure local to the VVC's status process (no API change, but the status timing in two places) | User, 2026-12-09 (Q-24) |
| D-75 | A status frame returns at the next frame boundary, before the executor can post its next request (F-038). Keep queued frames back to back? | Yes: after a status frame the stream process waits within that time step until the executor has posted the next request or reported that none follows | With a status read on every setpoint (U-5) an extra repeat frame after each status command would halve the setpoint rate. Considered: accepting one repeat frame after each status command | User, 2026-12-09 (Q-25) |
| D-76 | What does a transmit-status do while a status armed earlier has not gone out yet? | It waits until that status's frame has started, at most `bfm_config.timeout`, then arms its own; `terminate_current_command` ends the wait | Queued commands should all take effect, in order; replacing the earlier status would lose it without a report. Considered: replacing it; `TB_ERROR` and dropping the later one | User, 2026-12-09 (Q-26) |
| D-77 | What do the Transaction Info fields `words` and `status` hold for each command? (Q-27) | What the executor itself sends or receives: per-command table in 5.4; scan-head receive and expect leave `status` at its default | The status of a scan-head frame comes from the status process; reporting it would couple that process to the executor, for a value the user's own transmit-status already reports. Considered: also the status driven in the frame of a receive or expect | User, 2026-12-09 (Q-27) |
| D-78 | How is the log message of the repeat start checked? (Q-28) | Not by a test: the implementation report's "How to review manually" names the log lines to look for in the regression log | A UVVM testbench cannot capture log text, and no official VIP checks its own log messages. Considered: reading the log file back in the testbench | User, 2026-12-09 (Q-28) |
| D-79 | How does the VVC skip unchanged frames, when the BFM's frame reception (`receive_frame`) is private to the BFM package body? | The executor calls the public `xy2_scan_head_receive` in a loop, each time with the time left until `bfm_config.timeout` from the command start, its frame log and timeout alert switched off; it logs the returned frame once with the number skipped and raises one timeout alert itself | No BFM API change; the log stays readable while a position is held for many frames. Considered: a BFM parameter for skipping (public API change), logging every skipped frame | User, 2026-12-09 (taken during implementation of increment 8) |
| D-80 | What do the design, code and messages call one SYNC cycle with a word on every axis channel? (Q-29) | "Frame" everywhere (spec §10), with "repeat frame", "status frame", "frame boundary"; source identifiers and testbench text follow | The earlier term "word slot" was coined for this design and is not used by the spec or the sources; "frame" is the term users know from serial protocols, and the code already used it for the same SYNC cycle. Considered: renaming only what users see | User, 2026-12-09 (Q-29) |
| D-81 | Name of the option that skips frames equal to the previous receive's frame (Q-30) | `skip_unchanged_frames` | The scan head cannot tell a repeat frame from a frame the controller sends again with the same words, so the option compares contents; "repeated" named a controller mechanism the receiver cannot see, and "same" leaves open same as what. Considered: `skip_same_frames`, `skip_repeated_frames` | User, 2026-12-09 (Q-30) |
| D-82 | What does a receive with `TO_SB` send to the scoreboard when it gets no frame (timeout, terminate)? (Q-31, IA-07) | Nothing; the receive's own alert reports it. Scan-head receive and controller status follow the same rule | One fault gives one alert, as for framing errors (D-60); the scan-head receive used to send `NO_WORD`, which added a scoreboard mismatch | User, 2026-12-09 (Stage 5.5) |
| D-83 | How does the VVC get the received-to-axis-words conversion and the "nothing received" word, which the BFM kept private? (Q-33, IA-18) | `xy2_bfm_pkg` exports `to_axis_words` and `C_XY2_NO_RECEIVED_WORD`; the VVC, the methods package and `to_string` use them | The VVC and the methods package had their own copies; a conversion belongs in a function (no overload). Error injection copied at call time (D-32) stays (Q-32, IA-17) | User, 2026-12-09 (Stage 5.5) |
| D-84 | Should the scan-head BFM procedures check `clock_period` and `clock_period_margin`, which they use to find a frame and to check the timing? | Yes: `TB_ERROR` and return at once for `clock_period <= 0 ns` or `clock_period_margin < 0 ns`, in receive, expect and transmit-status. The VVC's receive with `skip_unchanged_frames` raises no timeout alert when the BFM rejects the call at once. `clock_high_time` stays in `bfm_config` | Without the check, `clock_period <= 0 ns` gives a receive that never finds a frame and clock-stop alerts that blame the DUT; UART, I2C and SBI check their timing config the same way. Considered: moving `clock_high_time` (only the VVC's SENDCK process reads it) to `t_vvc_config` as the clock generator VVC does, rejected because it changes the API and the generic could no longer set it at time 0 (D-29) | User, 2026-12-10 (F-055, option 1) |
| D-85 | A scan-head receive queued before a controller DUT starts SENDCK (DUT in reset) raised a clock-stop alert after one period, although the clock had not started yet (release audit A-05) | The clock-stop limit starts at the call only if SENDCK has changed before the call; otherwise at the first rising edge. A clock that never starts is reported by the receive timeout | Common start-up order with a real DUT; a clock that stopped before the call is still detected | User, 2026-12-10 |

## 12. Change history

| Rev | Date | Change | Approval |
|-----|------|--------|----------|
| 0.1 | 2026-12-01 | Use cases, scope, features (REQ-001…029) and use-case walkthrough from the Phase 2 answers | — |
| 0.2 | 2026-12-01 | Parity variant dropped (REQ-005, U-11 removed, D-13); clock change during a word decided (REQ-011, D-14); D-11 approved; no open questions | — |
| 0.3 | 2026-12-01 | Continuous stream in the controller role (REQ-014 rewritten, REQ-013 extended, D-15); gaps as error injection (REQ-018, D-17); optional raw status channels (U-5, U-7, REQ-007, REQ-019, REQ-030, D-16); receiving from a stream (REQ-031) and gap check (REQ-032); open questions Q-3…Q-9 | — |
| 0.4 | 2026-12-01 | Q-3…Q-9 answered: repeat-slot rules (REQ-014), gap length via `insert_delay` (REQ-018), receive-status command (REQ-019), default status with one-frame override (REQ-030), skip repeated slots (REQ-031), gap check on by default (REQ-032); D-18…D-24; no open questions | — |
| 0.5 | 2026-12-01 | Gaps by a queued insert-gap command instead of a configuration switch (REQ-018, D-25); `insert_delay` holds positions, no repeat count (D-26) | User, 2026-12-01 (Phase 2 approved) |
| 0.6 | 2026-12-01 | Architecture, API preview and use-case walkthrough as code (D-27…D-37); REQ-011 (time 0), REQ-015 (undetectable parity cases), REQ-017 (range and data), REQ-027 (derived from the period check) adjusted; after customer review and user review: name `xy2`, one channel with status in its frame, role-named methods, `t_xy2_axis_words`, error injection in the config, expect timeout parameter; U-12 and REQ-019 adjusted (D-27…D-39); second customer review: API comments, `xy2_raw` exactly 20 bits, multicast error injection TB_ERROR; generics `GC_NUM_AXES`, `GC_STATUS_ENABLED` (Q-6); superseded decision rows D-2, D-6, D-10, D-17, D-20 removed | — |
| 0.7 | 2026-12-02 | Controller transmit bounded by `config.timeout` per SENDCK edge (4.7, 4.9, 4.10, 5.1; D-40); `data_routing` after `msg` with default `NA`, overloads without it removed (4.1, 4.13, 5.3, 5.4, U-5, U-12; D-41) | — |
| 0.8 | 2026-12-02 | Final Phase 3 check: scan-head commands start without frames (4.8; D-42); non-`'0'`/`'1'` samples (4.6, 4.7; D-43); status with injected SYNC length (4.7, 4.10; D-44); controller transmits `RAW` words (new REQ-033, 4.3, 4.6, 4.10, 4.11, 5.1, 5.3; D-45); Transaction Info sketch (5.4; D-46); `sync_high_bit_periods = 0` removed from 4.10; compatibility column in 4.13; `skip_repeated_slots` with `timeout` documented (5.3, U-12; D-47) | User, 2026-12-02 (Phase 3 approved) |
| 0.9 | 2026-12-02 | Test plan (7), increments (8), integration checklist (9), Q-16; D-48…D-50 | — |
| 0.10 | 2026-12-02 | Q-16 answered: no FuseSoC `.core` for now (D-51); D-48…D-50 approved | User, 2026-12-02 (Phase 4 approved) |
| 0.11 | 2026-12-02 | Increment 5 split into 5a/5b (8, 7.4; D-52); `adaptations_pkg` block in Stage 5.1 (8; D-53) | User, 2026-12-02 (Phase 5 start) |
| 0.12 | 2026-12-02 | Config record after the skeleton comparison: `inter_bfm_delay` kept as not applicable, `parent_msg_id_panel` left out, queue fields kept as deprecated (4.1; D-54…D-56) | User, 2026-12-02 (Stage 5.1) |
| 0.13 | 2026-12-02 | BFM testbench synchronization with `await_barrier` (7.2; D-57) | User, 2026-12-02 (Q-17) |
| 0.14 | 2026-12-02 | Word constructors declared `impure` (5.1; D-58) | User, 2026-12-02 |
| 0.15 | 2026-12-02 | BFM transmit leaves the parity bit on the channels after its slot (4.7; D-59) | User, 2026-12-02 |
| 0.16 | 2026-12-02 | Received frame with a framing error (4.6, 4.7; D-60) | User, 2026-12-02 (Q-18) |
| 0.17 | 2026-12-02 | Transmit at the current rising edge, status disabled in the BFM, status lines between frames (4.7, 4.10, 5.1, 7.4; D-61…D-63) | User, 2026-12-02 (Q-19…Q-21) |
| 0.18 | 2026-12-02 | Interface record with named fields kept (D-64; decision log only) | User, 2026-12-02 |
| 0.19 | 2026-12-02 | Scan-head timing checks made precise (4.7; D-65) | User, 2026-12-02 (increment 4) |
| 0.20 | 2026-12-02 | SENDCK with an invalid pair, run-time change of `num_axes`/`status_enabled` (4.8; D-66, D-67) | User, 2026-12-03 |
| 0.21 | 2026-12-03 | `insert_delay` with a number of cycles checks `clock_period` (4.8, 7.4; D-68) | User, 2026-12-03 (Q-22 a) |
| 0.22 | 2026-12-03 | Increment 5b: gap lines and rejected slots in the idle action, `continuous_stream` checks (7.4); `insert_delay` cycles keep the configured period (D-70) | User, 2026-12-03 |
| 0.23 | 2026-12-03 | Change after approval of Phase 3 – VVC architecture: separate stream and status processes fed by requests, executor as generated (4.4, 4.5, 4.7, 4.8, 4.13, 8; D-71, D-42); replaces the idle actions in the executor and the activity report of queued commands | User, 2026-12-03 |
| 0.24 | 2026-12-03 | Increment 6: insert-gap completion (4.8; D-72), one `TB_ERROR` for a multicast transmit with error injection (4.11; D-73), gap and repeat logging (4.8); "broadcast" for a transmit corrected to multicast `ALL_INSTANCES` (4.11, 5.3, 7.4; F-035) | User, 2026-12-09 |
| 0.25 | 2026-12-09 | Change after approval of Phase 2 – VVC features and Phase 3 – VVC architecture: public BFM procedure `xy2_scan_head_transmit_status` used by the status process (4.4, 4.7, 4.8, 5.1, 5.5, 7.4, 8; D-74, F-037); back to back after status slots (4.8, 7.4; D-75, F-038); consecutive status commands go out in consecutive frames (REQ-030, 4.8, 5.3; D-76); scan-head status idle level made consistent with 4.7 (4.5); use-case walkthrough rechecked, unchanged | User, 2026-12-09 |
| 0.26 | 2026-12-09 | Increment 8: Transaction Info content per command (5.4; D-77); log message of the repeat start not checked by a test (7.4; D-78) | User, 2026-12-09 |
| 0.27 | 2026-12-09 | Increment 8: logging and timeout of a receive with `skip_repeated_slots` (4.8; D-79) | User, 2026-12-09 (increment 8 approved) |
| 0.28 | 2026-12-09 | Change after approval of Phases 1–3: term "word slot" replaced by "frame" throughout (D-80; spec rev 0.6); option `skip_repeated_slots` renamed `skip_unchanged_frames`, comparison by content stated in REQ-031 and the API preview (D-81) | User, 2026-12-09 (Q-29, Q-30) |
| 0.29 | 2026-12-09 | Change after approval of Phases 2–3 from the implementation audit: no scoreboard check for a receive without a frame (REQ-023, 4.8, tests `scoreboard`, `status_commands`; D-82); repeat frames with a changed `num_axes` in `role_and_argument_errors`; `to_axis_words` and `C_XY2_NO_RECEIVED_WORD` public in the BFM (5.1, 5.5; D-83) | User, 2026-12-09 (Stage 5.5 approval) |
| 0.30 | 2026-12-10 | Change after approval of Phase 3 – VVC architecture: clock-configuration check of the scan-head BFM procedures, no timeout alert for a rejected receive with `skip_unchanged_frames` (4.6, 4.8, tests `clock_period_check` and `stream_reception`; D-84) | User, 2026-12-10 |
| 0.31 | 2026-12-10 | Change after approval of Phase 3 – VVC architecture from the release audit: clock-stop check only after SENDCK has started (REQ-027, 4.7, test `clock_period_check`; D-85) | User, 2026-12-10 |
