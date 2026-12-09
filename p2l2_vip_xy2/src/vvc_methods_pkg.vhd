--================================================================================================================================
-- Copyright 2026 UVVM
-- Licensed under the Apache License, Version 2.0 (the "License"); you may not use this file except in compliance with the License.
-- You may obtain a copy of the License at http://www.apache.org/licenses/LICENSE-2.0 and in the provided LICENSE.TXT.
--
-- Unless required by applicable law or agreed to in writing, software distributed under the License is distributed on
-- an "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
-- See the License for the specific language governing permissions and limitations under the License.
--================================================================================================================================
-- Note : Any functionality not explicitly described in the documentation is subject to change at any time
----------------------------------------------------------------------------------------------------------------------------------

------------------------------------------------------------------------------------------
-- Description   : See library quick reference (under 'doc') and README-file(s)
------------------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

library uvvm_util;
context uvvm_util.uvvm_util_context;

library uvvm_vvc_framework;
use uvvm_vvc_framework.ti_vvc_framework_support_pkg.all;

use work.xy2_bfm_pkg.all;
use work.vvc_cmd_pkg.all;
use work.td_target_support_pkg.all;
use work.transaction_pkg.all;
use work.vvc_sb_pkg.all;

--==========================================================================================
--==========================================================================================
package vvc_methods_pkg is

  --==========================================================================================
  -- Types and constants for the XY2 VVC
  --==========================================================================================
  constant C_VVC_NAME     : string := "XY2_VVC";

  signal XY2_VVCT          : t_vvc_target_record := set_vvc_target_defaults(C_VVC_NAME);
  alias  THIS_VVCT         : t_vvc_target_record is XY2_VVCT;
  alias  t_bfm_config is t_xy2_bfm_config;

  -- Type found in UVVM-Util types_pkg
  constant C_XY2_INTER_BFM_DELAY_DEFAULT : t_inter_bfm_delay := (
    delay_type                         => NO_DELAY,
    delay_in_time                      => 0 ns,
    inter_bfm_delay_violation_severity => WARNING
  );

  type t_vvc_config is record
    inter_bfm_delay                       : t_inter_bfm_delay; -- Required by the VVC framework, not applicable to this VVC: transmits are back to back.
    cmd_queue_count_max                   : natural;           -- DEPRECATED: will be removed in v3. Use entity generic constants instead.
    cmd_queue_count_threshold             : natural;           -- DEPRECATED: will be removed in v3. Use entity generic constants instead.
    cmd_queue_count_threshold_severity    : t_alert_level;     -- DEPRECATED: will be removed in v3. Use entity generic constants instead.
    result_queue_count_max                : natural;           -- DEPRECATED: will be removed in v3. Use entity generic constants instead.
    result_queue_count_threshold          : natural;           -- DEPRECATED: will be removed in v3. Use entity generic constants instead.
    result_queue_count_threshold_severity : t_alert_level;     -- DEPRECATED: will be removed in v3. Use entity generic constants instead.
    bfm_config                            : t_bfm_config;      -- Configuration for the BFM. See BFM quick reference.
    msg_id_panel                          : t_msg_id_panel;    -- VVC dedicated message ID panel.
    skip_unchanged_frames                 : boolean;           -- Scan head: see xy2_scan_head_receive.
  end record t_vvc_config;

  type t_vvc_config_array is array (natural range <>) of t_vvc_config;

  constant C_XY2_VVC_CONFIG_DEFAULT : t_vvc_config := (
    inter_bfm_delay                       => C_XY2_INTER_BFM_DELAY_DEFAULT,
    cmd_queue_count_max                   => C_CMD_QUEUE_COUNT_MAX, --  from adaptation package
    cmd_queue_count_threshold             => C_CMD_QUEUE_COUNT_THRESHOLD,
    cmd_queue_count_threshold_severity    => C_CMD_QUEUE_COUNT_THRESHOLD_SEVERITY,
    result_queue_count_max                => C_RESULT_QUEUE_COUNT_MAX,
    result_queue_count_threshold          => C_RESULT_QUEUE_COUNT_THRESHOLD,
    result_queue_count_threshold_severity => C_RESULT_QUEUE_COUNT_THRESHOLD_SEVERITY,
    bfm_config                            => C_XY2_BFM_CONFIG_DEFAULT,
    msg_id_panel                          => C_VVC_MSG_ID_PANEL_DEFAULT,
    skip_unchanged_frames                 => false
  );

  type t_vvc_status is record
    current_cmd_idx  : natural;
    previous_cmd_idx : natural;
    pending_cmd_cnt  : natural;
  end record t_vvc_status;

  type t_vvc_status_array is array (natural range <>) of t_vvc_status;

  constant C_VVC_STATUS_DEFAULT : t_vvc_status := (
    current_cmd_idx  => 0,
    previous_cmd_idx => 0,
    pending_cmd_cnt  => 0
  );

  shared variable shared_xy2_vvc_config : t_vvc_config_array(0 to C_VVC_MAX_INSTANCE_NUM - 1) := (others => C_XY2_VVC_CONFIG_DEFAULT);
  shared variable shared_xy2_vvc_status : t_vvc_status_array(0 to C_VVC_MAX_INSTANCE_NUM - 1) := (others => C_VVC_STATUS_DEFAULT);
  shared variable xy2_vvc_sb            : t_generic_sb;

  --==========================================================================================
  -- Methods dedicated to this VVC
  -- - These procedures are called from the testbench in order for the VVC to execute
  --   BFM calls towards the given interface. The VVC interpreter will queue these calls
  --   and then the VVC executor will fetch the commands from the queue and handle the
  --   actual BFM execution.
  --==========================================================================================

  -- Controller role: SENDCK runs from time 0 and the VVC reads clock_period and clock_high_time from bfm_config at
  -- every rising edge (change both together). One bit period is one SENDCK period. A controller method on a
  -- scan-head instance, or the reverse, raises TB_ERROR. num_axes and status_enabled come from the generics
  -- GC_NUM_AXES and GC_STATUS_ENABLED; changing them in shared_xy2_vvc_config raises TB_ERROR.

  -- Transmits one frame, starting at the next rising SENDCK edge; queued transmits are back to back. A RAW word is
  -- sent as its 20 bits. NO_WORD on an axis within num_axes, or a word on an axis beyond it, raises TB_ERROR.
  -- Completes when the scan head has sampled the last bit.
  -- bfm_config.error_injection is copied when this procedure is called, unlike the other configuration fields, which
  -- are read when the command executes: setting it, calling transmit and setting it back injects into exactly this
  -- frame. Repeat frames never carry injected errors. A transmit to ALL_INSTANCES is sent without error injection and
  -- raises TB_ERROR if error injection is set in any instance.
  procedure xy2_controller_transmit(
    signal   VVCT                : inout t_vvc_target_record;
    constant vvc_instance_idx    : in    integer;
    constant words               : in    t_xy2_axis_words;
    constant msg                 : in    string;
    constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
    constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL -- Only intended for usage by parent HVVCs
  );

  -- As xy2_controller_transmit, and receives the status the scan head sends in the same frame: RAW words with the 20
  -- bits of each status line in use. Completes at the rising SENDCK edge that samples status bit 0; queued frames stay
  -- back to back. data_routing: NA stores the status in the result queue (fetch_result), TO_SB sends it to xy2_vvc_sb.
  -- TB_ERROR, and nothing sent, with GC_STATUS_ENABLED = false or with an injected SYNC length (such a frame has no
  -- 20-bit status).
  procedure xy2_controller_transmit_and_receive_status(
    signal   VVCT                : inout t_vvc_target_record;
    constant vvc_instance_idx    : in    integer;
    constant words               : in    t_xy2_axis_words;
    constant msg                 : in    string;
    constant data_routing        : in    t_data_routing := NA;
    constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
    constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL -- Only intended for usage by parent HVVCs
  );

  -- Receives the status of the next frame without new words: sends one repeat frame of the last position words and
  -- returns its status as xy2_controller_transmit_and_receive_status. TB_ERROR before every axis in use has sent a
  -- position word (there are no frames yet) and with GC_STATUS_ENABLED = false.
  procedure xy2_controller_receive_status(
    signal   VVCT                : inout t_vvc_target_record;
    constant vvc_instance_idx    : in    integer;
    constant msg                 : in    string;
    constant data_routing        : in    t_data_routing := NA;
    constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
    constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL -- Only intended for usage by parent HVVCs
  );

  -- Holds SYNC low for num_bit_periods bit periods after the current frame, with SENDCK running and the channels '0'.
  -- With the parity bit of the frame before, SYNC is low for num_bit_periods + 1 bit periods. Afterwards the next
  -- transmit follows, or repeat frames if there is none. Completes at the falling SENDCK edge of the last gap bit.
  procedure xy2_controller_insert_gap(
    signal   VVCT                : inout t_vvc_target_record;
    constant vvc_instance_idx    : in    integer;
    constant num_bit_periods     : in    positive;
    constant msg                 : in    string;
    constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
    constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL -- Only intended for usage by parent HVVCs
  );

  -- Scan-head role. With GC_STATUS_ENABLED, every frame carries bfm_config.default_status (RAW words; otherwise
  -- TB_ERROR, once until it changes) unless a status is armed by xy2_scan_head_transmit_status.

  -- Receives the first frame whose bit 19 is sampled after the command starts. The protocol
  -- checks of the BFM run while the command executes. data_routing: NA stores the received words in the result queue
  -- (fetch_result), TO_SB sends them (type and value) to xy2_vvc_sb.
  -- With shared_xy2_vvc_config(idx).skip_unchanged_frames, frames equal (line bits on every axis) to the frame the
  -- previous receive returned are skipped (an expect does not change that reference), so a position held by repeat
  -- frames is returned once. The comparison is by content: a frame the controller sends again with the same words is
  -- skipped as well, since on the lines it cannot be told from a repeat frame. The first receive after the start, or after the option was off for a command, has no
  -- reference and returns the next frame. The skipped frames count against bfm_config.timeout: set it above the longest
  -- time the controller holds one position.
  procedure xy2_scan_head_receive(
    signal   VVCT                : inout t_vvc_target_record;
    constant vvc_instance_idx    : in    integer;
    constant msg                 : in    string;
    constant data_routing        : in    t_data_routing := NA;
    constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
    constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL -- Only intended for usage by parent HVVCs
  );

  -- Scan-head role. Receives frames until one matches words_exp (type and value on the num_axes axes), skipping
  -- up to max_receptions frames (0 = any number until the timeout); then an alert with alert_level. timeout:
  -- C_UNDEFINED_TIME = bfm_config.timeout, 0 ns = no timeout.
  procedure xy2_scan_head_expect(
    signal   VVCT                : inout t_vvc_target_record;
    constant vvc_instance_idx    : in    integer;
    constant words_exp           : in    t_xy2_axis_words;
    constant msg                 : in    string;
    constant max_receptions      : in    natural        := 1;
    constant timeout             : in    time           := C_UNDEFINED_TIME;
    constant alert_level         : in    t_alert_level  := ERROR;
    constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
    constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL -- Only intended for usage by parent HVVCs
  );

  -- Sends status (RAW words) in the next status frame only; afterwards bfm_config.default_status again. Completes at
  -- once, so a receive or expect queued right after it receives that frame. If a status sent by an earlier call has not
  -- gone out yet, it first waits until that status's frame has started, so consecutive calls go out in consecutive
  -- frames; the wait ends at bfm_config.timeout (0 ns: no timeout) with an alert with timeout_severity, and with
  -- terminate_current_command; the status is then not sent. TB_ERROR with GC_STATUS_ENABLED = false or a status word
  -- other than RAW on an axis in use.
  procedure xy2_scan_head_transmit_status(
    signal   VVCT                : inout t_vvc_target_record;
    constant vvc_instance_idx    : in    integer;
    constant status              : in    t_xy2_axis_words;
    constant msg                 : in    string;
    constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
    constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL -- Only intended for usage by parent HVVCs
  );

  --==========================================================================================
  -- Transaction info methods
  --==========================================================================================
  procedure set_global_vvc_transaction_info (
    signal   vvc_transaction_info_trigger : inout std_logic;
    variable vvc_transaction_info_group   : inout t_transaction_group;
    constant vvc_cmd                      : in t_vvc_cmd_record;
    constant vvc_config                   : in t_vvc_config;
    constant transaction_status           : in t_transaction_status;
    constant scope                        : in string := C_VVC_CMD_SCOPE_DEFAULT
  );

  procedure set_global_vvc_transaction_info (
    signal   vvc_transaction_info_trigger : inout std_logic;
    variable vvc_transaction_info_group   : inout t_transaction_group;
    constant vvc_cmd                      : in t_vvc_cmd_record;
    constant vvc_result                   : in t_vvc_result;
    constant transaction_status           : in t_transaction_status;
    constant scope                        : in string := C_VVC_CMD_SCOPE_DEFAULT
  );

  procedure reset_vvc_transaction_info (
    variable vvc_transaction_info_group : inout t_transaction_group;
    constant vvc_cmd                    : in t_vvc_cmd_record
  );

