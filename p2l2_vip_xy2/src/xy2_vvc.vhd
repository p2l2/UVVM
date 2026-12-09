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

library bitvis_vip_scoreboard;
use bitvis_vip_scoreboard.generic_sb_support_pkg.C_SB_CONFIG_DEFAULT;

use work.xy2_bfm_pkg.all;
use work.vvc_methods_pkg.all;
use work.vvc_cmd_pkg.all;
use work.td_target_support_pkg.all;
use work.td_vvc_entity_support_pkg.all;
use work.td_cmd_queue_pkg.all;
use work.td_result_queue_pkg.all;
use work.transaction_pkg.all;

--==========================================================================================
--==========================================================================================
entity xy2_vvc is
  generic (
    GC_ROLE                                  : t_xy2_role           := CONTROLLER;
    GC_NUM_AXES                              : natural range 2 to 3 := 2;
    GC_STATUS_ENABLED                        : boolean              := false; -- false: status lines neither driven nor sampled
    GC_INSTANCE_IDX                          : natural              := 1;
    GC_XY2_CONFIG                            : t_xy2_bfm_config     := C_XY2_BFM_CONFIG_DEFAULT; -- num_axes, status_enabled: from the generics above
    GC_CMD_QUEUE_COUNT_MAX                   : natural              := C_CMD_QUEUE_COUNT_MAX;
    GC_CMD_QUEUE_COUNT_THRESHOLD             : natural              := C_CMD_QUEUE_COUNT_THRESHOLD;
    GC_CMD_QUEUE_COUNT_THRESHOLD_SEVERITY    : t_alert_level        := C_CMD_QUEUE_COUNT_THRESHOLD_SEVERITY;
    GC_RESULT_QUEUE_COUNT_MAX                : natural              := C_RESULT_QUEUE_COUNT_MAX;
    GC_RESULT_QUEUE_COUNT_THRESHOLD          : natural              := C_RESULT_QUEUE_COUNT_THRESHOLD;
    GC_RESULT_QUEUE_COUNT_THRESHOLD_SEVERITY : t_alert_level        := C_RESULT_QUEUE_COUNT_THRESHOLD_SEVERITY
  );
  port (
    xy2_vvc_if : inout t_xy2_if := init_xy2_if_signals(VOID)
  );
end entity xy2_vvc;

--==========================================================================================
--==========================================================================================
architecture behave of xy2_vvc is

  constant C_SCOPE       : string       := get_scope_for_log(C_VVC_NAME, GC_INSTANCE_IDX);
  constant C_VVC_LABELS  : t_vvc_labels := assign_vvc_labels(C_SCOPE, C_VVC_NAME, GC_INSTANCE_IDX, NA);

  signal executor_is_busy                   : boolean := false;
  signal queue_is_increasing                : boolean := false;
  signal last_cmd_idx_executed              : natural := 0;
  signal terminate_current_cmd              : t_flag_record;
  signal entry_num_in_vvc_activity_register : integer;

  -- Controller role: frames and gaps the executor hands to p_stream, which starts them at the next frame boundary
  type t_stream_request is record
    idx    : natural;           -- incremented with every request
    cmd    : t_vvc_cmd_record;  -- operation, words or gap length, and message
    config : t_xy2_bfm_config;  -- as read when the command executes, with the error injection of the command
  end record t_stream_request;
  -- What a receive returns when no frame was received (timeout, terminate), and the status of a frame without status
  constant C_NOTHING_RECEIVED : t_xy2_received_axis_words := (others => (word => C_XY2_NO_WORD, line_bits => (others => '0'), parity_error => false));
  type t_stream_ack is record
    idx    : natural;                    -- idx of the last request completed
    status : t_xy2_received_axis_words;  -- status of a status frame
    words  : t_xy2_axis_words;           -- words of the repeat frame of a receive-status
    sent   : boolean;                    -- false if the request could not be sent
  end record t_stream_ack;
  signal stream_req : t_stream_request := (idx => 0, cmd => C_VVC_CMD_DEFAULT, config => C_XY2_BFM_CONFIG_DEFAULT);
  signal stream_ack : t_stream_ack     := (idx => 0, status => C_NOTHING_RECEIVED, words => (others => C_XY2_NO_WORD), sent => true);
  -- idx of the last request at a time when the executor posts no further request in the current time step. A status
  -- frame ends at the next frame boundary, and p_stream waits for this or the next request before it starts that frame.
  signal stream_no_request : natural := 0;

  -- Scan-head role: status the executor hands to p_status for the next status frame
  type t_status_request is record
    idx : natural;           -- incremented with every request
    cmd : t_vvc_cmd_record;  -- status words and message
  end record t_status_request;
  signal status_req   : t_status_request := (idx => 0, cmd => C_VVC_CMD_DEFAULT);
  signal status_taken : natural          := 0;    -- idx of the last request whose frame has started
  signal no_terminate : std_logic        := '0';  -- p_status drives every frame to its end

  -- Instantiation of the element dedicated executor
  shared variable command_queue : work.td_cmd_queue_pkg.t_generic_queue;
  shared variable result_queue  : work.td_result_queue_pkg.t_generic_queue;

  alias vvc_config : t_vvc_config is shared_xy2_vvc_config(GC_INSTANCE_IDX);
  alias vvc_status : t_vvc_status is shared_xy2_vvc_status(GC_INSTANCE_IDX);
  -- Transaction info
  alias vvc_transaction_info_trigger        : std_logic           is global_xy2_vvc_transaction_trigger(GC_INSTANCE_IDX);
  alias vvc_transaction_info                : t_transaction_group is shared_xy2_vvc_transaction_info(GC_INSTANCE_IDX);

  -- SENDCK needs a high and a low phase
  function is_valid_clock(
    constant clock_period    : time;
    constant clock_high_time : time
  ) return boolean is
  begin
    return clock_high_time > 0 ns and clock_high_time < clock_period;
  end function;

  function clock_to_string(
    constant clock_period    : time;
    constant clock_high_time : time
  ) return string is
  begin
    return "clock_period = " & to_string(clock_period, ns) & ", clock_high_time = " & to_string(clock_high_time, ns);
  end function;

  -- Type and value of each received word, as compared by expect and the scoreboard
  function to_axis_words(
    constant received : t_xy2_received_axis_words
  ) return t_xy2_axis_words is
    variable v_words : t_xy2_axis_words;
  begin
    for axis in received'range loop
      v_words(axis) := received(axis).word;
    end loop;
    return v_words;
  end function;

  function other_role_msg(
    constant proc_call : string
  ) return string is
  begin
    return to_string(proc_call) & " is not available in a VVC with GC_ROLE = " & to_upper(to_string(GC_ROLE));
  end function;

  -- Status words are RAW on every axis in use
  function status_is_raw(
    constant status : t_xy2_axis_words
  ) return boolean is
  begin
    for axis in t_xy2_axis loop
      if t_xy2_axis'pos(axis) < GC_NUM_AXES and status(axis).word_type /= RAW then
        return false;
      end if;
    end loop;
    return true;
  end function;

  -- Controller commands that p_stream executes
  function is_stream_operation(
    constant operation : t_operation
  ) return boolean is
  begin
    return operation = CONTROLLER_TRANSMIT or operation = CONTROLLER_TRANSMIT_AND_RECEIVE_STATUS or
           operation = CONTROLLER_RECEIVE_STATUS or operation = CONTROLLER_INSERT_GAP;
  end function;

  function is_status_operation(
    constant operation : t_operation
  ) return boolean is
  begin
    return operation = CONTROLLER_TRANSMIT_AND_RECEIVE_STATUS or operation = CONTROLLER_RECEIVE_STATUS;
  end function;

  -- Why the executor does not hand a stream command to p_stream; "" if it does
  function stream_request_error(
    constant cmd : t_vvc_cmd_record
  ) return string is
  begin
    if GC_ROLE /= CONTROLLER then
      return other_role_msg(cmd.proc_call);
    elsif is_status_operation(cmd.operation) and not GC_STATUS_ENABLED then
      return to_string(cmd.proc_call) & " needs the status channels, but GC_STATUS_ENABLED is false. Nothing sent.";
    elsif cmd.operation = CONTROLLER_TRANSMIT_AND_RECEIVE_STATUS and
          cmd.error_injection.sync_high_bit_periods /= C_XY2_SYNC_HIGH_BIT_PERIODS then
      return to_string(cmd.proc_call) & " with an injected SYNC length: such a frame has no 20-bit status. Nothing sent.";
    end if;
    return "";
  end function;

