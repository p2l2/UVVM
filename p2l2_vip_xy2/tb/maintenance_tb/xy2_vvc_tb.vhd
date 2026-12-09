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
  constant C_OBSERVER_A   : natural := 3; -- passive scan head, status disabled
  constant C_CONTROLLER_B : natural := 4;
  constant C_SCAN_HEAD_B  : natural := 5;
  constant C_CONTROLLER_C : natural := 6;
  constant C_SCAN_HEAD_C  : natural := 7;

  constant C_CLOCK_PERIOD    : time := C_XY2_CLOCK_PERIOD_DEFAULT;
  constant C_CLOCK_HIGH_TIME : time := C_XY2_BFM_CONFIG_DEFAULT.clock_high_time;
  constant C_AWAIT_TIMEOUT   : time := 100 us; -- longest wait for a VVC, ten word slots at 2 MHz
  constant C_SLOT_TIME       : time := C_XY2_WORD_LENGTH * C_CLOCK_PERIOD;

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

  -- Positions held by the stream, 16-bit and 18-bit mixed
  constant C_PATH : t_words_array(0 to 3) := (
    xy2_axis_words(xy2_position_16(x"0100"), xy2_position_18("00" & x"0200")),
    xy2_axis_words(xy2_position_18("10" & x"0300"), xy2_position_16(x"0400")),
    xy2_axis_words(xy2_position_16(x"0500"), xy2_position_16(x"0600")),
    xy2_axis_words(xy2_position_18("01" & x"0700"), xy2_position_18("11" & x"0800"))
  );

  -- 3 axes: positions only, so the stream starts
  constant C_PATH_3_AXES : t_words_array(0 to 1) := (
    xy2_axis_words(xy2_position_16(x"0A00"), xy2_position_16(x"0B00"), xy2_position_18("01" & x"0C00")),
    xy2_axis_words(xy2_position_18("10" & x"0D00"), xy2_position_16(x"0E00"), xy2_position_16(x"0F00"))
  );

  -- Status words as raw line bits, bit 19 first; the first and the last bit differ between the words
  constant C_STATUS_DEFAULT : t_xy2_axis_words := xy2_axis_words(xy2_raw(x"A5A5A"), xy2_raw(x"5A5A5"));
  constant C_STATUS_1       : t_xy2_axis_words := xy2_axis_words(xy2_raw(x"F0F0F"), xy2_raw(x"0F0F0"));
  constant C_STATUS_2       : t_xy2_axis_words := xy2_axis_words(xy2_raw(x"12345"), xy2_raw(x"ABCDE"));
  constant C_STATUS_CHANGED : t_xy2_axis_words := xy2_axis_words(xy2_raw(x"FFFFF"), xy2_raw(x"00001"));
  constant C_STATUS_3_AXES_DEFAULT : t_xy2_axis_words := xy2_axis_words(xy2_raw(x"11111"), xy2_raw(x"22222"), xy2_raw(x"33333"));
  constant C_STATUS_3_AXES         : t_xy2_axis_words := xy2_axis_words(xy2_raw(x"80001"), xy2_raw(x"C0003"), xy2_raw(x"E0007"));

  -- A 2-axis transmit to ALL_INSTANCES is rejected with TB_ERROR by the scan heads 2, 3, 5 and 7 (other role) and by
  -- controller B (no word for Z)
  constant C_ALL_INSTANCES_REJECTIONS : natural := 5;

  signal link_a : t_xy2_if := init_xy2_if_signals(VOID);
  signal link_b : t_xy2_if := init_xy2_if_signals(VOID);
  signal link_c : t_xy2_if := init_xy2_if_signals(VOID);

  -- Frames seen on a link, from the rising SYNC edge to the sample with SYNC low after it. Frame n is kept at index
  -- n mod C_MAX_FRAMES, so only the last C_MAX_FRAMES frames can be read.
  constant C_MAX_FRAMES        : positive := 64;
  constant C_MAX_RECORDED_BITS : positive := 32; -- longer than any frame the tests send
  type t_recorded_bits is array (t_xy2_axis) of std_ulogic_vector(C_MAX_RECORDED_BITS - 1 downto 0);
  type t_frame is record
    sync_rise_time : time;             -- rising SYNC edge
    sync_high_bits : natural;          -- samples with SYNC high
    gap_bits       : natural;          -- samples with SYNC low between the end of the previous frame and this one
    num_bits       : natural;          -- samples in the frame
    bits           : t_recorded_bits;  -- per axis channel, the last sample rightmost
  end record;
  type t_frame_array is array (0 to C_MAX_FRAMES - 1) of t_frame;

  signal frames_a     : t_frame_array;
  signal num_frames_a : natural := 0;
  signal frames_b     : t_frame_array;
  signal num_frames_b : natural := 0;

  -- Line recorder: samples SYNC and the channels on each falling SENDCK edge and stores each frame. Decodes nothing,
  -- so the tests compare line bits instead of trusting the VIP's own decoder.
  procedure record_frames(
    signal xy2_if     : in  t_xy2_if;
    signal frames     : out t_frame_array;
    signal num_frames : out natural
  ) is
    variable v_frame    : t_frame;
    variable v_in_frame : boolean := false;
    variable v_low_bits : natural := 0;
    variable v_count    : natural := 0;
  begin
    num_frames <= 0;
    loop
      wait until falling_edge(xy2_if.sendck);
      if xy2_if.sync = '1' and not v_in_frame then
        v_in_frame := true;
        v_frame    := (sync_rise_time => now - xy2_if.sync'last_event,
                       sync_high_bits => 0,
                       gap_bits       => v_low_bits,
                       num_bits       => 0,
                       bits           => (others => (others => '0')));
      end if;
      if v_in_frame then
        v_frame.bits(AXIS_X) := v_frame.bits(AXIS_X)(C_MAX_RECORDED_BITS - 2 downto 0) & xy2_if.channel_x;
        v_frame.bits(AXIS_Y) := v_frame.bits(AXIS_Y)(C_MAX_RECORDED_BITS - 2 downto 0) & xy2_if.channel_y;
        v_frame.bits(AXIS_Z) := v_frame.bits(AXIS_Z)(C_MAX_RECORDED_BITS - 2 downto 0) & xy2_if.channel_z;
        v_frame.num_bits     := v_frame.num_bits + 1;
        if xy2_if.sync = '1' then
          v_frame.sync_high_bits := v_frame.sync_high_bits + 1;
        else
          frames(v_count mod C_MAX_FRAMES) <= v_frame;
          v_count    := v_count + 1;
          num_frames <= v_count;
          v_in_frame := false;
          v_low_bits := 0;
        end if;
      else
        v_low_bits := v_low_bits + 1;
      end if;
    end loop;
  end procedure record_frames;

  -- Recorded frame idx; TB_FAILURE if it is no longer kept or not yet recorded
  impure function frame(
    signal   frames     : in t_frame_array;
    signal   num_frames : in natural;
    constant idx        : in natural
  ) return t_frame is
  begin
    check_value(idx < num_frames and idx + C_MAX_FRAMES >= num_frames, TB_FAILURE,
                "Recorder: frame " & to_string(idx) & " is kept", C_TB_SCOPE_DEFAULT, ID_NEVER);
    return frames(idx mod C_MAX_FRAMES);
  end function frame;

  -- Waits until the recorder has stored frame idx
  procedure await_frame(
    signal   num_frames : in natural;
    constant idx        : in natural
  ) is
  begin
    if num_frames <= idx then
      wait until num_frames > idx for C_AWAIT_TIMEOUT;
    end if;
    check_value(num_frames > idx, ERROR, "Recorder has frame " & to_string(idx), C_TB_SCOPE_DEFAULT, ID_NEVER);
  end procedure await_frame;

  -- Waits for the first frame whose SYNC rose at or after start_time and returns its index
  procedure await_frame_from(
    signal   frames     : in  t_frame_array;
    signal   num_frames : in  natural;
    constant start_time : in  time;
    variable idx        : out natural
  ) is
    variable v_idx : natural := 0;
  begin
    if num_frames > C_MAX_FRAMES then
      v_idx := num_frames - C_MAX_FRAMES;
    end if;
    loop
      await_frame(num_frames, v_idx);
      if num_frames <= v_idx or frames(v_idx mod C_MAX_FRAMES).sync_rise_time >= start_time then
        idx := v_idx;
        return;
      end if;
      v_idx := v_idx + 1;
    end loop;
  end procedure await_frame_from;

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

  -- Waits for the next rising SYNC edge, the start of a frame
  procedure await_sync_rise(
    signal   sync : in std_logic;
    constant msg  : in string
  ) is
  begin
    wait until rising_edge(sync) for C_AWAIT_TIMEOUT;
    check_value(rising_edge(sync), ERROR, msg & ": SYNC rises", C_SCOPE, ID_NEVER);
  end procedure await_sync_rise;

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

  p_record_a : record_frames(link_a, frames_a, num_frames_a);
  p_record_b : record_frames(link_b, frames_b, num_frames_b);

  ------------------------------------------------
  -- PROCESS: p_main
  ------------------------------------------------
  p_main : process is
    variable v_cmd_idx : integer_vector(C_WORDS_2_AXES'range);
    variable v_result  : t_xy2_received_axis_words;
    variable v_rise    : time;
    variable v_start   : time;
    variable v_issue   : time;
    variable v_idx     : natural;
    variable v_first   : natural;
    variable v_period  : time;

    -- Frames first + 1 to first + num_repeats on link A repeat the line bits of frame first, back to back; the next
    -- frame follows back to back with other words
    procedure check_repeats(
      constant first       : in natural;
      constant num_repeats : in natural;
      constant msg         : in string
    ) is
      constant C_LAST : natural := first + num_repeats + 1;
    begin
      await_frame(num_frames_a, C_LAST);
      for i in first + 1 to C_LAST loop
        check_value(frame(frames_a, num_frames_a, i).gap_bits, 0, ERROR, msg & ": frame " & to_string(i - first) &
                    " back to back", C_SCOPE);
      end loop;
      for i in first + 1 to C_LAST - 1 loop
        check_value(frame(frames_a, num_frames_a, i).bits = frame(frames_a, num_frames_a, first).bits, ERROR,
                    msg & ": frame " & to_string(i - first) & " repeats the words", C_SCOPE);
      end loop;
      check_value(frame(frames_a, num_frames_a, C_LAST).bits /= frame(frames_a, num_frames_a, first).bits, ERROR,
                  msg & ": the next slot follows after " & to_string(num_repeats) & " repeat slots", C_SCOPE);
      check_value(frame(frames_a, num_frames_a, C_LAST).sync_rise_time - frame(frames_a, num_frames_a, first).sync_rise_time,
                  (num_repeats + 1) * C_SLOT_TIME, ERROR, msg & ": time to the next slot", C_SCOPE);
    end procedure check_repeats;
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
      await_sync_rise(link_a.sync, "link A");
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
      -- link C, where nothing is sent; links A and B stream
      xy2_scan_head_expect(XY2_VVCT, C_SCAN_HEAD_C, C_SLOT_A, "no slot sent", timeout => 10 us);
      await_completion(XY2_VVCT, C_SCAN_HEAD_C, C_AWAIT_TIMEOUT);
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
    elsif GC_TESTCASE = "continuous_stream" then
      log(ID_LOG_HDR, "Link A: SYNC low until every axis has sent a position word; rejected slots and raw words do not count",
          C_SCOPE);
      -- the scan heads receive across these gaps on purpose
      shared_xy2_vvc_config(C_SCAN_HEAD_A).bfm_config.gap_severity := NO_ALERT;
      shared_xy2_vvc_config(C_SCAN_HEAD_B).bfm_config.gap_severity := NO_ALERT;
      wait for 3 * C_SLOT_TIME;         -- no command yet
      check_value(num_frames_a, 0, ERROR, "no frame without a command", C_SCOPE);
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A, xy2_axis_words(C_PATH(0)(AXIS_X), C_XY2_NO_WORD),
                              "NO_WORD on Y: rejected");
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      check_alerts("rejected slot");
      v_issue := now;
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A,
                              xy2_axis_words(xy2_raw(b"000_1100110011001100_1"), C_PATH(0)(AXIS_Y)),
                              "raw word on X, position on Y");
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      check_value(num_frames_a, 1, ERROR, "await_completion returned after the slot", C_SCOPE);
      await_frame_from(frames_a, num_frames_a, v_issue, v_first);
      check_value(frame(frames_a, num_frames_a, v_first).sync_rise_time - v_issue <= C_CLOCK_PERIOD, ERROR,
                  "before the stream has started, a slot starts at the next rising SENDCK edge", C_SCOPE);
      wait for 2 * C_SLOT_TIME;
      check_value(num_frames_a, v_first + 1, ERROR, "no repeat slot: X has sent no position word yet", C_SCOPE);
      -- the raw word on X ends with a '1'
      check_value(link_a.channel_x, '0', ERROR, "CHANNEL_X '0' in the gap", C_SCOPE);
      check_value(link_a.channel_y, '0', ERROR, "CHANNEL_Y '0' in the gap", C_SCOPE);

      log(ID_LOG_HDR, "Link A: the stream starts after a slot with a command word; commands are not repeated", C_SCOPE);
      -- the repeat slot carries X from the second slot and Y from the first
      xy2_scan_head_expect(XY2_VVCT, C_SCAN_HEAD_A, C_PATH(0), "first repeat slot, after the slot with the command",
                           max_receptions => 2);
      v_issue := now;
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A,
                              xy2_axis_words(C_PATH(0)(AXIS_X), xy2_command(code => x"5A", param => x"A5")),
                              "position on X, command on Y");
      await_frame_from(frames_a, num_frames_a, v_issue, v_idx);
      check_value(v_idx, v_first + 1, ERROR, "the second slot is the next frame", C_SCOPE);
      check_value(frame(frames_a, num_frames_a, v_idx).gap_bits > 1, ERROR, "SYNC low between the two slots", C_SCOPE);
      await_frame(num_frames_a, v_idx + 1);
      check_value(frame(frames_a, num_frames_a, v_idx + 1).gap_bits, 0, ERROR, "repeat slot back to back", C_SCOPE);
      check_value(frame(frames_a, num_frames_a, v_idx + 1).bits(AXIS_X), frame(frames_a, num_frames_a, v_idx).bits(AXIS_X),
                  MATCH_EXACT, ERROR, "repeat slot: X carries the position of the second slot", C_SCOPE);
      check_value(frame(frames_a, num_frames_a, v_idx + 1).bits(AXIS_Y), frame(frames_a, num_frames_a, v_first).bits(AXIS_Y),
                  MATCH_EXACT, ERROR, "repeat slot: Y carries the position of the first slot", C_SCOPE);
      await_completion(XY2_VVCT, C_SCAN_HEAD_A, C_AWAIT_TIMEOUT);
      check_alerts("stream start on link A");

      log(ID_LOG_HDR, "Link B, 3 axes: the stream starts when Y and Z have sent a position too", C_SCOPE);
      v_issue := now;
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_B, C_WORDS_3_AXES(0), "command on Y");
      await_frame_from(frames_b, num_frames_b, v_issue, v_first);
      wait for 2 * C_SLOT_TIME;
      check_value(num_frames_b, v_first + 1, ERROR, "no repeat slot: Y has sent only a command word", C_SCOPE);
      -- the repeat slot carries X and Y from the second slot and Z from the first
      xy2_scan_head_expect(XY2_VVCT, C_SCAN_HEAD_B,
                           xy2_axis_words(C_WORDS_3_AXES(1)(AXIS_X), C_WORDS_3_AXES(1)(AXIS_Y), C_WORDS_3_AXES(0)(AXIS_Z)),
                           "first repeat slot", max_receptions => 2);
      v_issue := now;
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_B, C_WORDS_3_AXES(1), "command on Z");
      await_frame_from(frames_b, num_frames_b, v_issue, v_idx);
      await_frame(num_frames_b, v_idx + 1);
      check_value(frame(frames_b, num_frames_b, v_idx + 1).gap_bits, 0, ERROR, "repeat slot back to back", C_SCOPE);
      for axis in AXIS_X to AXIS_Y loop
        check_value(frame(frames_b, num_frames_b, v_idx + 1).bits(axis), frame(frames_b, num_frames_b, v_idx).bits(axis),
                    MATCH_EXACT, ERROR, "repeat slot: " & to_string(axis) & " from the second slot", C_SCOPE);
      end loop;
      check_value(frame(frames_b, num_frames_b, v_idx + 1).bits(AXIS_Z), frame(frames_b, num_frames_b, v_first).bits(AXIS_Z),
                  MATCH_EXACT, ERROR, "repeat slot: Z from the first slot", C_SCOPE);
      await_completion(XY2_VVCT, C_SCAN_HEAD_B, C_AWAIT_TIMEOUT);
      check_alerts("stream start on link B");
      -- from here on the stream has no gaps
      shared_xy2_vvc_config(C_SCAN_HEAD_A).bfm_config.gap_severity := ERROR;
      shared_xy2_vvc_config(C_SCAN_HEAD_B).bfm_config.gap_severity := ERROR;

      log(ID_LOG_HDR, "Link A: queued slots follow back to back; the first waits at most one slot", C_SCOPE);
      await_sync_rise(link_a.sync, "link A");
      wait for 7 * C_CLOCK_PERIOD;      -- in the middle of a repeat slot
      v_issue := now;
      v_idx   := num_frames_a;
      -- every slot is expected in turn, so a repeat slot between them would be a mismatch
      for i in C_PATH'range loop
        xy2_scan_head_expect(XY2_VVCT, C_SCAN_HEAD_A, C_PATH(i), "path " & to_string(i));
      end loop;
      for i in C_PATH'range loop
        xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A, C_PATH(i), "path " & to_string(i));
      end loop;
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      -- the repeat slot in progress and the queued slots
      check_value(num_frames_a, v_idx + 1 + C_PATH'length, ERROR, "await_completion returned after the last queued slot", C_SCOPE);
      await_completion(XY2_VVCT, C_SCAN_HEAD_A, C_AWAIT_TIMEOUT);
      check_alerts("queued slots received in order");
      await_frame_from(frames_a, num_frames_a, v_issue, v_first);
      check_value(frame(frames_a, num_frames_a, v_first).sync_rise_time - v_issue < C_SLOT_TIME, ERROR,
                  "the first queued slot starts within one slot", C_SCOPE);
      -- the frame after the last queued slot is a repeat slot, which starts where the last parity bit ends
      await_frame(num_frames_a, v_first + C_PATH'length);
      for i in 0 to C_PATH'length loop
        check_value(frame(frames_a, num_frames_a, v_first + i).gap_bits, 0, ERROR, "frame " & to_string(i) & " back to back", C_SCOPE);
      end loop;
      check_value(frame(frames_a, num_frames_a, v_first + C_PATH'length).sync_rise_time -
                  frame(frames_a, num_frames_a, v_first).sync_rise_time, C_PATH'length * C_SLOT_TIME, ERROR,
                  "the queued slots take one slot time each", C_SCOPE);

      log(ID_LOG_HDR, "Link A: insert_delay holds the positions with repeat slots", C_SCOPE);
      -- The delay starts where the slot before it returns, half a bit period before the slot ends. A delay of whole
      -- slots ends there again, half a bit period before a slot boundary; a quarter bit period more ends it in the low
      -- phase before that boundary. Either way the next slot starts at that boundary.
      wait for 7 * C_CLOCK_PERIOD;      -- not at a slot boundary
      v_issue := now;
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A, C_PATH(0), "hold for five slots");
      insert_delay(XY2_VVCT, C_CONTROLLER_A, 5 * C_SLOT_TIME + C_CLOCK_PERIOD / 4, "five slots");
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A, C_PATH(1), "hold for three slots");
      -- three slots in cycles
      insert_delay(XY2_VVCT, C_CONTROLLER_A, 3 * C_XY2_WORD_LENGTH, "three slots");
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A, C_PATH(2), "after the holds");
      -- ends in the low phase before a slot boundary; the stream continues at that boundary, see below
      insert_delay(XY2_VVCT, C_CONTROLLER_A, 2 * C_SLOT_TIME + C_CLOCK_PERIOD / 4, "delay as the last command");
      await_completion(XY2_VVCT, C_CONTROLLER_A, 20 * C_SLOT_TIME);   -- 3 slots and 8 repeat slots, with margin
      await_frame_from(frames_a, num_frames_a, v_issue, v_first);
      check_repeats(v_first, 5, "delay in time");
      check_repeats(v_first + 6, 3, "delay in cycles");
      check_alerts("insert_delay");

      log(ID_LOG_HDR, "Link A: await_completion returns while the stream continues", C_SCOPE);
      -- the last slot of the previous step, its repeat slots, and two frames recorded after await_completion has
      -- returned: the first of these starts where the last delay ended
      v_first := v_first + (5 + 1) + (3 + 1);   -- the slot after the two holds
      v_idx   := num_frames_a + 1;
      await_frame(num_frames_a, v_idx);
      for i in v_first + 1 to v_idx loop
        check_value(frame(frames_a, num_frames_a, i).gap_bits, 0, ERROR, "frame " & to_string(i - v_first) &
                    " after the last slot back to back", C_SCOPE);
        check_value(frame(frames_a, num_frames_a, i).bits = frame(frames_a, num_frames_a, v_first).bits, ERROR,
                    "frame " & to_string(i - v_first) & " after the last slot repeats it", C_SCOPE);
      end loop;
    --============================================================================================================================
    elsif GC_TESTCASE = "error_injection" then
      log(ID_LOG_HDR, "Start the streams on links A and B", C_SCOPE);
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A, C_PATH(0), "start of the stream");
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_B, C_PATH_3_AXES(0), "start of the stream");
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      await_completion(XY2_VVCT, C_CONTROLLER_B, C_AWAIT_TIMEOUT);

      log(ID_LOG_HDR, "Link A: P inverted on Y; set, transmit and set back injects into exactly that slot", C_SCOPE);
      -- the expect skips the slot before the injected one; the injected slot matches, with a parity-error alert
      xy2_scan_head_expect(XY2_VVCT, C_SCAN_HEAD_A, C_PATH(2), "slot with P inverted on Y", max_receptions => 3);
      xy2_scan_head_expect(XY2_VVCT, C_SCAN_HEAD_A, C_PATH(2), "repeat slot after it");
      -- queued behind another slot, so the configuration has been set back long before the command executes
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A, C_PATH(1), "slot before the injected one");
      shared_xy2_vvc_config(C_CONTROLLER_A).bfm_config.error_injection.word(AXIS_Y).invert_parity := true;
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A, C_PATH(2), "P inverted on Y");
      shared_xy2_vvc_config(C_CONTROLLER_A).bfm_config.error_injection := C_XY2_NO_ERROR_INJECTION;
      increment_expected_alerts_and_stop_limit(ERROR, 1);   -- parity error on Y only
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      v_idx := num_frames_a - 1;        -- the injected slot
      await_completion(XY2_VVCT, C_SCAN_HEAD_A, C_AWAIT_TIMEOUT);
      check_alerts("P inverted on Y");
      check_value(frame(frames_a, num_frames_a, v_idx + 1).gap_bits, 0, ERROR, "repeat slot back to back", C_SCOPE);
      check_value(frame(frames_a, num_frames_a, v_idx).bits(AXIS_X), frame(frames_a, num_frames_a, v_idx + 1).bits(AXIS_X),
                  MATCH_EXACT, ERROR, "X as in the repeat slot", C_SCOPE);
      check_value(frame(frames_a, num_frames_a, v_idx).bits(AXIS_Y)(C_MAX_RECORDED_BITS - 1 downto 1),
                  frame(frames_a, num_frames_a, v_idx + 1).bits(AXIS_Y)(C_MAX_RECORDED_BITS - 1 downto 1),
                  MATCH_EXACT, ERROR, "Y: bits 19..1 as in the repeat slot", C_SCOPE);
      check_value(frame(frames_a, num_frames_a, v_idx).bits(AXIS_Y)(0) /= frame(frames_a, num_frames_a, v_idx + 1).bits(AXIS_Y)(0),
                  ERROR, "Y: P inverted, and correct in the repeat slot", C_SCOPE);

      log(ID_LOG_HDR, "Link A: type bits 010 on X; repeat slots stay correct while the setting is kept", C_SCOPE);
      -- the injected slot is an undefined type and does not match; the repeat slot after it does
      xy2_scan_head_expect(XY2_VVCT, C_SCAN_HEAD_A, C_SLOT_A, "repeat slot after the injected one", max_receptions => 3);
      shared_xy2_vvc_config(C_CONTROLLER_A).bfm_config.error_injection.word(AXIS_X).replace_type_bits := true;
      shared_xy2_vvc_config(C_CONTROLLER_A).bfm_config.error_injection.word(AXIS_X).type_bits         := "010";
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A, C_SLOT_A, "type bits 010 on X");
      increment_expected_alerts_and_stop_limit(ERROR, 1);   -- undefined type on X
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      v_idx := num_frames_a - 1;
      await_completion(XY2_VVCT, C_SCAN_HEAD_A, C_AWAIT_TIMEOUT);
      check_alerts("type bits on X");
      -- three repeat slots with the setting still in the configuration
      await_frame(num_frames_a, v_idx + 3);
      shared_xy2_vvc_config(C_CONTROLLER_A).bfm_config.error_injection := C_XY2_NO_ERROR_INJECTION;
      check_value(frame(frames_a, num_frames_a, v_idx).bits(AXIS_X)(19 downto 17), std_ulogic_vector'("010"), MATCH_EXACT, ERROR,
                  "X: type bits 010", C_SCOPE);
      -- 001 replaced by 010 keeps the number of ones, so P is unchanged too
      check_value(frame(frames_a, num_frames_a, v_idx).bits(AXIS_X)(16 downto 0),
                  frame(frames_a, num_frames_a, v_idx + 1).bits(AXIS_X)(16 downto 0),
                  MATCH_EXACT, ERROR, "X: bits 16..0 as in the repeat slot", C_SCOPE);
      check_value(frame(frames_a, num_frames_a, v_idx).bits(AXIS_Y), frame(frames_a, num_frames_a, v_idx + 1).bits(AXIS_Y),
                  MATCH_EXACT, ERROR, "Y as in the repeat slot", C_SCOPE);
      for i in v_idx + 1 to v_idx + 3 loop
        check_value(frame(frames_a, num_frames_a, i).gap_bits, 0, ERROR, "repeat slot " & to_string(i - v_idx) &
                    " back to back", C_SCOPE);
        check_value(frame(frames_a, num_frames_a, i).bits(AXIS_X)(19 downto 17), std_ulogic_vector'("001"), MATCH_EXACT, ERROR,
                    "repeat slot " & to_string(i - v_idx) & ": X with the type bits of a 16-bit position", C_SCOPE);
        check_value(frame(frames_a, num_frames_a, i).bits = frame(frames_a, num_frames_a, v_idx + 1).bits, ERROR,
                    "repeat slot " & to_string(i - v_idx) & " repeats the words", C_SCOPE);
      end loop;

      log(ID_LOG_HDR, "Link B, 3 axes: SYNC high for 21 bit periods", C_SCOPE);
      -- the injected slot has a framing error and does not match; the repeat slot after it does
      xy2_scan_head_expect(XY2_VVCT, C_SCAN_HEAD_B, C_PATH_3_AXES(1), "repeat slot after the injected one", max_receptions => 3);
      shared_xy2_vvc_config(C_CONTROLLER_B).bfm_config.error_injection.sync_high_bit_periods := 21;
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_B, C_PATH_3_AXES(1), "SYNC high for 21 bit periods");
      shared_xy2_vvc_config(C_CONTROLLER_B).bfm_config.error_injection := C_XY2_NO_ERROR_INJECTION;
      increment_expected_alerts_and_stop_limit(ERROR, 1);   -- framing error
      await_completion(XY2_VVCT, C_CONTROLLER_B, C_AWAIT_TIMEOUT);
      v_idx := num_frames_b - 1;
      await_completion(XY2_VVCT, C_SCAN_HEAD_B, C_AWAIT_TIMEOUT);
      check_alerts("SYNC high for 21 bit periods");
      check_value(frame(frames_b, num_frames_b, v_idx).sync_high_bits, 21, ERROR, "SYNC high for 21 bit periods", C_SCOPE);
      check_value(frame(frames_b, num_frames_b, v_idx + 1).gap_bits, 0, ERROR, "repeat slot back to back", C_SCOPE);
      check_value(frame(frames_b, num_frames_b, v_idx + 1).sync_high_bits, C_XY2_SYNC_HIGH_BIT_PERIODS, ERROR,
                  "repeat slot correctly framed", C_SCOPE);
      -- 22 bits: the word from bit 19 down, then two '0' bits
      for axis in t_xy2_axis loop
        check_value(frame(frames_b, num_frames_b, v_idx).bits(axis)(21 downto 2),
                    frame(frames_b, num_frames_b, v_idx + 1).bits(axis)(19 downto 0),
                    MATCH_EXACT, ERROR, to_string(axis) & ": the word of the repeat slot", C_SCOPE);
        check_value(frame(frames_b, num_frames_b, v_idx).bits(axis)(1 downto 0), std_ulogic_vector'("00"), MATCH_EXACT, ERROR,
                    to_string(axis) & ": '0' after bit 0", C_SCOPE);
      end loop;

      log(ID_LOG_HDR, "Transmit to ALL_INSTANCES: TB_ERROR when error injection is set; sent without it", C_SCOPE);
      shared_xy2_vvc_config(C_CONTROLLER_A).bfm_config.error_injection.word(AXIS_X).invert_parity := true;
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1 + C_ALL_INSTANCES_REJECTIONS);
      xy2_controller_transmit(XY2_VVCT, ALL_INSTANCES, C_PATH(3), "multicast with error injection set in controller A");
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      v_idx := num_frames_a - 1;
      await_completion(XY2_VVCT, C_CONTROLLER_B, C_AWAIT_TIMEOUT);
      await_completion(XY2_VVCT, C_CONTROLLER_C, C_AWAIT_TIMEOUT);
      check_alerts("multicast with error injection set");
      -- sent without the inverted P: the repeat slot after it carries the same bits
      await_frame(num_frames_a, v_idx + 1);
      check_value(frame(frames_a, num_frames_a, v_idx).bits = frame(frames_a, num_frames_a, v_idx + 1).bits, ERROR,
                  "multicast sent without error injection", C_SCOPE);
      shared_xy2_vvc_config(C_CONTROLLER_A).bfm_config.error_injection := C_XY2_NO_ERROR_INJECTION;
      increment_expected_alerts_and_stop_limit(TB_ERROR, C_ALL_INSTANCES_REJECTIONS);
      xy2_controller_transmit(XY2_VVCT, ALL_INSTANCES, C_PATH(2), "multicast without error injection");
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      await_completion(XY2_VVCT, C_CONTROLLER_B, C_AWAIT_TIMEOUT);
      await_completion(XY2_VVCT, C_CONTROLLER_C, C_AWAIT_TIMEOUT);
      check_alerts("multicast without error injection");

    --============================================================================================================================
    elsif GC_TESTCASE = "insert_gap" then
      log(ID_LOG_HDR, "Link A: transmit, gap of 5 bit periods, transmit", C_SCOPE);
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A, C_PATH(0), "start of the stream");
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A, C_SLOT_A, "slot before the gap");
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      v_first := num_frames_a - 1;      -- the slot before the gap
      -- issued at the end of that slot, so the gap starts at the next rising SENDCK edge, after its parity bit
      xy2_controller_insert_gap(XY2_VVCT, C_CONTROLLER_A, 5, "five bit periods");
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A, C_PATH(1), "slot after the gap");
      xy2_scan_head_expect(XY2_VVCT, C_SCAN_HEAD_A, C_PATH(1), "slot after the gap");
      increment_expected_alerts_and_stop_limit(ERROR, 1);   -- the scan head's gap check, on by default
      wait until rising_edge(link_a.sendck);
      for i in 1 to 5 loop
        wait until falling_edge(link_a.sendck);
        check_value(link_a.sync, '0', ERROR, "gap bit " & to_string(i) & ": SYNC '0'", C_SCOPE);
        check_value(link_a.channel_x, '0', ERROR, "gap bit " & to_string(i) & ": CHANNEL_X '0'", C_SCOPE);
        check_value(link_a.channel_y, '0', ERROR, "gap bit " & to_string(i) & ": CHANNEL_Y '0'", C_SCOPE);
      end loop;
      wait until falling_edge(link_a.sendck);
      check_value(link_a.sync, '1', ERROR, "SYNC high in the bit after the gap", C_SCOPE);
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      await_completion(XY2_VVCT, C_SCAN_HEAD_A, C_AWAIT_TIMEOUT);
      check_alerts("gap alert");
      check_value(frame(frames_a, num_frames_a, v_first + 1).gap_bits, 5, ERROR, "five gap bits before the next slot", C_SCOPE);
      check_value(frame(frames_a, num_frames_a, v_first + 1).sync_rise_time - frame(frames_a, num_frames_a, v_first).sync_rise_time,
                  C_SLOT_TIME + 5 * C_CLOCK_PERIOD, ERROR, "the slot after the gap starts at a rising SENDCK edge", C_SCOPE);
      await_frame(num_frames_a, v_first + 2);
      check_value(frame(frames_a, num_frames_a, v_first + 2).gap_bits, 0, ERROR, "repeat slot after it back to back", C_SCOPE);

      log(ID_LOG_HDR, "Link A: a gap with no transmit after it continues with repeat slots; NO_ALERT switches the gap check off",
          C_SCOPE);
      shared_xy2_vvc_config(C_SCAN_HEAD_A).bfm_config.gap_severity := NO_ALERT;
      xy2_scan_head_expect(XY2_VVCT, C_SCAN_HEAD_A, C_SLOT_A, "slot before the gap", max_receptions => 3);
      xy2_scan_head_expect(XY2_VVCT, C_SCAN_HEAD_A, C_SLOT_A, "repeat slot after the gap");
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A, C_SLOT_A, "slot before the gap");
      -- three bit periods
      xy2_controller_insert_gap(XY2_VVCT, C_CONTROLLER_A, 3, "gap as the last command");
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      v_first := num_frames_a - 1;      -- the slot before the gap
      await_completion(XY2_VVCT, C_SCAN_HEAD_A, C_AWAIT_TIMEOUT);
      check_alerts("no gap alert with NO_ALERT");
      await_frame(num_frames_a, v_first + 3);
      check_value(frame(frames_a, num_frames_a, v_first + 1).gap_bits, 3, ERROR, "three gap bits", C_SCOPE);
      for i in v_first + 1 to v_first + 3 loop
        check_value(frame(frames_a, num_frames_a, i).bits = frame(frames_a, num_frames_a, v_first).bits, ERROR,
                    "frame " & to_string(i - v_first) & " after the slot repeats it", C_SCOPE);
      end loop;
      for i in v_first + 2 to v_first + 3 loop
        check_value(frame(frames_a, num_frames_a, i).gap_bits, 0, ERROR, "frame " & to_string(i - v_first) &
                    " after the slot back to back", C_SCOPE);
      end loop;
      shared_xy2_vvc_config(C_SCAN_HEAD_A).bfm_config.gap_severity := ERROR;

      log(ID_LOG_HDR, "Insert-gap on a scan head raises TB_ERROR", C_SCOPE);
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      xy2_controller_insert_gap(XY2_VVCT, C_SCAN_HEAD_A, 1, "insert-gap on a scan head");
      await_completion(XY2_VVCT, C_SCAN_HEAD_A, C_AWAIT_TIMEOUT);
      check_alerts("insert-gap on a scan head");

    --============================================================================================================================
    elsif GC_TESTCASE = "status_commands" then
      log(ID_LOG_HDR, "Status lines of the axes in use '0' before the first frame", C_SCOPE);
      wait for C_SLOT_TIME;             -- the clock runs, no frame yet
      check_value(link_a.x_stat, '0', MATCH_EXACT, ERROR, "link A: X_STAT '0'", C_SCOPE);
      check_value(link_a.y_stat, '0', MATCH_EXACT, ERROR, "link A: Y_STAT '0'", C_SCOPE);
      check_value(link_a.z_stat, 'Z', MATCH_EXACT, ERROR, "link A: Z_STAT not driven with 2 axes", C_SCOPE);
      check_value(link_b.z_stat, '0', MATCH_EXACT, ERROR, "link B: Z_STAT '0' with 3 axes", C_SCOPE);

      log(ID_LOG_HDR, "Link A: receive-status before the stream has started raises TB_ERROR", C_SCOPE);
      shared_xy2_vvc_config(C_SCAN_HEAD_A).bfm_config.default_status := C_STATUS_DEFAULT;
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      xy2_controller_receive_status(XY2_VVCT, C_CONTROLLER_A, "no frames yet");
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      check_alerts("receive-status before the stream has started");
      check_value(num_frames_a, 0, ERROR, "nothing sent", C_SCOPE);

      log(ID_LOG_HDR, "Link B, 3 axes: a second transmit-status waits for the frame of the first; timeout and terminate", C_SCOPE);
      -- link B sends no frames yet
      shared_xy2_vvc_config(C_SCAN_HEAD_B).bfm_config.default_status := C_STATUS_3_AXES_DEFAULT;
      shared_xy2_vvc_config(C_SCAN_HEAD_B).bfm_config.timeout        := 10 us;  -- one slot, short for the test
      v_start := now;
      xy2_scan_head_transmit_status(XY2_VVCT, C_SCAN_HEAD_B, C_STATUS_3_AXES, "armed for the first frame");
      await_completion(XY2_VVCT, C_SCAN_HEAD_B, C_AWAIT_TIMEOUT);
      check_value(now, v_start, ERROR, "transmit-status completes at once", C_SCOPE);
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      xy2_scan_head_transmit_status(XY2_VVCT, C_SCAN_HEAD_B, C_STATUS_3_AXES_DEFAULT, "no frame for the first status");
      await_completion(XY2_VVCT, C_SCAN_HEAD_B, C_AWAIT_TIMEOUT);
      check_alerts("timeout of the second transmit-status");
      check_value(now - v_start, 10 us, ERROR, "the second transmit-status ends at the timeout", C_SCOPE);
      v_start := now;
      xy2_scan_head_transmit_status(XY2_VVCT, C_SCAN_HEAD_B, C_STATUS_3_AXES_DEFAULT, "terminated while waiting");
      wait for 2 us;                    -- less than the timeout
      terminate_current_command(XY2_VVCT, C_SCAN_HEAD_B);
      await_completion(XY2_VVCT, C_SCAN_HEAD_B, C_AWAIT_TIMEOUT);
      check_alerts("terminated transmit-status");
      check_value(now - v_start, 2 us, ERROR, "terminate_current_command ends the wait", C_SCOPE);
      shared_xy2_vvc_config(C_SCAN_HEAD_B).bfm_config.timeout := C_XY2_TIMEOUT_DEFAULT;
      -- the first status is still armed and goes out in the first frame; then the default
      xy2_controller_transmit_and_receive_status(XY2_VVCT, C_CONTROLLER_B, C_PATH_3_AXES(0), "first frame");
      v_cmd_idx(0) := get_last_received_cmd_idx(XY2_VVCT, C_CONTROLLER_B);
      xy2_controller_receive_status(XY2_VVCT, C_CONTROLLER_B, "next frame");
      v_cmd_idx(1) := get_last_received_cmd_idx(XY2_VVCT, C_CONTROLLER_B);
      await_completion(XY2_VVCT, C_CONTROLLER_B, C_AWAIT_TIMEOUT);
      fetch_result(XY2_VVCT, C_CONTROLLER_B, v_cmd_idx(0), v_result, "first frame");
      check_words(v_result, C_STATUS_3_AXES, "link B, the armed status in the first frame");
      fetch_result(XY2_VVCT, C_CONTROLLER_B, v_cmd_idx(1), v_result, "next frame");
      check_words(v_result, C_STATUS_3_AXES_DEFAULT, "link B, the default status in the next frame");

      log(ID_LOG_HDR, "Link A: the default status in every frame", C_SCOPE);
      xy2_controller_transmit_and_receive_status(XY2_VVCT, C_CONTROLLER_A, C_PATH(0), "start of the stream");
      v_cmd_idx(0) := get_last_received_cmd_idx(XY2_VVCT, C_CONTROLLER_A);
      xy2_controller_receive_status(XY2_VVCT, C_CONTROLLER_A, "repeat slot");
      v_cmd_idx(1) := get_last_received_cmd_idx(XY2_VVCT, C_CONTROLLER_A);
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      fetch_result(XY2_VVCT, C_CONTROLLER_A, v_cmd_idx(0), v_result, "first slot");
      check_words(v_result, C_STATUS_DEFAULT, "default status of the first slot");
      fetch_result(XY2_VVCT, C_CONTROLLER_A, v_cmd_idx(1), v_result, "repeat slot");
      check_words(v_result, C_STATUS_DEFAULT, "default status of a repeat slot");
      check_alerts("default status");

      log(ID_LOG_HDR, "Link A: two transmit-status go out in consecutive frames; status commands and transmits stay back to back",
          C_SCOPE);
      -- in the middle of a repeat slot, so the next frame is the first queued slot
      await_sync_rise(link_a.sync, "link A");
      wait for 7 * C_CLOCK_PERIOD;
      v_issue := now;
      xy2_scan_head_transmit_status(XY2_VVCT, C_SCAN_HEAD_A, C_STATUS_1, "first status");
      xy2_scan_head_transmit_status(XY2_VVCT, C_SCAN_HEAD_A, C_STATUS_2, "second status");
      -- starts in the frame of the first status, so it receives the frame that carries the second; the status lines
      -- are p_status's alone
      xy2_scan_head_receive(XY2_VVCT, C_SCAN_HEAD_A, "slot with the second status");
      v_cmd_idx(3) := get_last_received_cmd_idx(XY2_VVCT, C_SCAN_HEAD_A);
      xy2_controller_transmit_and_receive_status(XY2_VVCT, C_CONTROLLER_A, C_PATH(1), "slot with the first status");
      v_cmd_idx(0) := get_last_received_cmd_idx(XY2_VVCT, C_CONTROLLER_A);
      xy2_controller_transmit_and_receive_status(XY2_VVCT, C_CONTROLLER_A, C_PATH(2), "slot with the second status");
      v_cmd_idx(1) := get_last_received_cmd_idx(XY2_VVCT, C_CONTROLLER_A);
      xy2_controller_receive_status(XY2_VVCT, C_CONTROLLER_A, "repeat slot with the default status");
      v_cmd_idx(2) := get_last_received_cmd_idx(XY2_VVCT, C_CONTROLLER_A);
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A, C_PATH(3), "transmit after the status commands");
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      await_completion(XY2_VVCT, C_SCAN_HEAD_A, C_AWAIT_TIMEOUT);
      check_alerts("consecutive status commands");
      fetch_result(XY2_VVCT, C_CONTROLLER_A, v_cmd_idx(0), v_result, "first status");
      check_words(v_result, C_STATUS_1, "the first status in the first queued slot");
      fetch_result(XY2_VVCT, C_CONTROLLER_A, v_cmd_idx(1), v_result, "second status");
      check_words(v_result, C_STATUS_2, "the second status in the next slot");
      fetch_result(XY2_VVCT, C_CONTROLLER_A, v_cmd_idx(2), v_result, "default status");
      check_words(v_result, C_STATUS_DEFAULT, "the default status again after them");
      fetch_result(XY2_VVCT, C_SCAN_HEAD_A, v_cmd_idx(3), v_result, "receive during the second status");
      check_words(v_result, C_PATH(2), "the scan head receives the slot with the second status");
      -- the three status slots and the transmit, then a repeat slot
      await_frame_from(frames_a, num_frames_a, v_issue, v_first);
      await_frame(num_frames_a, v_first + 4);
      check_value(frame(frames_a, num_frames_a, v_first).sync_rise_time - v_issue < C_SLOT_TIME, ERROR,
                  "the first queued slot starts within one slot", C_SCOPE);
      for i in 1 to 4 loop
        check_value(frame(frames_a, num_frames_a, v_first + i).gap_bits, 0, ERROR, "frame " & to_string(i) & " back to back",
                    C_SCOPE);
        check_value(frame(frames_a, num_frames_a, v_first + i).sync_rise_time - frame(frames_a, num_frames_a, v_first).sync_rise_time,
                    i * C_SLOT_TIME, ERROR, "frame " & to_string(i) & " one slot time after the one before", C_SCOPE);
      end loop;
      -- the repeat slot of receive-status carries the second slot's words, the transmit after it other words
      check_value(frame(frames_a, num_frames_a, v_first + 2).bits = frame(frames_a, num_frames_a, v_first + 1).bits, ERROR,
                  "receive-status sends a repeat slot", C_SCOPE);
      check_value(frame(frames_a, num_frames_a, v_first + 3).bits /= frame(frames_a, num_frames_a, v_first + 2).bits, ERROR,
                  "the transmit follows the receive-status directly", C_SCOPE);

      log(ID_LOG_HDR, "Link A: a delay after a status command holds the positions with repeat slots, without a gap", C_SCOPE);
      v_issue := now;
      xy2_controller_transmit_and_receive_status(XY2_VVCT, C_CONTROLLER_A, C_PATH(0), "status command before a delay");
      -- starts at the slot boundary where the status command completes, ends half a bit period before the third
      -- boundary after it
      insert_delay(XY2_VVCT, C_CONTROLLER_A, 3 * C_SLOT_TIME - C_CLOCK_PERIOD / 2, "three slots");
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_A, C_PATH(1), "after the delay");
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      await_frame_from(frames_a, num_frames_a, v_issue, v_first);
      check_repeats(v_first, 3, "delay after a status command");
      check_alerts("delay after a status command");

      log(ID_LOG_HDR, "Link A: a changed default status from the next frame on", C_SCOPE);
      shared_xy2_vvc_config(C_SCAN_HEAD_A).bfm_config.default_status := C_STATUS_CHANGED;
      xy2_controller_receive_status(XY2_VVCT, C_CONTROLLER_A, "changed default status");
      v_cmd_idx(0) := get_last_received_cmd_idx(XY2_VVCT, C_CONTROLLER_A);
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      fetch_result(XY2_VVCT, C_CONTROLLER_A, v_cmd_idx(0), v_result, "changed default status");
      check_words(v_result, C_STATUS_CHANGED, "the changed default status");

      log(ID_LOG_HDR, "Link A: an invalid default status raises TB_ERROR once until it changes", C_SCOPE);
      shared_xy2_vvc_config(C_SCAN_HEAD_A).bfm_config.default_status(AXIS_Y) := xy2_position_16(x"0001");
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      wait for 3 * C_SLOT_TIME;
      check_alerts("invalid default status, reported once");
      shared_xy2_vvc_config(C_SCAN_HEAD_A).bfm_config.default_status(AXIS_X) := xy2_command(code => x"01", param => x"02");
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      wait for 3 * C_SLOT_TIME;
      check_alerts("another invalid default status");
      shared_xy2_vvc_config(C_SCAN_HEAD_A).bfm_config.default_status := C_STATUS_DEFAULT;
      xy2_controller_receive_status(XY2_VVCT, C_CONTROLLER_A, "valid default status again");
      v_cmd_idx(0) := get_last_received_cmd_idx(XY2_VVCT, C_CONTROLLER_A);
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      fetch_result(XY2_VVCT, C_CONTROLLER_A, v_cmd_idx(0), v_result, "valid default status again");
      check_words(v_result, C_STATUS_DEFAULT, "the valid default status again");

      log(ID_LOG_HDR, "Invalid status commands raise TB_ERROR", C_SCOPE);
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      xy2_scan_head_transmit_status(XY2_VVCT, C_SCAN_HEAD_A, xy2_axis_words(xy2_raw(x"00000"), xy2_position_16(x"0001")),
                                    "position word on Y");
      await_completion(XY2_VVCT, C_SCAN_HEAD_A, C_AWAIT_TIMEOUT);
      check_alerts("transmit-status with a word other than RAW");
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      xy2_scan_head_transmit_status(XY2_VVCT, C_CONTROLLER_A, C_STATUS_1, "transmit-status on a controller");
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      check_alerts("transmit-status on a controller");
      increment_expected_alerts_and_stop_limit(TB_ERROR, 2);
      xy2_controller_transmit_and_receive_status(XY2_VVCT, C_SCAN_HEAD_A, C_PATH(0), "transmit-and-receive-status on a scan head");
      xy2_controller_receive_status(XY2_VVCT, C_SCAN_HEAD_A, "receive-status on a scan head");
      await_completion(XY2_VVCT, C_SCAN_HEAD_A, C_AWAIT_TIMEOUT);
      check_alerts("controller status commands on a scan head");
      -- the stream continues back to back after the rejected command
      v_idx := num_frames_a;
      shared_xy2_vvc_config(C_CONTROLLER_A).bfm_config.error_injection.sync_high_bit_periods := 18;
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      xy2_controller_transmit_and_receive_status(XY2_VVCT, C_CONTROLLER_A, C_PATH(0), "with an injected SYNC length");
      shared_xy2_vvc_config(C_CONTROLLER_A).bfm_config.error_injection := C_XY2_NO_ERROR_INJECTION;
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      check_alerts("transmit-and-receive-status with an injected SYNC length");
      await_frame(num_frames_a, v_idx + 2);
      for i in v_idx + 1 to v_idx + 2 loop
        check_value(frame(frames_a, num_frames_a, i).gap_bits, 0, ERROR, "repeat slots continue back to back", C_SCOPE);
        check_value(frame(frames_a, num_frames_a, i).sync_high_bits, C_XY2_SYNC_HIGH_BIT_PERIODS, ERROR,
                    "nothing sent with the injected SYNC length", C_SCOPE);
      end loop;

    --============================================================================================================================
    elsif GC_TESTCASE = "status_disabled" then
      log(ID_LOG_HDR, "Link C: status commands raise TB_ERROR; the status lines stay undriven", C_SCOPE);
      xy2_scan_head_expect(XY2_VVCT, C_SCAN_HEAD_C, C_PATH(0), "first slot");
      xy2_controller_transmit(XY2_VVCT, C_CONTROLLER_C, C_PATH(0), "start of the stream");
      await_completion(XY2_VVCT, C_SCAN_HEAD_C, C_AWAIT_TIMEOUT);
      increment_expected_alerts_and_stop_limit(TB_ERROR, 3);
      xy2_controller_transmit_and_receive_status(XY2_VVCT, C_CONTROLLER_C, C_PATH(1), "transmit-and-receive-status");
      xy2_controller_receive_status(XY2_VVCT, C_CONTROLLER_C, "receive-status");
      xy2_scan_head_transmit_status(XY2_VVCT, C_SCAN_HEAD_C, C_STATUS_1, "transmit-status");
      await_completion(XY2_VVCT, C_CONTROLLER_C, C_AWAIT_TIMEOUT);
      await_completion(XY2_VVCT, C_SCAN_HEAD_C, C_AWAIT_TIMEOUT);
      check_alerts("status commands with status disabled");
      -- nothing was sent: the scan head still receives repeat slots of the first slot
      xy2_scan_head_expect(XY2_VVCT, C_SCAN_HEAD_C, C_PATH(0), "repeat slot");
      await_completion(XY2_VVCT, C_SCAN_HEAD_C, C_AWAIT_TIMEOUT);
      for i in 1 to 3 loop
        wait until falling_edge(link_c.sendck);
        check_value(link_c.x_stat, 'Z', MATCH_EXACT, ERROR, "link C: X_STAT not driven", C_SCOPE);
        check_value(link_c.y_stat, 'Z', MATCH_EXACT, ERROR, "link C: Y_STAT not driven", C_SCOPE);
        check_value(link_c.z_stat, 'Z', MATCH_EXACT, ERROR, "link C: Z_STAT not driven", C_SCOPE);
      end loop;
      check_alerts("link C");

      log(ID_LOG_HDR, "Link A: the passive scan head 3 receives the same slots as scan head 2 and drives nothing", C_SCOPE);
      -- status with ones and zeros: a second driver on a status line would turn bits into 'X'
      shared_xy2_vvc_config(C_SCAN_HEAD_A).bfm_config.default_status := C_STATUS_DEFAULT;
      check_value(link_a.z_stat, 'Z', MATCH_EXACT, ERROR, "link A: Z_STAT not driven with 2 axes", C_SCOPE);
      xy2_scan_head_receive(XY2_VVCT, C_SCAN_HEAD_A, "scan head 2");
      v_cmd_idx(0) := get_last_received_cmd_idx(XY2_VVCT, C_SCAN_HEAD_A);
      xy2_scan_head_receive(XY2_VVCT, C_OBSERVER_A, "passive scan head 3");
      v_cmd_idx(1) := get_last_received_cmd_idx(XY2_VVCT, C_OBSERVER_A);
      xy2_controller_transmit_and_receive_status(XY2_VVCT, C_CONTROLLER_A, C_PATH(1), "slot for both scan heads");
      v_cmd_idx(2) := get_last_received_cmd_idx(XY2_VVCT, C_CONTROLLER_A);
      await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
      await_completion(XY2_VVCT, C_SCAN_HEAD_A, C_AWAIT_TIMEOUT);
      await_completion(XY2_VVCT, C_OBSERVER_A, C_AWAIT_TIMEOUT);
      fetch_result(XY2_VVCT, C_SCAN_HEAD_A, v_cmd_idx(0), v_result, "scan head 2");
      check_words(v_result, C_PATH(1), "scan head 2");
      fetch_result(XY2_VVCT, C_OBSERVER_A, v_cmd_idx(1), v_result, "passive scan head 3");
      check_words(v_result, C_PATH(1), "passive scan head 3");
      fetch_result(XY2_VVCT, C_CONTROLLER_A, v_cmd_idx(2), v_result, "status");
      check_words(v_result, C_STATUS_DEFAULT, "status of scan head 2 only");
      check_alerts("link A");

    --============================================================================================================================
    elsif GC_TESTCASE = "clock_reconfiguration" then
      for rate in 1 to 2 loop
        if rate = 1 then
          -- set during initialization, before the first rising SENDCK edge
          v_period := 250 ns;
        else
          v_period := 100 ns;
        end if;
        log(ID_LOG_HDR, "Link A at " & to_string(v_period, ns), C_SCOPE);
        shared_xy2_vvc_config(C_CONTROLLER_A).bfm_config.clock_period    := v_period;
        shared_xy2_vvc_config(C_CONTROLLER_A).bfm_config.clock_high_time := v_period / 2;
        shared_xy2_vvc_config(C_SCAN_HEAD_A).bfm_config.clock_period     := v_period;
        -- the data changes on the rising edge, half a period after the sampling edge
        shared_xy2_vvc_config(C_SCAN_HEAD_A).bfm_config.hold_time        :=
          minimum(C_XY2_BFM_CONFIG_DEFAULT.hold_time, v_period / 2);
        shared_xy2_vvc_config(C_SCAN_HEAD_A).bfm_config.default_status   := C_STATUS_DEFAULT;
        -- let the clock and the stream run at the new period before the scan head measures it; then start in the
        -- middle of a slot, so the first queued slot is the next frame
        wait until rising_edge(link_a.sendck);
        wait for 2 * C_SLOT_TIME;
        if rate > 1 then
          await_sync_rise(link_a.sync, "link A");
          wait for 7 * v_period;
        end if;
        v_issue := now;
        -- the status before the expects: they occupy the scan head's queue until their slots have been received
        xy2_scan_head_transmit_status(XY2_VVCT, C_SCAN_HEAD_A, C_STATUS_1, "status of the first slot");
        xy2_scan_head_expect(XY2_VVCT, C_SCAN_HEAD_A, C_PATH(1), "first slot", max_receptions => 3);
        xy2_scan_head_expect(XY2_VVCT, C_SCAN_HEAD_A, C_PATH(2), "second slot");
        xy2_controller_transmit_and_receive_status(XY2_VVCT, C_CONTROLLER_A, C_PATH(1), "first slot");
        v_cmd_idx(0) := get_last_received_cmd_idx(XY2_VVCT, C_CONTROLLER_A);
        xy2_controller_transmit_and_receive_status(XY2_VVCT, C_CONTROLLER_A, C_PATH(2), "second slot");
        v_cmd_idx(1) := get_last_received_cmd_idx(XY2_VVCT, C_CONTROLLER_A);
        await_completion(XY2_VVCT, C_CONTROLLER_A, C_AWAIT_TIMEOUT);
        await_completion(XY2_VVCT, C_SCAN_HEAD_A, C_AWAIT_TIMEOUT);
        check_alerts("link A at " & to_string(v_period, ns));
        fetch_result(XY2_VVCT, C_CONTROLLER_A, v_cmd_idx(0), v_result, "first slot");
        check_words(v_result, C_STATUS_1, "status of the first slot at " & to_string(v_period, ns));
        fetch_result(XY2_VVCT, C_CONTROLLER_A, v_cmd_idx(1), v_result, "second slot");
        check_words(v_result, C_STATUS_DEFAULT, "status of the second slot at " & to_string(v_period, ns));
        await_frame_from(frames_a, num_frames_a, v_issue, v_first);
        await_frame(num_frames_a, v_first + 1);
        check_value(frame(frames_a, num_frames_a, v_first + 1).sync_rise_time - frame(frames_a, num_frames_a, v_first).sync_rise_time,
                    C_XY2_WORD_LENGTH * v_period, ERROR, "one slot time at " & to_string(v_period, ns), C_SCOPE);
      end loop;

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