end package vvc_methods_pkg;

package body vvc_methods_pkg is

  --==========================================================================================
  -- Methods dedicated to this VVC
  --==========================================================================================

  -- The error injection of the instance at the time of the call, so that it applies to this frame even when the
  -- configuration is set back before the command executes. ALL_INSTANCES has no single configuration to take it from:
  -- none, and TB_ERROR if any instance has error injection set.
  impure function error_injection_at_call(
    constant vvc_instance_idx : integer;
    constant proc_call        : string;
    constant msg              : string;
    constant scope            : string
  ) return t_xy2_error_injection is
  begin
    if vvc_instance_idx = ALL_INSTANCES then
      for idx in shared_xy2_vvc_config'range loop
        if shared_xy2_vvc_config(idx).bfm_config.error_injection /= C_XY2_NO_ERROR_INJECTION then
          alert(TB_ERROR, proc_call & "=> error injection is set in instance " & to_string(idx) &
                ", but a transmit to ALL_INSTANCES is sent without error injection." & add_msg_delimiter(msg), scope);
          exit;
        end if;
      end loop;
    elsif vvc_instance_idx >= shared_xy2_vvc_config'low and vvc_instance_idx <= shared_xy2_vvc_config'high then
      return shared_xy2_vvc_config(vvc_instance_idx).bfm_config.error_injection;
    end if;
    return C_XY2_NO_ERROR_INJECTION;
  end function error_injection_at_call;

  procedure xy2_controller_transmit(
    signal   VVCT                : inout t_vvc_target_record;
    constant vvc_instance_idx    : in    integer;
    constant words               : in    t_xy2_axis_words;
    constant msg                 : in    string;
    constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
    constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL -- Only intended for usage by parent HVVCs
  ) is
    constant C_PROC_NAME       : string := "xy2_controller_transmit";
    constant C_PROC_CALL       : string := C_PROC_NAME & "(" & to_string(VVCT, vvc_instance_idx) & ", " & to_string(words) & ")";
    variable v_msg_id_panel    : t_msg_id_panel := shared_msg_id_panel;
    variable v_error_injection : t_xy2_error_injection;
  begin
    v_error_injection := error_injection_at_call(vvc_instance_idx, C_PROC_CALL, msg, scope);
    -- Create command by setting common global 'VVCT' signal record and dedicated VVC 'shared_vvc_cmd' record
    -- locking semaphore in set_general_target_and_command_fields to gain exclusive right to VVCT and shared_vvc_cmd
    -- semaphore gets unlocked in await_cmd_from_sequencer of the targeted VVC
    set_general_target_and_command_fields(VVCT, vvc_instance_idx, C_PROC_CALL, msg, QUEUED, CONTROLLER_TRANSMIT);
    shared_vvc_cmd.words               := words;
    shared_vvc_cmd.error_injection     := v_error_injection;
    shared_vvc_cmd.parent_msg_id_panel := parent_msg_id_panel;
    if parent_msg_id_panel /= C_UNUSED_MSG_ID_PANEL then
      v_msg_id_panel := parent_msg_id_panel;
    end if;
    send_command_to_vvc(VVCT, std.env.resolution_limit, scope, v_msg_id_panel);
  end procedure;

  procedure xy2_controller_transmit_and_receive_status(
    signal   VVCT                : inout t_vvc_target_record;
    constant vvc_instance_idx    : in    integer;
    constant words               : in    t_xy2_axis_words;
    constant msg                 : in    string;
    constant data_routing        : in    t_data_routing := NA;
    constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
    constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL -- Only intended for usage by parent HVVCs
  ) is
    constant C_PROC_NAME       : string := "xy2_controller_transmit_and_receive_status";
    constant C_PROC_CALL       : string := C_PROC_NAME & "(" & to_string(VVCT, vvc_instance_idx) & ", " & to_string(words) &
                                           ", " & to_string(data_routing) & ")";
    variable v_msg_id_panel    : t_msg_id_panel := shared_msg_id_panel;
    variable v_error_injection : t_xy2_error_injection;
  begin
    v_error_injection := error_injection_at_call(vvc_instance_idx, C_PROC_CALL, msg, scope);
    set_general_target_and_command_fields(VVCT, vvc_instance_idx, C_PROC_CALL, msg, QUEUED, CONTROLLER_TRANSMIT_AND_RECEIVE_STATUS);
    shared_vvc_cmd.words               := words;
    shared_vvc_cmd.error_injection     := v_error_injection;
    shared_vvc_cmd.data_routing        := data_routing;
    shared_vvc_cmd.parent_msg_id_panel := parent_msg_id_panel;
    if parent_msg_id_panel /= C_UNUSED_MSG_ID_PANEL then
      v_msg_id_panel := parent_msg_id_panel;
    end if;
    send_command_to_vvc(VVCT, std.env.resolution_limit, scope, v_msg_id_panel);
  end procedure;

  procedure xy2_controller_receive_status(
    signal   VVCT                : inout t_vvc_target_record;
    constant vvc_instance_idx    : in    integer;
    constant msg                 : in    string;
    constant data_routing        : in    t_data_routing := NA;
    constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
    constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL -- Only intended for usage by parent HVVCs
  ) is
    constant C_PROC_NAME    : string := "xy2_controller_receive_status";
    constant C_PROC_CALL    : string := C_PROC_NAME & "(" & to_string(VVCT, vvc_instance_idx) & ", " & to_string(data_routing) & ")";
    variable v_msg_id_panel : t_msg_id_panel := shared_msg_id_panel;
  begin
    set_general_target_and_command_fields(VVCT, vvc_instance_idx, C_PROC_CALL, msg, QUEUED, CONTROLLER_RECEIVE_STATUS);
    shared_vvc_cmd.data_routing        := data_routing;
    shared_vvc_cmd.parent_msg_id_panel := parent_msg_id_panel;
    if parent_msg_id_panel /= C_UNUSED_MSG_ID_PANEL then
      v_msg_id_panel := parent_msg_id_panel;
    end if;
    send_command_to_vvc(VVCT, std.env.resolution_limit, scope, v_msg_id_panel);
  end procedure;

  procedure xy2_controller_insert_gap(
    signal   VVCT                : inout t_vvc_target_record;
    constant vvc_instance_idx    : in    integer;
    constant num_bit_periods     : in    positive;
    constant msg                 : in    string;
    constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
    constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL -- Only intended for usage by parent HVVCs
  ) is
    constant C_PROC_NAME    : string := "xy2_controller_insert_gap";
    constant C_PROC_CALL    : string := C_PROC_NAME & "(" & to_string(VVCT, vvc_instance_idx) & ", " & to_string(num_bit_periods) & ")";
    variable v_msg_id_panel : t_msg_id_panel := shared_msg_id_panel;
  begin
    set_general_target_and_command_fields(VVCT, vvc_instance_idx, C_PROC_CALL, msg, QUEUED, CONTROLLER_INSERT_GAP);
    shared_vvc_cmd.num_bit_periods     := num_bit_periods;
    shared_vvc_cmd.parent_msg_id_panel := parent_msg_id_panel;
    if parent_msg_id_panel /= C_UNUSED_MSG_ID_PANEL then
      v_msg_id_panel := parent_msg_id_panel;
    end if;
    send_command_to_vvc(VVCT, std.env.resolution_limit, scope, v_msg_id_panel);
  end procedure;

  procedure xy2_scan_head_receive(
    signal   VVCT                : inout t_vvc_target_record;
    constant vvc_instance_idx    : in    integer;
    constant msg                 : in    string;
    constant data_routing        : in    t_data_routing := NA;
    constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
    constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL -- Only intended for usage by parent HVVCs
  ) is
    constant C_PROC_NAME    : string := "xy2_scan_head_receive";
    constant C_PROC_CALL    : string := C_PROC_NAME & "(" & to_string(VVCT, vvc_instance_idx) & ", " & to_string(data_routing) & ")";
    variable v_msg_id_panel : t_msg_id_panel := shared_msg_id_panel;
  begin
    set_general_target_and_command_fields(VVCT, vvc_instance_idx, C_PROC_CALL, msg, QUEUED, SCAN_HEAD_RECEIVE);
    shared_vvc_cmd.data_routing        := data_routing;
    shared_vvc_cmd.parent_msg_id_panel := parent_msg_id_panel;
    if parent_msg_id_panel /= C_UNUSED_MSG_ID_PANEL then
      v_msg_id_panel := parent_msg_id_panel;
    end if;
    send_command_to_vvc(VVCT, std.env.resolution_limit, scope, v_msg_id_panel);
  end procedure;

  procedure xy2_scan_head_expect(
    signal   VVCT                : inout t_vvc_target_record;
    constant vvc_instance_idx    : in    integer;
    constant words_exp           : in    t_xy2_axis_words;
    constant msg                 : in    string;
    constant max_receptions      : in    natural        := 1;
    constant timeout             : in    time           := C_UNDEFINED_TIME;
    constant alert_level         : in    t_alert_level  := ERROR;
    constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
    constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL -- Only intended for usage by parent HVVCs
  ) is
    constant C_PROC_NAME    : string := "xy2_scan_head_expect";
    constant C_PROC_CALL    : string := C_PROC_NAME & "(" & to_string(VVCT, vvc_instance_idx) & ", " & to_string(words_exp) & ")";
    variable v_msg_id_panel : t_msg_id_panel := shared_msg_id_panel;
  begin
    set_general_target_and_command_fields(VVCT, vvc_instance_idx, C_PROC_CALL, msg, QUEUED, SCAN_HEAD_EXPECT);
    shared_vvc_cmd.words               := words_exp;
    shared_vvc_cmd.max_receptions      := max_receptions;
    shared_vvc_cmd.timeout             := timeout;
    shared_vvc_cmd.alert_level         := alert_level;
    shared_vvc_cmd.parent_msg_id_panel := parent_msg_id_panel;
    if parent_msg_id_panel /= C_UNUSED_MSG_ID_PANEL then
      v_msg_id_panel := parent_msg_id_panel;
    end if;
    send_command_to_vvc(VVCT, std.env.resolution_limit, scope, v_msg_id_panel);
  end procedure;

  procedure xy2_scan_head_transmit_status(
    signal   VVCT                : inout t_vvc_target_record;
    constant vvc_instance_idx    : in    integer;
    constant status              : in    t_xy2_axis_words;
    constant msg                 : in    string;
    constant scope               : in    string         := C_VVC_CMD_SCOPE_DEFAULT;
    constant parent_msg_id_panel : in    t_msg_id_panel := C_UNUSED_MSG_ID_PANEL -- Only intended for usage by parent HVVCs
  ) is
    constant C_PROC_NAME    : string := "xy2_scan_head_transmit_status";
    constant C_PROC_CALL    : string := C_PROC_NAME & "(" & to_string(VVCT, vvc_instance_idx) & ", " & to_string(status) & ")";
    variable v_msg_id_panel : t_msg_id_panel := shared_msg_id_panel;
  begin
    set_general_target_and_command_fields(VVCT, vvc_instance_idx, C_PROC_CALL, msg, QUEUED, SCAN_HEAD_TRANSMIT_STATUS);
    shared_vvc_cmd.words               := status;
    shared_vvc_cmd.parent_msg_id_panel := parent_msg_id_panel;
    if parent_msg_id_panel /= C_UNUSED_MSG_ID_PANEL then
      v_msg_id_panel := parent_msg_id_panel;
    end if;
    send_command_to_vvc(VVCT, std.env.resolution_limit, scope, v_msg_id_panel);
  end procedure;

  --==========================================================================================
  -- Transaction info methods
  --==========================================================================================
  procedure set_global_vvc_transaction_info (
    signal   vvc_transaction_info_trigger : inout std_logic;
    variable vvc_transaction_info_group   : inout t_transaction_group;
    constant vvc_cmd                      : in t_vvc_cmd_record;
    constant vvc_config                   : in t_vvc_config;
    constant transaction_status           : in t_transaction_status;
    constant scope                        : in string := C_VVC_CMD_SCOPE_DEFAULT
  ) is
  begin
    case vvc_cmd.operation is
      when CONTROLLER_TRANSMIT | CONTROLLER_TRANSMIT_AND_RECEIVE_STATUS | CONTROLLER_RECEIVE_STATUS | CONTROLLER_INSERT_GAP |
           SCAN_HEAD_RECEIVE | SCAN_HEAD_EXPECT | SCAN_HEAD_TRANSMIT_STATUS =>
        vvc_transaction_info_group.bt.operation          := vvc_cmd.operation;
        vvc_transaction_info_group.bt.vvc_meta.msg       := vvc_cmd.msg;
        vvc_transaction_info_group.bt.vvc_meta.cmd_idx   := vvc_cmd.cmd_idx;
        vvc_transaction_info_group.bt.transaction_status := transaction_status;
        case vvc_cmd.operation is
          when CONTROLLER_TRANSMIT | CONTROLLER_TRANSMIT_AND_RECEIVE_STATUS =>
            vvc_transaction_info_group.bt.words           := vvc_cmd.words;
            vvc_transaction_info_group.bt.error_injection := vvc_cmd.error_injection;
          when CONTROLLER_INSERT_GAP =>
            vvc_transaction_info_group.bt.num_bit_periods := vvc_cmd.num_bit_periods;
          when SCAN_HEAD_EXPECT =>
            vvc_transaction_info_group.bt.words_exp := vvc_cmd.words;
          when SCAN_HEAD_TRANSMIT_STATUS =>
            vvc_transaction_info_group.bt.status := vvc_cmd.words;
          when others =>
            null;
        end case;
        gen_pulse(vvc_transaction_info_trigger, 0 ns, "pulsing global vvc transaction info trigger", scope, ID_NEVER);

      when others =>
        alert(TB_ERROR, "VVC operation not recognized", scope);
    end case;

    wait for 0 ns;
  end procedure set_global_vvc_transaction_info;

  procedure set_global_vvc_transaction_info (
    signal   vvc_transaction_info_trigger : inout std_logic;
    variable vvc_transaction_info_group   : inout t_transaction_group;
    constant vvc_cmd                      : in t_vvc_cmd_record;
    constant vvc_result                   : in t_vvc_result;
    constant transaction_status           : in t_transaction_status;
    constant scope                        : in string := C_VVC_CMD_SCOPE_DEFAULT
  ) is
    -- The decoded words of each axis
    function to_words(
      constant received : t_vvc_result
    ) return t_xy2_axis_words is
      variable v_words : t_xy2_axis_words;
    begin
      for axis in received'range loop
        v_words(axis) := received(axis).word;
      end loop;
      return v_words;
    end function to_words;
  begin
    case vvc_cmd.operation is
      -- vvc_result is the status; for receive-status vvc_cmd.words holds the words of the repeat frame
      when CONTROLLER_TRANSMIT_AND_RECEIVE_STATUS | CONTROLLER_RECEIVE_STATUS =>
        vvc_transaction_info_group.bt.words              := vvc_cmd.words;
        vvc_transaction_info_group.bt.status             := to_words(vvc_result);
        vvc_transaction_info_group.bt.transaction_status := transaction_status;
        gen_pulse(vvc_transaction_info_trigger, 0 ns, "pulsing global vvc transaction info trigger", scope, ID_NEVER);

      when SCAN_HEAD_RECEIVE =>
        vvc_transaction_info_group.bt.words              := to_words(vvc_result);
        vvc_transaction_info_group.bt.transaction_status := transaction_status;
        gen_pulse(vvc_transaction_info_trigger, 0 ns, "pulsing global vvc transaction info trigger", scope, ID_NEVER);

      when others =>
        alert(TB_ERROR, "VVC operation does not update vvc_result", scope);
    end case;

    wait for 0 ns;
  end procedure set_global_vvc_transaction_info;

  procedure reset_vvc_transaction_info (
    variable vvc_transaction_info_group : inout t_transaction_group;
    constant vvc_cmd                    : in t_vvc_cmd_record
  ) is
  begin
    case vvc_cmd.operation is
      when CONTROLLER_TRANSMIT | CONTROLLER_TRANSMIT_AND_RECEIVE_STATUS | CONTROLLER_RECEIVE_STATUS | CONTROLLER_INSERT_GAP |
           SCAN_HEAD_RECEIVE | SCAN_HEAD_EXPECT | SCAN_HEAD_TRANSMIT_STATUS =>
        vvc_transaction_info_group.bt := C_BASE_TRANSACTION_SET_DEFAULT;

      when others =>
        null;
    end case;

    wait for 0 ns;
  end procedure reset_vvc_transaction_info;

end package body vvc_methods_pkg;