begin

  --==========================================================================================
  -- Constructor
  -- - Set up the defaults and show constructor if enabled
  --==========================================================================================
  work.td_vvc_entity_support_pkg.vvc_constructor(C_SCOPE, GC_INSTANCE_IDX, vvc_config, command_queue, result_queue, GC_XY2_CONFIG,
                  GC_CMD_QUEUE_COUNT_MAX, GC_CMD_QUEUE_COUNT_THRESHOLD, GC_CMD_QUEUE_COUNT_THRESHOLD_SEVERITY,
                  GC_RESULT_QUEUE_COUNT_MAX, GC_RESULT_QUEUE_COUNT_THRESHOLD, GC_RESULT_QUEUE_COUNT_THRESHOLD_SEVERITY,
                  C_VVC_MAX_INSTANCE_NUM);
  --==========================================================================================

  --==========================================================================================
  -- Command interpreter
  -- - Interpret, decode and acknowledge commands from the central sequencer
  --==========================================================================================
  p_cmd_interpreter : process is
    variable v_cmd_has_been_acked : boolean; -- Indicates if acknowledge_cmd() has been called for the current shared_vvc_cmd
    variable v_local_vvc_cmd      : t_vvc_cmd_record := C_VVC_CMD_DEFAULT;
    variable v_msg_id_panel       : t_msg_id_panel;
    variable v_temp_msg_id_panel  : t_msg_id_panel; --UVVM: temporary fix for HVVC, remove in v3.0
  begin

    -- 0. Initialize the process prior to first command
    work.td_vvc_entity_support_pkg.initialize_interpreter(terminate_current_cmd, global_awaiting_completion);
    -- initialise shared_vvc_last_received_cmd_idx for channel and instance
    shared_vvc_last_received_cmd_idx(NA, GC_INSTANCE_IDX) := 0;

    -- Register VVC in vvc activity register
    entry_num_in_vvc_activity_register <= shared_vvc_activity_register.priv_register_vvc(name     => C_VVC_NAME,
                                                                                         instance => GC_INSTANCE_IDX);
    -- Set initial value of v_msg_id_panel to msg_id_panel in config
    v_msg_id_panel := vvc_config.msg_id_panel;

    -- Then for every single command from the sequencer
    loop  -- basically as long as new commands are received

      -- 1. wait until command targeted at this VVC. Must match VVC name, instance and channel (if applicable)
      --    releases global semaphore
      -------------------------------------------------------------------------
      work.td_vvc_entity_support_pkg.await_cmd_from_sequencer(C_VVC_LABELS, vvc_config, THIS_VVCT, VVC_BROADCAST, global_vvc_busy, global_vvc_ack, v_local_vvc_cmd);
      v_cmd_has_been_acked := false; -- Clear flag
      -- Update shared_vvc_last_received_cmd_idx with received command index
      shared_vvc_last_received_cmd_idx(NA, GC_INSTANCE_IDX) := v_local_vvc_cmd.cmd_idx;
      -- Select between a provided msg_id_panel via the vvc_cmd_record from a VVC with a higher hierarchy or the
      -- msg_id_panel in this VVC's config. This is to correctly handle the logging when using Hierarchical-VVCs.
      v_msg_id_panel := get_msg_id_panel(v_local_vvc_cmd, vvc_config);

      -- 2a. Put command on the executor if intended for the executor
      -------------------------------------------------------------------------
      if v_local_vvc_cmd.command_type = QUEUED then
        work.td_vvc_entity_support_pkg.put_command_on_queue(v_local_vvc_cmd, command_queue, vvc_status, queue_is_increasing);

      -- 2b. Otherwise command is intended for immediate response
      -------------------------------------------------------------------------
      elsif v_local_vvc_cmd.command_type = IMMEDIATE then

        --UVVM: temporary fix for HVVC, remove two lines below in v3.0
        if v_local_vvc_cmd.operation /= DISABLE_LOG_MSG and v_local_vvc_cmd.operation /= ENABLE_LOG_MSG then
          v_temp_msg_id_panel     := vvc_config.msg_id_panel;
          vvc_config.msg_id_panel := v_msg_id_panel;
        end if;

        case v_local_vvc_cmd.operation is

          when DISABLE_LOG_MSG =>
            uvvm_util.methods_pkg.disable_log_msg(v_local_vvc_cmd.msg_id, vvc_config.msg_id_panel, to_string(v_local_vvc_cmd.msg) & format_command_idx(v_local_vvc_cmd), C_SCOPE, v_local_vvc_cmd.quietness);

          when ENABLE_LOG_MSG =>
            uvvm_util.methods_pkg.enable_log_msg(v_local_vvc_cmd.msg_id, vvc_config.msg_id_panel, to_string(v_local_vvc_cmd.msg) & format_command_idx(v_local_vvc_cmd), C_SCOPE, v_local_vvc_cmd.quietness);

          when FLUSH_COMMAND_QUEUE =>
            work.td_vvc_entity_support_pkg.interpreter_flush_command_queue(v_local_vvc_cmd, command_queue, vvc_config, vvc_status, C_VVC_LABELS);

          when TERMINATE_CURRENT_COMMAND =>
            work.td_vvc_entity_support_pkg.interpreter_terminate_current_command(v_local_vvc_cmd, vvc_config, C_VVC_LABELS, terminate_current_cmd, executor_is_busy);

          when FETCH_RESULT =>
            work.td_vvc_entity_support_pkg.interpreter_fetch_result(result_queue, entry_num_in_vvc_activity_register, v_local_vvc_cmd, vvc_config, C_VVC_LABELS, shared_vvc_response);

          when others =>
            tb_error("Unsupported command received for IMMEDIATE execution: '" & to_string(v_local_vvc_cmd.operation) & "'", C_SCOPE);

        end case;

        --UVVM: temporary fix for HVVC, remove line below in v3.0
        if v_local_vvc_cmd.operation /= DISABLE_LOG_MSG and v_local_vvc_cmd.operation /= ENABLE_LOG_MSG then
          vvc_config.msg_id_panel := v_temp_msg_id_panel;
        end if;

      else
        tb_error("command_type is not IMMEDIATE or QUEUED", C_SCOPE);
      end if;

      -- 3. Acknowledge command after running or queuing the command
      -------------------------------------------------------------------------
      if not v_cmd_has_been_acked then
        work.td_target_support_pkg.acknowledge_cmd(global_vvc_ack, v_local_vvc_cmd.cmd_idx);
      end if;

    end loop;
    wait;
  end process p_cmd_interpreter;
  --==========================================================================================

  --==========================================================================================
  -- Command executor
  -- - Fetch and execute the commands
  --==========================================================================================
  p_cmd_executor : process is
    constant C_EXECUTOR_ID                            : natural := 0;
    variable v_cmd                                    : t_vvc_cmd_record;
    variable v_result                                 : t_vvc_result;
    variable v_msg_id_panel                           : t_msg_id_panel;
    variable v_request_idx                            : natural;
    variable v_request_config                         : t_xy2_bfm_config;
    variable v_receive_config                         : t_xy2_bfm_config;
    variable v_reference                              : t_xy2_received_axis_words := C_NOTHING_RECEIVED; -- frame of the last receive
    variable v_has_reference                          : boolean := false; -- v_reference is used by skip_unchanged_frames

    -- A receive that timed out or was terminated returns NO_WORD on every axis
    function is_received(
      constant words : t_xy2_received_axis_words
    ) return boolean is
    begin
      return words(AXIS_X).word /= C_XY2_NO_WORD;
    end function is_received;

    function same_line_bits(
      constant a : t_xy2_received_axis_words;
      constant b : t_xy2_received_axis_words
    ) return boolean is
    begin
      for axis in a'range loop
        if a(axis).line_bits /= b(axis).line_bits then
          return false;
        end if;
      end loop;
      return true;
    end function same_line_bits;

    -- Receive with skip_unchanged_frames: receives frames until one differs from reference_frame (if has_reference),
    -- all within config.timeout from the call. Logs the returned frame once, with the number of frames skipped; one
    -- timeout alert.
    procedure receive_new_frame(
      variable words           : out t_xy2_received_axis_words;
      constant reference_frame : in  t_xy2_received_axis_words;
      constant has_reference   : in  boolean;
      constant msg             : in  string;
      constant msg_id_panel    : in  t_msg_id_panel;
      constant config          : in  t_xy2_bfm_config
    ) is
      constant C_PROC_CALL   : string := "xy2_scan_head_receive()";
      constant C_DEADLINE    : time   := now + config.timeout;
      variable v_config      : t_xy2_bfm_config := config;
      variable v_words       : t_xy2_received_axis_words := C_NOTHING_RECEIVED;
      variable v_num_skipped : natural := 0;
    begin
      v_config.id_for_bfm       := ID_NEVER;
      v_config.timeout_severity := NO_ALERT;
      loop
        if config.timeout > 0 ns then
          exit when now >= C_DEADLINE;
          v_config.timeout := C_DEADLINE - now;
        end if;
        xy2_scan_head_receive(words          => v_words,
                              msg            => msg,
                              xy2_if         => xy2_vvc_if,
                              terminate_loop => terminate_current_cmd.is_active,
                              scope          => C_SCOPE,
                              msg_id_panel   => msg_id_panel,
                              config         => v_config);
        exit when not is_received(v_words) or not has_reference or not same_line_bits(v_words, reference_frame);
        v_num_skipped            := v_num_skipped + 1;
        v_config.id_for_bfm_wait := ID_NEVER;
      end loop;
      words := v_words;
      if is_received(v_words) then
        log(config.id_for_bfm, C_PROC_CALL & "=> " & to_string(v_words) & ", " & to_string(v_num_skipped) &
            " repeated frames skipped." & add_msg_delimiter(msg), C_SCOPE, msg_id_panel);
      elsif terminate_current_cmd.is_active /= '1' then
        alert(config.timeout_severity, C_PROC_CALL & "=> Failed. Timeout after " & to_string(config.timeout, ns) & ", " &
              to_string(v_num_skipped) & " repeated frames skipped, no other frame received." & add_msg_delimiter(msg),
              C_SCOPE);
      end if;
    end procedure receive_new_frame;

  begin

    -- 0. Initialize the process prior to first command
    -------------------------------------------------------------------------
    work.td_vvc_entity_support_pkg.initialize_executor(terminate_current_cmd);

    -- The generics decide which lines the VVC drives
    vvc_config.bfm_config.num_axes       := GC_NUM_AXES;
    vvc_config.bfm_config.status_enabled := GC_STATUS_ENABLED;

    -- Setup XY2 scoreboard
    xy2_vvc_sb.set_scope("XY2_VVC_SB");
    xy2_vvc_sb.enable(GC_INSTANCE_IDX, "XY2 VVC SB Enabled");
    xy2_vvc_sb.config(GC_INSTANCE_IDX, C_SB_CONFIG_DEFAULT);
    xy2_vvc_sb.enable_log_msg(GC_INSTANCE_IDX, ID_DATA);
    -- Set initial value of v_msg_id_panel to msg_id_panel in config
    v_msg_id_panel := vvc_config.msg_id_panel;

    loop

      -- update vvc activity
      update_vvc_activity_register(global_trigger_vvc_activity_register, vvc_status, INACTIVE, entry_num_in_vvc_activity_register, C_EXECUTOR_ID, last_cmd_idx_executed, command_queue.is_empty(VOID), C_SCOPE);

      -- p_stream may wait at a frame boundary for the next request; tell it when none follows in this time step
      if command_queue.is_empty(VOID) then
        stream_no_request <= stream_req.idx;
      end if;

      -- 1. Set defaults, fetch command and log
      -------------------------------------------------------------------------
      work.td_vvc_entity_support_pkg.fetch_command_and_prepare_executor(v_cmd, command_queue, vvc_config, vvc_status, queue_is_increasing, executor_is_busy, C_VVC_LABELS);

      if not is_stream_operation(v_cmd.operation) or stream_request_error(v_cmd) /= "" then
        stream_no_request <= stream_req.idx;
      end if;

      -- update vvc activity
      update_vvc_activity_register(global_trigger_vvc_activity_register, vvc_status, ACTIVE, entry_num_in_vvc_activity_register, C_EXECUTOR_ID, last_cmd_idx_executed, command_queue.is_empty(VOID), C_SCOPE);

      -- Select between a provided msg_id_panel via the vvc_cmd_record from a VVC with a higher hierarchy or the
      -- msg_id_panel in this VVC's config. This is to correctly handle the logging when using Hierarchical-VVCs.
      v_msg_id_panel := get_msg_id_panel(v_cmd, vvc_config);

      -- A receive after the option was off for a command has no reference
      if not vvc_config.skip_unchanged_frames then
        v_has_reference := false;
      end if;

      if vvc_config.bfm_config.num_axes /= GC_NUM_AXES or vvc_config.bfm_config.status_enabled /= GC_STATUS_ENABLED then
        alert(TB_ERROR, "bfm_config.num_axes and bfm_config.status_enabled are set by GC_NUM_AXES and GC_STATUS_ENABLED and " &
              "cannot change at run time; the VVC keeps num_axes = " & to_string(GC_NUM_AXES) & ", status_enabled = " &
              to_string(GC_STATUS_ENABLED), C_SCOPE);
        vvc_config.bfm_config.num_axes       := GC_NUM_AXES;
        vvc_config.bfm_config.status_enabled := GC_STATUS_ENABLED;
      end if;

      -- 2. Execute the fetched command
      -------------------------------------------------------------------------
      case v_cmd.operation is  -- Only operations in the dedicated record are relevant

        -- VVC dedicated operations
        --===================================

        when CONTROLLER_TRANSMIT | CONTROLLER_TRANSMIT_AND_RECEIVE_STATUS | CONTROLLER_RECEIVE_STATUS | CONTROLLER_INSERT_GAP =>
          if stream_request_error(v_cmd) /= "" then
            alert(TB_ERROR, stream_request_error(v_cmd), C_SCOPE);
          else
            set_global_vvc_transaction_info(vvc_transaction_info_trigger, vvc_transaction_info, v_cmd, vvc_config, IN_PROGRESS, C_SCOPE);
            -- p_stream starts the request at the next frame boundary; a posted frame is always sent. The error injection
            -- was copied into the command when the method was called.
            v_request_config                 := vvc_config.bfm_config;
            v_request_config.error_injection := v_cmd.error_injection;
            v_request_idx                    := stream_req.idx + 1;
            stream_req                       <= (idx => v_request_idx, cmd => v_cmd, config => v_request_config);
            wait until stream_ack.idx = v_request_idx;
            if is_status_operation(v_cmd.operation) then
              v_result := stream_ack.status;
              if v_cmd.operation = CONTROLLER_RECEIVE_STATUS then
                v_cmd.words := stream_ack.words;  -- for the Transaction Info
              end if;
              if v_cmd.data_routing /= TO_SB then
                work.td_vvc_entity_support_pkg.store_result(result_queue => result_queue,
                                                            cmd_idx      => v_cmd.cmd_idx,
                                                            result       => v_result);
              elsif stream_ack.sent then
                xy2_vvc_sb.check_received(GC_INSTANCE_IDX, to_axis_words(v_result));
              end if;
              set_global_vvc_transaction_info(vvc_transaction_info_trigger, vvc_transaction_info, v_cmd, v_result, COMPLETED, C_SCOPE);
            else
              set_global_vvc_transaction_info(vvc_transaction_info_trigger, vvc_transaction_info, v_cmd, vvc_config, COMPLETED, C_SCOPE);
            end if;
          end if;

        when SCAN_HEAD_RECEIVE =>
          if GC_ROLE = SCAN_HEAD then
            set_global_vvc_transaction_info(vvc_transaction_info_trigger, vvc_transaction_info, v_cmd, vvc_config, IN_PROGRESS, C_SCOPE);
            -- p_status drives the status of every frame
            v_receive_config                := vvc_config.bfm_config;
            v_receive_config.status_enabled := false;
            if vvc_config.skip_unchanged_frames then
              receive_new_frame(v_result, v_reference, v_has_reference, format_msg(v_cmd), v_msg_id_panel, v_receive_config);
              if is_received(v_result) then
                v_reference     := v_result;
                v_has_reference := true;
              end if;
            else
              xy2_scan_head_receive(words          => v_result,
                                    msg            => format_msg(v_cmd),
                                    xy2_if         => xy2_vvc_if,
                                    terminate_loop => terminate_current_cmd.is_active,
                                    scope          => C_SCOPE,
                                    msg_id_panel   => v_msg_id_panel,
                                    config         => v_receive_config);
            end if;
            if v_cmd.data_routing = TO_SB then
              xy2_vvc_sb.check_received(GC_INSTANCE_IDX, to_axis_words(v_result));
            else
              work.td_vvc_entity_support_pkg.store_result(result_queue => result_queue,
                                                          cmd_idx      => v_cmd.cmd_idx,
                                                          result       => v_result);
            end if;
            set_global_vvc_transaction_info(vvc_transaction_info_trigger, vvc_transaction_info, v_cmd, v_result, COMPLETED, C_SCOPE);
          else
            alert(TB_ERROR, other_role_msg(v_cmd.proc_call), C_SCOPE);
          end if;

        when SCAN_HEAD_EXPECT =>
          if GC_ROLE = SCAN_HEAD then
            set_global_vvc_transaction_info(vvc_transaction_info_trigger, vvc_transaction_info, v_cmd, vvc_config, IN_PROGRESS, C_SCOPE);
            v_receive_config                := vvc_config.bfm_config;
            v_receive_config.status_enabled := false;
            xy2_scan_head_expect(words_exp      => v_cmd.words,
                                 msg            => format_msg(v_cmd),
                                 xy2_if         => xy2_vvc_if,
                                 terminate_loop => terminate_current_cmd.is_active,
                                 max_receptions => v_cmd.max_receptions,
                                 timeout        => v_cmd.timeout,
                                 alert_level    => v_cmd.alert_level,
                                 scope          => C_SCOPE,
                                 msg_id_panel   => v_msg_id_panel,
                                 config         => v_receive_config);
            set_global_vvc_transaction_info(vvc_transaction_info_trigger, vvc_transaction_info, v_cmd, vvc_config, COMPLETED, C_SCOPE);
          else
            alert(TB_ERROR, other_role_msg(v_cmd.proc_call), C_SCOPE);
          end if;

        when SCAN_HEAD_TRANSMIT_STATUS =>
          if GC_ROLE /= SCAN_HEAD then
            alert(TB_ERROR, other_role_msg(v_cmd.proc_call), C_SCOPE);
          elsif not GC_STATUS_ENABLED then
            alert(TB_ERROR, to_string(v_cmd.proc_call) & " needs the status channels, but GC_STATUS_ENABLED is false. " &
                  "Nothing sent.", C_SCOPE);
          elsif not status_is_raw(v_cmd.words) then
            alert(TB_ERROR, to_string(v_cmd.proc_call) & ": status words are RAW on every axis in use. Nothing sent.", C_SCOPE);
          else
            set_global_vvc_transaction_info(vvc_transaction_info_trigger, vvc_transaction_info, v_cmd, vvc_config, IN_PROGRESS, C_SCOPE);
            -- A status armed by an earlier command goes out first
            if status_req.idx /= status_taken then
              log(vvc_config.bfm_config.id_for_bfm_wait, to_string(v_cmd.proc_call) & " waiting for the frame of the status sent before. " &
                  format_command_idx(v_cmd), C_SCOPE, v_msg_id_panel);
              if vvc_config.bfm_config.timeout = 0 ns then
                wait until status_taken = status_req.idx or terminate_current_cmd.is_active = '1';
              else
                wait until status_taken = status_req.idx or terminate_current_cmd.is_active = '1' for vvc_config.bfm_config.timeout;
              end if;
            end if;
            if status_req.idx = status_taken then
              status_req <= (idx => status_req.idx + 1, cmd => v_cmd);
            elsif terminate_current_cmd.is_active = '1' then
              log(ID_TERMINATE_CMD, to_string(v_cmd.proc_call) & "=> terminated, nothing sent. " & format_command_idx(v_cmd),
                  C_SCOPE, v_msg_id_panel);
            else
              alert(vvc_config.bfm_config.timeout_severity, to_string(v_cmd.proc_call) & "=> Failed. Timeout after " &
                    to_string(vvc_config.bfm_config.timeout, ns) & ": the status sent before has not gone out. Nothing sent.",
                    C_SCOPE);
            end if;
            set_global_vvc_transaction_info(vvc_transaction_info_trigger, vvc_transaction_info, v_cmd, vvc_config, COMPLETED, C_SCOPE);
          end if;

        -- UVVM common operations
        --===================================
        when INSERT_DELAY =>
          log(ID_INSERTED_DELAY, "Running: " & to_string(v_cmd.proc_call) & " " & format_command_idx(v_cmd), C_SCOPE, v_msg_id_panel);
          if v_cmd.gen_integer_array(0) = -1 then
            -- Delay specified using time
            wait until terminate_current_cmd.is_active = '1' for v_cmd.delay;
          elsif vvc_config.bfm_config.clock_period > 0 ns then
            -- Delay specified using integer. A controller's stream continues meanwhile.
            wait until terminate_current_cmd.is_active = '1' for v_cmd.gen_integer_array(0) * vvc_config.bfm_config.clock_period;
          else
            alert(TB_ERROR, to_string(v_cmd.proc_call) & " with a number of cycles needs bfm_config.clock_period > 0 ns, is " &
                  to_string(vvc_config.bfm_config.clock_period, ns) & "; no delay inserted", C_SCOPE);
          end if;

        when others =>
          tb_error("Unsupported local command received for execution: '" & to_string(v_cmd.operation) & "'", C_SCOPE);
      end case;

      -- Reset terminate flag if any occurred
      if (terminate_current_cmd.is_active = '1') then
        log(ID_CMD_EXECUTOR, "Termination request received", C_SCOPE, v_msg_id_panel);
        uvvm_vvc_framework.ti_vvc_framework_support_pkg.reset_flag(terminate_current_cmd);
      end if;

      last_cmd_idx_executed <= v_cmd.cmd_idx;

      -- Set vvc_transaction_info back to default values
      reset_vvc_transaction_info(vvc_transaction_info, v_cmd);

    end loop;
  end process p_cmd_executor;
  --==========================================================================================

  --==========================================================================================
  -- Command termination handler
  -- - Handles the termination request record (sets and resets terminate flag on request)
  --==========================================================================================
  cmd_terminator : uvvm_vvc_framework.ti_vvc_framework_support_pkg.flag_handler(terminate_current_cmd);  -- flag: is_active, set, reset
  --==========================================================================================

  --==========================================================================================
  -- SENDCK generator (controller role)
  -- - Runs from time 0, '0' first. The first low phase uses GC_XY2_CONFIG; at every rising edge clock_period and
  --   clock_high_time are read from the VVC configuration, so a change applies from the next rising edge.
  -- - An invalid pair raises TB_ERROR once, and the last valid values stay.
  --==========================================================================================
  g_sendck : if GC_ROLE = CONTROLLER generate
    p_sendck : process is
      variable v_clock_period             : time := GC_XY2_CONFIG.clock_period;
      variable v_clock_high_time          : time := GC_XY2_CONFIG.clock_high_time;
      variable v_rejected_clock_period    : time := 0 ns;  -- last invalid pair, reported once
      variable v_rejected_clock_high_time : time := 0 ns;
    begin
      xy2_vvc_if.sendck <= '0';
      if not is_valid_clock(v_clock_period, v_clock_high_time) then
        alert(TB_ERROR, "Invalid SENDCK configuration in GC_XY2_CONFIG: " & clock_to_string(v_clock_period, v_clock_high_time) &
              "; using " & clock_to_string(C_XY2_BFM_CONFIG_DEFAULT.clock_period, C_XY2_BFM_CONFIG_DEFAULT.clock_high_time), C_SCOPE);
        v_rejected_clock_period    := v_clock_period;
        v_rejected_clock_high_time := v_clock_high_time;
        v_clock_period             := C_XY2_BFM_CONFIG_DEFAULT.clock_period;
        v_clock_high_time          := C_XY2_BFM_CONFIG_DEFAULT.clock_high_time;
      end if;
      loop
        wait for v_clock_period - v_clock_high_time;
        xy2_vvc_if.sendck <= '1';
        if is_valid_clock(vvc_config.bfm_config.clock_period, vvc_config.bfm_config.clock_high_time) then
          v_clock_period             := vvc_config.bfm_config.clock_period;
          v_clock_high_time          := vvc_config.bfm_config.clock_high_time;
          v_rejected_clock_period    := 0 ns;
          v_rejected_clock_high_time := 0 ns;
        elsif vvc_config.bfm_config.clock_period /= v_rejected_clock_period or
              vvc_config.bfm_config.clock_high_time /= v_rejected_clock_high_time then
          alert(TB_ERROR, "Invalid SENDCK configuration: " &
                clock_to_string(vvc_config.bfm_config.clock_period, vvc_config.bfm_config.clock_high_time) &
                "; keeping " & clock_to_string(v_clock_period, v_clock_high_time), C_SCOPE);
          v_rejected_clock_period    := vvc_config.bfm_config.clock_period;
          v_rejected_clock_high_time := vvc_config.bfm_config.clock_high_time;
        end if;
        wait for v_clock_high_time;
        xy2_vvc_if.sendck <= '0';
      end loop;
    end process p_sendck;
  end generate g_sendck;
  --==========================================================================================

  --==========================================================================================
  -- Continuous stream (controller role)
  -- - Drives SYNC and the channels. At every frame boundary (rising SENDCK edge) it starts the frame or gap the executor
  --   has requested, if any; otherwise one gap bit before every axis in use has sent a position word, and one repeat
  --   frame of the last position words afterwards.
  -- - A request posted in the time step of a rising edge, after the edge, waits for the next boundary.
  --==========================================================================================
  g_stream : if GC_ROLE = CONTROLLER generate
    p_stream : process is
      variable v_last_positions : t_xy2_axis_words := (others => C_XY2_NO_WORD); -- last position word sent per axis
      variable v_repeating      : boolean          := false; -- repeat frames sent since the last requested frame
      variable v_at_boundary    : boolean          := false; -- a status frame has ended at the current frame boundary
      variable v_request_idx    : natural;
      variable v_status         : t_xy2_received_axis_words;
      variable v_words          : t_xy2_axis_words; -- words of a receive-status repeat frame
      variable v_sent           : boolean;

      -- SYNC and the channels in use '0': before the first frame and in gaps
      procedure drive_idle_lines is
      begin
        xy2_vvc_if.sync      <= '0';
        xy2_vvc_if.channel_x <= '0';
        xy2_vvc_if.channel_y <= '0';
        if GC_NUM_AXES > t_xy2_axis'pos(AXIS_Z) then
          xy2_vvc_if.channel_z <= '0';
        end if;
      end procedure drive_idle_lines;

      -- Keeps the position words of a sent frame for the repeat frames; command and raw words are never repeated. The
      -- BFM sends nothing for words that do not fit the axes in use, so those are not kept either.
      procedure remember_positions(
        constant words : in t_xy2_axis_words
      ) is
      begin
        for axis in t_xy2_axis loop
          if (t_xy2_axis'pos(axis) < GC_NUM_AXES) = (words(axis).word_type = NO_WORD) then
            return;
          end if;
        end loop;
        for axis in t_xy2_axis loop
          if words(axis).word_type = POSITION_16 or words(axis).word_type = POSITION_18 then
            v_last_positions(axis) := words(axis);
          end if;
        end loop;
        v_repeating := false;
      end procedure remember_positions;

      -- The stream starts once every axis in use has sent a position word
      impure function stream_has_started return boolean is
      begin
        for axis in t_xy2_axis loop
          if t_xy2_axis'pos(axis) < GC_NUM_AXES and v_last_positions(axis).word_type = NO_WORD then
            return false;
          end if;
        end loop;
        return true;
      end function stream_has_started;

      -- A requested gap: SYNC and the channels '0' from this frame boundary for the requested number of bit periods.
      -- Returns at the falling edge of the last gap bit, like a transmit at the falling edge of its last bit, so a frame
      -- requested then starts at the boundary where the gap ends. A terminated gap returns at once, and ends at the next
      -- bit boundary.
      procedure send_gap(
        constant request : in t_stream_request
      ) is
        variable v_bits_left : natural := request.cmd.num_bit_periods;
      begin
        log(request.config.id_for_bfm, "SYNC low for " & to_string(request.cmd.num_bit_periods) & " bit periods." &
            add_msg_delimiter(format_msg(request.cmd)), C_SCOPE, get_msg_id_panel(request.cmd, vvc_config));
        drive_idle_lines;
        while v_bits_left > 0 loop
          wait until falling_edge(xy2_vvc_if.sendck) or terminate_current_cmd.is_active = '1';
          exit when terminate_current_cmd.is_active = '1';
          v_bits_left := v_bits_left - 1;
        end loop;
        v_repeating := false;
      end procedure send_gap;

      -- One repeat frame of the last position words, without injected errors; logged once, when repeating starts
      procedure send_repeat_frame is
        variable v_config : t_xy2_bfm_config := vvc_config.bfm_config;
      begin
        if not v_repeating then
          log(vvc_config.bfm_config.id_for_bfm, "Repeating " & to_string(v_last_positions) & " until the next command",
              C_SCOPE, vvc_config.msg_id_panel);
          v_repeating := true;
        end if;
        v_config.num_axes        := GC_NUM_AXES;
        v_config.status_enabled  := GC_STATUS_ENABLED;
        v_config.error_injection := C_XY2_NO_ERROR_INJECTION;
        v_config.id_for_bfm      := ID_NEVER;
        v_config.id_for_bfm_wait := ID_NEVER;
        xy2_controller_transmit(words        => v_last_positions,
                                msg          => "repeat frame",
                                xy2_if       => xy2_vvc_if,
                                scope        => C_SCOPE,
                                msg_id_panel => vvc_config.msg_id_panel,
                                config       => v_config);
      end procedure send_repeat_frame;

    begin
      drive_idle_lines;
      loop
        if not v_at_boundary then
          wait until rising_edge(xy2_vvc_if.sendck);
        end if;
        v_at_boundary := false;
        if stream_req.idx /= stream_ack.idx then
          v_request_idx := stream_req.idx;
          v_status      := C_NOTHING_RECEIVED;
          v_words       := (others => C_XY2_NO_WORD);
          v_sent        := true;
          case stream_req.cmd.operation is
            when CONTROLLER_INSERT_GAP =>
              send_gap(stream_req);
            when CONTROLLER_TRANSMIT_AND_RECEIVE_STATUS =>
              xy2_controller_transmit_and_receive_status(words        => stream_req.cmd.words,
                                                         status       => v_status,
                                                         msg          => format_msg(stream_req.cmd),
                                                         xy2_if       => xy2_vvc_if,
                                                         scope        => C_SCOPE,
                                                         msg_id_panel => get_msg_id_panel(stream_req.cmd, vvc_config),
                                                         config       => stream_req.config);
              remember_positions(stream_req.cmd.words);
            when CONTROLLER_RECEIVE_STATUS =>
              -- A repeat frame that returns its status
              if stream_has_started then
                v_words := v_last_positions;
                xy2_controller_transmit_and_receive_status(words        => v_last_positions,
                                                           status       => v_status,
                                                           msg          => format_msg(stream_req.cmd),
                                                           xy2_if       => xy2_vvc_if,
                                                           scope        => C_SCOPE,
                                                           msg_id_panel => get_msg_id_panel(stream_req.cmd, vvc_config),
                                                           config       => stream_req.config);
                v_repeating := false;
              else
                alert(TB_ERROR, to_string(stream_req.cmd.proc_call) & "=> No frames yet: the stream starts once every " &
                      "axis in use has sent a position word. Nothing received." & add_msg_delimiter(format_msg(stream_req.cmd)),
                      C_SCOPE);
                v_sent := false;
              end if;
            when others =>
              xy2_controller_transmit(words        => stream_req.cmd.words,
                                      msg          => format_msg(stream_req.cmd),
                                      xy2_if       => xy2_vvc_if,
                                      scope        => C_SCOPE,
                                      msg_id_panel => get_msg_id_panel(stream_req.cmd, vvc_config),
                                      config       => stream_req.config);
              remember_positions(stream_req.cmd.words);
          end case;
          stream_ack <= (idx => v_request_idx, status => v_status, words => v_words, sent => v_sent);
          -- A status frame returns at the next frame boundary, before the executor can post its next request: wait for
          -- that request, or for the executor's report that none follows, without letting time pass
          if is_status_operation(stream_req.cmd.operation) and to_x01(xy2_vvc_if.sendck) = '1' and
             xy2_vvc_if.sendck'last_event = 0 ns then
            wait until stream_req.idx /= v_request_idx or stream_no_request = v_request_idx;
            v_at_boundary := true;
          end if;
        elsif stream_has_started then
          send_repeat_frame;
        else
          drive_idle_lines;             -- one gap bit, until the next rising edge
        end if;
      end loop;
    end process p_stream;
  end generate g_stream;
  --==========================================================================================

  --==========================================================================================
  -- Status frames (scan-head role with status channels)
  -- - Drives the status lines of the axes in use '0' from time 0. At every frame start (the falling SENDCK edge that
  --   samples bit 19, SYNC having risen since the previous sample) it drives the status armed by the executor, if any,
  --   else bfm_config.default_status, for that frame.
  -- - An invalid default status raises TB_ERROR once until it changes; frames are not driven while it is invalid.
  --==========================================================================================
  g_status : if GC_ROLE = SCAN_HEAD and GC_STATUS_ENABLED generate
    p_status : process is
      variable v_config          : t_xy2_bfm_config;
      variable v_rejected        : boolean := false;  -- default status reported as invalid
      variable v_rejected_status : t_xy2_axis_words;
    begin
      xy2_vvc_if.x_stat <= '0';
      xy2_vvc_if.y_stat <= '0';
      if GC_NUM_AXES > t_xy2_axis'pos(AXIS_Z) then
        xy2_vvc_if.z_stat <= '0';
      end if;
      loop
        wait until falling_edge(xy2_vvc_if.sendck);
        if to_x01(xy2_vvc_if.sync) = '1' and xy2_vvc_if.sync'last_event < vvc_config.bfm_config.clock_period then
          v_config                 := vvc_config.bfm_config;
          v_config.num_axes        := GC_NUM_AXES;
          v_config.status_enabled  := GC_STATUS_ENABLED;
          v_config.id_for_bfm_wait := ID_NEVER;
          if status_req.idx /= status_taken then
            status_taken <= status_req.idx;
            xy2_scan_head_transmit_status(status         => status_req.cmd.words,
                                          msg            => format_msg(status_req.cmd),
                                          xy2_if         => xy2_vvc_if,
                                          terminate_loop => no_terminate,
                                          scope          => C_SCOPE,
                                          msg_id_panel   => get_msg_id_panel(status_req.cmd, vvc_config),
                                          config         => v_config);
          elsif status_is_raw(v_config.default_status) then
            v_rejected          := false;
            v_config.id_for_bfm := ID_NEVER;
            xy2_scan_head_transmit_status(status         => v_config.default_status,
                                          msg            => "default status",
                                          xy2_if         => xy2_vvc_if,
                                          terminate_loop => no_terminate,
                                          scope          => C_SCOPE,
                                          msg_id_panel   => vvc_config.msg_id_panel,
                                          config         => v_config);
          elsif not v_rejected or v_config.default_status /= v_rejected_status then
            alert(TB_ERROR, "bfm_config.default_status " & to_string(v_config.default_status) & ": status words are RAW " &
                  "on every axis in use. Status frames are not driven until it is valid.", C_SCOPE);
            v_rejected        := true;
            v_rejected_status := v_config.default_status;
          end if;
        end if;
      end loop;
    end process p_status;
  end generate g_status;
--==========================================================================================

end architecture behave;
