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

library uvvm_util;
context uvvm_util.uvvm_util_context;

library uvvm_vvc_framework;
use uvvm_vvc_framework.ti_vvc_framework_support_pkg.all;

-- Include Verification IPs
library p2l2_vip_xy2;
context p2l2_vip_xy2.vvc_context;

--hdlregression:tb
-- Test case entity
-- VVC-to-VVC: three links of controller and scan-head VVCs (xy2_vvc_th).
entity xy2_vvc_tb is
  generic(
    GC_TESTCASE : string := "UVVM"
  );
end entity;

-- Test case architecture
architecture func of xy2_vvc_tb is

  constant C_SCOPE : string := C_TB_SCOPE_DEFAULT;

  -- Instances in the test harness
  constant C_CONTROLLER_A : natural := 1;
  constant C_SCAN_HEAD_A  : natural := 2;
  constant C_CONTROLLER_B : natural := 4;
  constant C_SCAN_HEAD_B  : natural := 5;
  constant C_CONTROLLER_C : natural := 6;

  constant C_CLOCK_PERIOD    : time := C_XY2_CLOCK_PERIOD_DEFAULT;
  constant C_CLOCK_HIGH_TIME : time := C_XY2_BFM_CONFIG_DEFAULT.clock_high_time;
  constant C_AWAIT_TIMEOUT   : time := 100 us; -- longest wait for a VVC, ten word slots at 2 MHz

  type t_words_array is array (natural range <>) of t_xy2_axis_words;

  -- 2 axes: boundary values of every type and raw words. The scan head returns a raw word that forms a valid word
  -- as that word.
  constant C_WORDS_2_AXES : t_words_array(0 to 5) := (
    xy2_axis_words(xy2_position_16(x"0000"), xy2_position_16(x"FFFF")),
    xy2_axis_words(xy2_position_18("00" & x"0000"), xy2_position_18("11" & x"FFFF")),
    xy2_axis_words(xy2_command(code => x"00", param => x"00"), xy2_command(code => x"FF", param => x"FF")),
    -- an 18-bit position with D17 = D16 = 1 and a command: the same first 19 bits, only the parity differs
    xy2_axis_words(xy2_position_18("11" & x"0000"), xy2_command(code => x"00", param => x"00")),
    -- a raw 16-bit position x"8000" and the undefined type bits 000
    xy2_axis_words(xy2_raw(b"001_1000000000000000_0"), xy2_raw(b"000_1010101010101010_1")),
    -- the undefined type bits 010 and 011
    xy2_axis_words(xy2_raw(b"010_0000000011111111_0"), xy2_raw(b"011_1111111100000000_1"))
  );
  constant C_WORDS_2_AXES_RECEIVED : t_words_array(0 to 5) := (
    C_WORDS_2_AXES(0), C_WORDS_2_AXES(1), C_WORDS_2_AXES(2), C_WORDS_2_AXES(3),
    xy2_axis_words(xy2_position_16(x"8000"), xy2_raw(b"000_1010101010101010_1")),
    C_WORDS_2_AXES(5)
  );

  -- 3 axes: one type per axis, in both orders
  constant C_WORDS_3_AXES : t_words_array(0 to 1) := (
    xy2_axis_words(xy2_position_16(x"8000"), xy2_command(code => x"12", param => x"34"), xy2_position_18("10" & x"AAAA")),
    xy2_axis_words(xy2_position_18("01" & x"5555"), xy2_position_16(x"7FFF"), xy2_command(code => x"AB", param => x"CD"))
  );

  constant C_SLOT_A : t_xy2_axis_words := xy2_axis_words(xy2_position_16(x"1234"), xy2_position_16(x"5678"));

  signal link_a : t_xy2_if := init_xy2_if_signals(VOID);
  signal link_b : t_xy2_if := init_xy2_if_signals(VOID);
  signal link_c : t_xy2_if := init_xy2_if_signals(VOID);

  -- Every alert level counted as expected so far; TB_FAILURE, which no test case expects, if not
  procedure check_alerts(constant msg : in string) is
    type t_alert_level_array is array (natural range <>) of t_alert_level;
    constant C_LEVELS : t_alert_level_array := (NOTE, TB_NOTE, WARNING, TB_WARNING, ERROR, TB_ERROR, FAILURE, TB_FAILURE);
  begin
    for i in C_LEVELS'range loop
      check_value(get_alert_counter(C_LEVELS(i), REGARD), get_alert_counter(C_LEVELS(i), EXPECT), TB_FAILURE,
                  msg & ": " & to_upper(t_alert_level'image(C_LEVELS(i))) & " alerts as expected", C_SCOPE, ID_NEVER);
    end loop;
  end procedure check_alerts;

  -- Called at a rising SENDCK edge: checks the high time and the period of the next num_periods periods
  procedure check_sendck(
    signal   sendck          : in std_logic;
    constant num_periods     : in positive;
    constant clock_period    : in time;
    constant clock_high_time : in time;
    constant msg             : in string
  ) is
    variable v_rise : time;
  begin
    for i in 1 to num_periods loop
      v_rise := now;
      wait until falling_edge(sendck);
      check_value(now - v_rise, clock_high_time, ERROR, msg & ": high time of period " & to_string(i), C_SCOPE);
      wait until rising_edge(sendck);
      check_value(now - v_rise, clock_period, ERROR, msg & ": period " & to_string(i), C_SCOPE);
    end loop;
  end procedure check_sendck;

  -- Type and value per axis, and no parity error
  procedure check_words(
    constant received : in t_xy2_received_axis_words;
    constant expected : in t_xy2_axis_words;
    constant msg      : in string
  ) is
  begin
    for axis in t_xy2_axis loop
      check_value(received(axis).word = expected(axis), ERROR, msg & ", " & to_string(axis) & ": received " &
                  to_string(received(axis).word) & ", expected " & to_string(expected(axis)), C_SCOPE);
      check_value(received(axis).parity_error, false, ERROR, msg & ", " & to_string(axis) & ": no parity error", C_SCOPE);
    end loop;
  end procedure check_words;

begin

  -----------------------------------------------------------------------------
  -- Instantiate test harness
  -----------------------------------------------------------------------------
  i_test_harness : entity work.xy2_vvc_th(struct_vvc)
    port map(
      link_a => link_a,
      link_b => link_b,
      link_c => link_c
    );

  ------------------------------------------------
  -- PROCESS: p_main
  ------------------------------------------------
  p_main : process is
    variable v_cmd_idx : integer_vector(C_WORDS_2_AXES'range);
    variable v_result  : t_xy2_received_axis_words;
    variable v_rise    : time;
    variable v_start   : time;
  begin
    -- To avoid that log files from different test cases (run in separate
    -- simulations) overwrite each other.
    set_log_file_name(GC_TESTCASE & "_Log.txt");
    set_alert_file_name(GC_TESTCASE & "_Alert.txt");

    await_uvvm_initialization(VOID);

    log(ID_LOG_HDR_LARGE, "Simulating " & GC_TESTCASE, C_SCOPE);

    --============================================================================================================================
    if GC_TESTCASE = "sendck_generation" then
      log(ID_LOG_HDR, "SENDCK '0' at time 0; a change at time 0 applies from the first rising edge", C_SCOPE);
      check_value(now, 0 ns, TB_FAILURE, "still at time 0", C_SCOPE);
      shared_xy2_vvc_config(C_CONTROLLER_C).bfm_config.clock_period    := 250 ns;
      shared_xy2_vvc_config(C_CONTROLLER_C).bfm_config.clock_high_time := 100 ns;
      check_value(link_a.sendck, '0', ERROR, "link A: SENDCK '0' at time 0", C_SCOPE);
      check_value(link_b.sendck, '0', ERROR, "link B: SENDCK '0' at time 0", C_SCOPE);
      check_value(link_c.sendck, '0', ERROR, "link C: SENDCK '0' at time 0", C_SCOPE);
      -- The controllers drive SYNC and the channels in use '0' before the first slot
      check_value(link_a.sync, '0', ERROR, "link A: SYNC '0'", C_SCOPE);
      check_value(link_a.channel_x, '0', ERROR, "link A: CHANNEL_X '0'", C_SCOPE);
      check_value(link_a.channel_y, '0', ERROR, "link A: CHANNEL_Y '0'", C_SCOPE);
      check_value(link_a.channel_z, 'Z', MATCH_EXACT, ERROR, "link A: CHANNEL_Z not driven with 2 axes", C_SCOPE);
      check_value(link_b.channel_z, '0', ERROR, "link B: CHANNEL_Z '0' with 3 axes", C_SCOPE);
      -- The low phase before the first rising edge comes from the generic configuration on every link
      wait until rising_edge(link_c.sendck);
      check_value(now, C_CLOCK_PERIOD - C_CLOCK_HIGH_TIME, ERROR, "link C: first rising edge after the generic low phase", C_SCOPE);
      check_value(link_a.sendck, '1', ERROR, "link A: first rising edge at the same time", C_SCOPE);
      check_value(link_b.sendck, '1', ERROR, "link B: first rising edge at the same time", C_SCOPE);
      check_sendck(link_c.sendck, 4, 250 ns, 100 ns, "link C, changed at time 0");
      check_alerts("change at time 0");

      log(ID_LOG_HDR, "SENDCK runs with the generic configuration without any command", C_SCOPE);
      wait until rising_edge(link_a.sendck);
      check_sendck(link_a.sendck, 4, C_CLOCK_PERIOD, C_CLOCK_HIGH_TIME, "link A");
      wait until rising_edge(link_b.sendck);
      check_sendck(link_b.sendck, 4, C_CLOCK_PERIOD, C_CLOCK_HIGH_TIME, "link B");
      check_alerts("generic configuration");

      log(ID_LOG_HDR, "A change during a word applies from the next rising edge", C_SCOPE);
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A, C_SLOT_A, "slot during which the clock changes");
      wait until rising_edge(link_a.sync);
      v_rise := now;
      wait for 100 ns;                  -- within the high phase of the first bit
      shared_xy2_vvc_config(C_CONTROLLER_A).bfm_config.clock_period    := 1 us;
      shared_xy2_vvc_config(C_CONTROLLER_A).bfm_config.clock_high_time := 300 ns;
      wait until falling_edge(link_a.sendck);
      check_value(now - v_rise, C_CLOCK_HIGH_TIME, ERROR, "the current period keeps its high time", C_SCOPE);
      wait until rising_edge(link_a.sendck);
      check_value(now - v_rise, C_CLOCK_PERIOD, ERROR, "the current period keeps its length", C_SCOPE);
      check_sendck(link_a.sendck, 3, 1 us, 300 ns, "link A after the change");
      check_value(link_a.sync, '1', ERROR, "the change happened during the word", C_SCOPE);
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      check_alerts("change during a word");

      log(ID_LOG_HDR, "An invalid pair raises TB_ERROR once and the last valid values stay", C_SCOPE);
      -- high time equal to the period
      shared_xy2_vvc_config(C_CONTROLLER_A).bfm_config.clock_period    := C_CLOCK_PERIOD;
      shared_xy2_vvc_config(C_CONTROLLER_A).bfm_config.clock_high_time := C_CLOCK_PERIOD;
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      wait until rising_edge(link_a.sendck);
      check_alerts("high time equal to the period");
      check_sendck(link_a.sendck, 3, 1 us, 300 ns, "link A keeps the last valid values");
      check_alerts("reported once");
      -- high time 0 ns
      shared_xy2_vvc_config(C_CONTROLLER_A).bfm_config.clock_high_time := 0 ns;
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      wait until rising_edge(link_a.sendck);
      check_alerts("high time 0 ns");
      check_sendck(link_a.sendck, 2, 1 us, 300 ns, "link A keeps the last valid values");
      -- valid again
      shared_xy2_vvc_config(C_CONTROLLER_A).bfm_config.clock_high_time := C_CLOCK_HIGH_TIME;
      wait until rising_edge(link_a.sendck);
      check_sendck(link_a.sendck, 2, C_CLOCK_PERIOD, C_CLOCK_HIGH_TIME, "link A with a valid pair again");
      check_alerts("valid pair again");

    --============================================================================================================================
    elsif GC_TESTCASE = "transmit_and_receive" then
      log(ID_LOG_HDR, "Link A, 2 axes: every word type, received with receive and expect", C_SCOPE);
      -- the undefined type bits 000, 010 and 011 raise the word-error alert
      increment_expected_alerts_and_stop_limit(ERROR, 3);
      for i in C_WORDS_2_AXES'range loop
        if i mod 2 = 0 then
          xy2_scan_head_receive(XY2_VVCT, C_SCAN_HEAD_A, "slot " & to_string(i));
          v_cmd_idx(i) := get_last_received_cmd_idx(XY2_VVCT, C_SCAN_HEAD_A);
        else
          xy2_scan_head_expect(XY2_VVCT, C_SCAN_HEAD_A, C_WORDS_2_AXES_RECEIVED(i), "slot " & to_string(i));
        end if;
      end loop;
      for i in C_WORDS_2_AXES'range loop
        xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A, C_WORDS_2_AXES(i), "slot " & to_string(i));
      end loop;
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      await_completion(XY2_VVCT, C_SCAN_HEAD_A, C_AWAIT_TIMEOUT);
      check_alerts("link A");
      for i in C_WORDS_2_AXES'range loop
        if i mod 2 = 0 then
          fetch_result(XY2_VVCT, C_SCAN_HEAD_A, v_cmd_idx(i), v_result, "slot " & to_string(i));
          check_words(v_result, C_WORDS_2_AXES_RECEIVED(i), "link A, slot " & to_string(i));
        end if;
      end loop;

      log(ID_LOG_HDR, "Link B, 3 axes", C_SCOPE);
      xy2_scan_head_receive(XY2_VVCT, C_SCAN_HEAD_B, "slot 0");
      v_cmd_idx(0) := get_last_received_cmd_idx(XY2_VVCT, C_SCAN_HEAD_B);
      xy2_scan_head_expect(XY2_VVCT, C_SCAN_HEAD_B, C_WORDS_3_AXES(1), "slot 1");
      for i in C_WORDS_3_AXES'range loop
        xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_B, C_WORDS_3_AXES(i), "slot " & to_string(i));
      end loop;
      await_completion(XY2_VVCT, C_CONTROLLER_B, C_AWAIT_TIMEOUT);
      await_completion(XY2_VVCT, C_SCAN_HEAD_B, C_AWAIT_TIMEOUT);
      check_alerts("link B");
      fetch_result(XY2_VVCT, C_SCAN_HEAD_B, v_cmd_idx(0), v_result, "slot 0");
      check_words(v_result, C_WORDS_3_AXES(0), "link B, slot 0");

      log(ID_LOG_HDR, "A mismatch in expect raises its alert", C_SCOPE);
      xy2_scan_head_expect(XY2_VVCT, C_SCAN_HEAD_B, C_WORDS_3_AXES(0), "slot 1 expected, slot 0 sent");
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_B, C_WORDS_3_AXES(1), "slot 1");
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      await_completion(XY2_VVCT, C_SCAN_HEAD_B, C_AWAIT_TIMEOUT);
      check_alerts("expect mismatch");

      log(ID_LOG_HDR, "Expect passes max_receptions and its own timeout to the BFM", C_SCOPE);
      xy2_scan_head_expect(XY2_VVCT, C_SCAN_HEAD_B, C_WORDS_3_AXES(1), "slot 1 after skipping slot 0", max_receptions => 2);
      for i in C_WORDS_3_AXES'range loop
        xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_B, C_WORDS_3_AXES(i), "slot " & to_string(i));
      end loop;
      await_completion(XY2_VVCT, C_SCAN_HEAD_B, C_AWAIT_TIMEOUT);
      check_alerts("max_receptions");
      v_rise := now;
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      xy2_scan_head_expect(XY2_VVCT, C_SCAN_HEAD_B, C_WORDS_3_AXES(0), "no slot sent", timeout => 10 us);
      await_completion(XY2_VVCT, C_SCAN_HEAD_B, C_AWAIT_TIMEOUT);
      check_alerts("own timeout");
      check_value(now - v_rise, 10 us, ERROR, "expect ended at its own timeout", C_SCOPE);

    --============================================================================================================================
    elsif GC_TESTCASE = "role_and_argument_errors" then
      log(ID_LOG_HDR, "Commands of the other role raise TB_ERROR", C_SCOPE);
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      xy2_scan_head_receive(XY2_VVCT, C_CONTROLLER_A, "receive on a controller");
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      check_alerts("receive on a controller");
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      xy2_scan_head_expect(XY2_VVCT, C_CONTROLLER_A, C_SLOT_A, "expect on a controller");
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      check_alerts("expect on a controller");
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      xy2_controller_transmit(XY2_VVCT, C_SCAN_HEAD_A, C_SLOT_A, "transmit on a scan head");
      await_completion(XY2_VVCT, C_SCAN_HEAD_A, C_AWAIT_TIMEOUT);
      check_alerts("transmit on a scan head");

      log(ID_LOG_HDR, "Words that do not fit num_axes raise TB_ERROR", C_SCOPE);
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A, xy2_axis_words(xy2_position_16(x"0001"), C_XY2_NO_WORD),
                              "NO_WORD on Y with 2 axes");
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      check_alerts("NO_WORD within num_axes");
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A, C_WORDS_3_AXES(0), "a word on Z with 2 axes");
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      check_alerts("word beyond num_axes");

      log(ID_LOG_HDR, "A run-time change of num_axes or status_enabled raises TB_ERROR; the generics stay", C_SCOPE);
      shared_xy2_vvc_config(C_CONTROLLER_A).bfm_config.num_axes      := 3;
      shared_xy2_vvc_config(C_SCAN_HEAD_A).bfm_config.status_enabled := false;
      increment_expected_alerts_and_stop_limit(TB_ERROR, 2);
      xy2_scan_head_receive(XY2_VVCT, C_SCAN_HEAD_A, "receive after status_enabled was changed");
      v_cmd_idx(0) := get_last_received_cmd_idx(XY2_VVCT, C_SCAN_HEAD_A);
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A, C_SLOT_A, "transmit after num_axes was changed");
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      await_completion(XY2_VVCT, C_SCAN_HEAD_A, C_AWAIT_TIMEOUT);
      check_alerts("num_axes and status_enabled changed");
      check_value(shared_xy2_vvc_config(C_CONTROLLER_A).bfm_config.num_axes, 2, ERROR, "num_axes back to GC_NUM_AXES", C_SCOPE);
      check_value(shared_xy2_vvc_config(C_SCAN_HEAD_A).bfm_config.status_enabled, true, ERROR,
                  "status_enabled back to GC_STATUS_ENABLED", C_SCOPE);
      fetch_result(XY2_VVCT, C_SCAN_HEAD_A, v_cmd_idx(0), v_result, "slot with 2 axes");
      check_words(v_result, C_SLOT_A, "the slot was sent and received with 2 axes");

      log(ID_LOG_HDR, "insert_delay with a number of cycles uses clock_period and needs it > 0 ns", C_SCOPE);
      -- a period other than the default, so the configured value is the one that counts
      shared_xy2_vvc_config(C_SCAN_HEAD_A).bfm_config.clock_period := 1 us;
      v_start := now;
      insert_delay(XY2_VVCT, C_SCAN_HEAD_A, 3, "three cycles");
      await_completion(XY2_VVCT, C_SCAN_HEAD_A, C_AWAIT_TIMEOUT);
      check_value(now - v_start, 3 us, ERROR, "insert_delay of three cycles of 1 us", C_SCOPE);
      shared_xy2_vvc_config(C_SCAN_HEAD_A).bfm_config.clock_period := 0 ns;
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      v_start := now;
      insert_delay(XY2_VVCT, C_SCAN_HEAD_A, 3, "three cycles with clock_period 0 ns");
      await_completion(XY2_VVCT, C_SCAN_HEAD_A, C_AWAIT_TIMEOUT);
      check_alerts("insert_delay with clock_period 0 ns");
      check_value(now - v_start, 0 ns, ERROR, "no delay with clock_period 0 ns", C_SCOPE);
      shared_xy2_vvc_config(C_SCAN_HEAD_A).bfm_config.clock_period := C_CLOCK_PERIOD;

    --============================================================================================================================
    else
      alert(TB_ERROR, "Unsupported test case: " & GC_TESTCASE, C_SCOPE);
    end if;

    -----------------------------------------------------------------------------
    -- Ending the simulation
    -----------------------------------------------------------------------------
    await_uvvm_completion(1000 ns, print_alert_counters => REPORT_ALERT_COUNTERS_FINAL, scope => C_SCOPE);
    log(ID_LOG_HDR, "SIMULATION COMPLETED", C_SCOPE);

    -- Finish the simulation
    std.env.stop;
    wait;                               -- to stop completely
  end process p_main;

end architecture func;
