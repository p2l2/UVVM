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

-- Include Verification IPs
library p2l2_vip_xy2;
use p2l2_vip_xy2.xy2_bfm_pkg.all;

--hdlregression:tb
-- Test case entity
-- BFM TB without VVCs: p_controller calls the controller BFM procedures, p_scan_head the scan-head ones, both on
-- one interface signal. p_sendck drives SENDCK as set by p_controller. p_recorder only collects what is on the lines,
-- so the tests can compare the bits with patterns written out by hand instead of trusting the VIP's own decoder.
-- The two role processes are synchronised with await_barrier, one barrier per step.
entity xy2_bfm_tb is
  generic(
    GC_TESTCASE : string := "UVVM"
  );
end entity;

-- Test case architecture
architecture func of xy2_bfm_tb is

  constant C_SCOPE : string := C_TB_SCOPE_DEFAULT;

  constant C_BARRIER_TIMEOUT : time := 10 ms;

  constant C_CLOCK_PERIOD    : time    := C_XY2_CLOCK_PERIOD_DEFAULT;
  constant C_BITS_PER_SLOT   : positive := C_XY2_WORD_LENGTH;
  constant C_WORD_LINE_BITS  : natural  := C_XY2_WORD_LENGTH;
  -- Longest wait for the recorder to store a frame that has ended
  constant C_FRAME_WAIT      : time     := C_BITS_PER_SLOT * C_CLOCK_PERIOD;

  subtype t_line_bits is std_ulogic_vector(C_WORD_LINE_BITS - 1 downto 0);
  type t_line_patterns is array (t_xy2_axis) of t_line_bits;
  type t_words_array is array (natural range <>) of t_xy2_axis_words;
  type t_line_patterns_array is array (natural range <>) of t_line_patterns;

  constant C_UNUSED : t_line_bits := (others => '-'); -- axis not in use, not compared

  -------------------------------------------------------------------------------------------------------------------
  -- Words and their line bits (bit 19 first), written out by hand: type bits, data, parity bit.
  -- Even parity for 16-bit positions and commands, odd for 18-bit positions.
  -------------------------------------------------------------------------------------------------------------------
  -- 2 axes, boundary values of every type
  constant C_WORD_TYPES_2_AXES : t_words_array(0 to 3) := (
    xy2_axis_words(xy2_position_16(x"0000"), xy2_position_16(x"FFFF")),
    xy2_axis_words(xy2_position_18("00" & x"0000"), xy2_position_18("11" & x"FFFF")),
    xy2_axis_words(xy2_command(code => x"00", param => x"00"), xy2_command(code => x"FF", param => x"FF")),
    -- an 18-bit position with D17 = D16 = 1 and a command: the same first 19 bits, only the parity differs
    xy2_axis_words(xy2_position_18("11" & x"0000"), xy2_command(code => x"00", param => x"00"))
  );
  constant C_WORD_TYPES_2_AXES_BITS : t_line_patterns_array(0 to 3) := (
    (b"001_0000000000000000_1", b"001_1111111111111111_1", C_UNUSED),
    (b"1_000000000000000000_0", b"1_111111111111111111_0", C_UNUSED),
    (b"111_00000000_00000000_1", b"111_11111111_11111111_1", C_UNUSED),
    (b"1_110000000000000000_0", b"111_00000000_00000000_1", C_UNUSED)
  );

  -- 3 axes, one type per axis
  constant C_WORD_TYPES_3_AXES : t_xy2_axis_words :=
    xy2_axis_words(xy2_position_16(x"8000"), xy2_command(code => x"12", param => x"34"), xy2_position_18("10" & x"AAAA"));
  constant C_WORD_TYPES_3_AXES_BITS : t_line_patterns :=
    (b"001_1000000000000000_0", b"111_00010010_00110100_0", b"1_101010101010101010_1");

  -- Raw words: one forming a valid 16-bit position, and the undefined type bits 000, 010, 011
  constant C_RAW_POSITION_16_BITS : t_line_bits := b"001_1000000000000000_0";
  constant C_RAW_WORDS : t_words_array(0 to 1) := (
    xy2_axis_words(xy2_raw(C_RAW_POSITION_16_BITS), xy2_raw(b"000_1010101010101010_1")),
    xy2_axis_words(xy2_raw(b"010_0000000011111111_0"), xy2_raw(b"011_1111111100000000_1"))
  );
  -- What the scan head returns for C_RAW_WORDS
  constant C_RAW_WORDS_RECEIVED : t_words_array(0 to 1) := (
    xy2_axis_words(xy2_position_16(x"8000"), xy2_raw(b"000_1010101010101010_1")),
    C_RAW_WORDS(1)
  );

  -------------------------------------------------------------------------------------------------------------------
  -- Signals
  -------------------------------------------------------------------------------------------------------------------
  signal xy2_if         : t_xy2_if  := init_xy2_if_signals(VOID);
  signal terminate_loop : std_logic := '0';

  -- SENDCK, set by p_controller
  signal clock_enable    : boolean := false;
  signal clock_period    : time    := C_CLOCK_PERIOD;
  signal clock_high_time : time    := C_CLOCK_PERIOD / 2;

  -- Frames seen on the lines, from the rising SYNC edge to the sample with SYNC low after it
  constant C_MAX_FRAMES        : positive := 16; -- more than any test case sends
  constant C_MAX_RECORDED_BITS : positive := 32; -- longer than any frame the tests send
  type t_recorded_bits is array (t_xy2_axis) of std_ulogic_vector(C_MAX_RECORDED_BITS - 1 downto 0);
  type t_frame is record
    sync_rise_time : time;             -- rising SYNC edge
    sync_high_bits : natural;          -- samples with SYNC high
    gap_bits       : natural;          -- samples with SYNC low between the end of the previous frame and this one
    num_bits       : natural;          -- samples in the frame
    bits           : t_recorded_bits;  -- per axis channel, the last sample rightmost
  end record;
  type t_frame_array is array (natural range <>) of t_frame;

  signal frames     : t_frame_array(0 to C_MAX_FRAMES - 1);
  signal num_frames : natural := 0;

begin

  --------------------------------------------------------------------------------------------------------------------------------
  -- PROCESS: p_sendck
  -- SENDCK with clock_period and clock_high_time, while clock_enable
  --------------------------------------------------------------------------------------------------------------------------------
  p_sendck : process is
  begin
    xy2_if.sendck <= '0';
    loop
      if not clock_enable then
        wait until clock_enable;
      end if;
      wait for clock_period - clock_high_time;
      xy2_if.sendck <= '1';
      wait for clock_high_time;
      xy2_if.sendck <= '0';
    end loop;
  end process p_sendck;

  --------------------------------------------------------------------------------------------------------------------------------
  -- PROCESS: p_recorder
  -- Samples SYNC and the channels on each falling SENDCK edge and stores each frame. Decodes nothing.
  --------------------------------------------------------------------------------------------------------------------------------
  p_recorder : process is
    variable v_frame    : t_frame;
    variable v_in_frame : boolean := false;
    variable v_low_bits : natural := 0;
    variable v_count    : natural := 0;

    procedure append_sample is
    begin
      v_frame.bits(AXIS_X) := v_frame.bits(AXIS_X)(C_MAX_RECORDED_BITS - 2 downto 0) & xy2_if.channel_x;
      v_frame.bits(AXIS_Y) := v_frame.bits(AXIS_Y)(C_MAX_RECORDED_BITS - 2 downto 0) & xy2_if.channel_y;
      v_frame.bits(AXIS_Z) := v_frame.bits(AXIS_Z)(C_MAX_RECORDED_BITS - 2 downto 0) & xy2_if.channel_z;
      v_frame.num_bits     := v_frame.num_bits + 1;
    end procedure append_sample;
  begin
    wait until falling_edge(xy2_if.sendck);
    if xy2_if.sync = '1' then
      if not v_in_frame then
        v_in_frame := true;
        v_frame    := (sync_rise_time => now - xy2_if.sync'last_event,
                       sync_high_bits => 0,
                       gap_bits       => v_low_bits,
                       num_bits       => 0,
                       bits           => (others => (others => '0')));
      end if;
      v_frame.sync_high_bits := v_frame.sync_high_bits + 1;
      append_sample;
    elsif v_in_frame then
      append_sample;
      check_value(v_count < C_MAX_FRAMES, TB_FAILURE, "Recorder: more frames than C_MAX_FRAMES", C_SCOPE, ID_NEVER);
      frames(v_count) <= v_frame;
      v_count         := v_count + 1;
      num_frames      <= v_count;
      v_in_frame      := false;
      v_low_bits      := 0;
    else
      v_low_bits := v_low_bits + 1;
    end if;
  end process p_recorder;

  --------------------------------------------------------------------------------------------------------------------------------
  -- PROCESS: p_controller
  -- The controller: controller BFM procedures. Runs the test case, checks the recorded lines and reports the result.
  --------------------------------------------------------------------------------------------------------------------------------
  p_controller : process is
    variable v_config : t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT;
    variable v_frames : natural;
    variable v_word   : t_xy2_word;

    -- The wait lets the '1' that await_barrier assigns on leaving reach the signal first. Without it, two barriers in
    -- one time step leave global_barrier at '0': no event, both processes would wait for the timeout.
    procedure barrier(constant msg : in string) is
    begin
      wait for 0 ns;
      await_barrier(global_barrier, C_BARRIER_TIMEOUT, msg, ERROR, C_SCOPE);
    end procedure barrier;

    -- Every alert so far was expected: the counters match after each step, not only at the end
    procedure check_alerts(constant msg : in string) is
      type t_alert_level_array is array (natural range <>) of t_alert_level;
      constant C_LEVELS : t_alert_level_array := (NOTE, TB_NOTE, WARNING, TB_WARNING, ERROR, TB_ERROR, FAILURE, TB_FAILURE);
    begin
      for i in C_LEVELS'range loop
        check_value(get_alert_counter(C_LEVELS(i), REGARD), get_alert_counter(C_LEVELS(i), EXPECT), ERROR,
                    msg & ": " & to_upper(t_alert_level'image(C_LEVELS(i))) & " alerts as expected", C_SCOPE, ID_NEVER);
      end loop;
    end procedure check_alerts;

    -- Waits until the recorder has stored at least num frames
    procedure await_frames(constant num : in natural) is
    begin
      if num_frames < num then
        wait until num_frames >= num for C_FRAME_WAIT;
      end if;
      check_value(num_frames >= num, ERROR, "Recorder has " & to_string(num) & " frames", C_SCOPE, ID_NEVER);
    end procedure await_frames;

    -- Recorded frame idx is one correctly framed word slot with the expected line bits on the axes in use
    procedure check_frame(
      constant idx      : in natural;
      constant expected : in t_line_patterns;
      constant msg      : in string
    ) is
    begin
      await_frames(idx + 1);
      check_value(frames(idx).sync_high_bits, C_XY2_SYNC_HIGH_BIT_PERIODS, ERROR, msg & ": SYNC high bits", C_SCOPE, ID_NEVER);
      check_value(frames(idx).num_bits, C_WORD_LINE_BITS, ERROR, msg & ": bits in the frame", C_SCOPE, ID_NEVER);
      for axis in t_xy2_axis loop
        if expected(axis) /= C_UNUSED then
          check_value(frames(idx).bits(axis)(C_WORD_LINE_BITS - 1 downto 0), expected(axis), MATCH_EXACT, ERROR,
                      msg & ": line bits of " & to_string(axis), C_SCOPE, msg_id => ID_NEVER);
        end if;
      end loop;
    end procedure check_frame;

    procedure transmit(constant words : in t_xy2_axis_words; constant msg : in string) is
    begin
      xy2_controller_transmit(words, msg, xy2_if, C_SCOPE, shared_msg_id_panel, v_config);
    end procedure transmit;

  begin
    -- To avoid that log files from different test cases (run in separate
    -- simulations) overwrite each other.
    set_log_file_name(GC_TESTCASE & "_Log.txt");
    set_alert_file_name(GC_TESTCASE & "_Alert.txt");

    disable_log_msg(ID_BLOCKING); -- the barriers
    log(ID_LOG_HDR_LARGE, "Simulating " & GC_TESTCASE, C_SCOPE);

    -- Idle levels of the controller before its first slot. Driven by this process, which also calls the controller
    -- BFM, so the BFM changes them through the same drivers.
    xy2_if.sync      <= '0';
    xy2_if.channel_x <= '0';
    xy2_if.channel_y <= '0';
    xy2_if.channel_z <= '0';
    clock_enable     <= true;

    --============================================================================================================================
    if GC_TESTCASE = "transmit_and_receive_word_types" then
      log(ID_LOG_HDR, "Every word type with boundary values, 2 axes, back to back", C_SCOPE);
      barrier("2 axes");
      for i in C_WORD_TYPES_2_AXES'range loop
        transmit(C_WORD_TYPES_2_AXES(i), "2 axes, slot " & to_string(i));
      end loop;
      for i in C_WORD_TYPES_2_AXES'range loop
        check_frame(i, C_WORD_TYPES_2_AXES_BITS(i), "2 axes, slot " & to_string(i));
      end loop;

      log(ID_LOG_HDR, "One type per axis, 3 axes", C_SCOPE);
      v_config.num_axes := 3;
      barrier("3 axes");
      transmit(C_WORD_TYPES_3_AXES, "3 axes");
      check_frame(C_WORD_TYPES_2_AXES'length, C_WORD_TYPES_3_AXES_BITS, "3 axes");
      barrier("end");
      check_alerts("transmit_and_receive_word_types");

    --============================================================================================================================
    elsif GC_TESTCASE = "back_to_back_transmits" then
      barrier("back to back");
      transmit(C_WORD_TYPES_2_AXES(0), "first slot");
      transmit(C_WORD_TYPES_2_AXES(1), "second slot");
      check_frame(0, C_WORD_TYPES_2_AXES_BITS(0), "first slot");
      check_frame(1, C_WORD_TYPES_2_AXES_BITS(1), "second slot");
      check_value(frames(1).sync_rise_time - frames(0).sync_rise_time, C_BITS_PER_SLOT * C_CLOCK_PERIOD, ERROR,
                  "One slot (20 bit periods) between the rising SYNC edges", C_SCOPE, ID_NEVER);
      check_value(frames(1).gap_bits, 0, ERROR, "SYNC low only for the last bit of the first slot", C_SCOPE, ID_NEVER);
      barrier("end");
      check_alerts("back_to_back_transmits");

    --============================================================================================================================
    elsif GC_TESTCASE = "transmit_raw_words" then
      barrier("raw words");
      for i in C_RAW_WORDS'range loop
        transmit(C_RAW_WORDS(i), "raw slot " & to_string(i));
      end loop;
      -- sent unchanged
      for i in C_RAW_WORDS'range loop
        check_frame(i, (C_RAW_WORDS(i)(AXIS_X).value, C_RAW_WORDS(i)(AXIS_Y).value, C_UNUSED), "raw slot " & to_string(i));
      end loop;
      barrier("end");
      check_alerts("transmit_raw_words");

    --============================================================================================================================
    elsif GC_TESTCASE = "receive_started_mid_word" then
      barrier("receive started mid word");
      transmit(C_WORD_TYPES_2_AXES(0), "slot started before the receive");
      transmit(C_WORD_TYPES_2_AXES(1), "slot received");
      barrier("end");
      check_alerts("receive_started_mid_word");

    --============================================================================================================================
    elsif GC_TESTCASE = "invalid_word_arguments" then
      log(ID_LOG_HDR, "Values longer than their field", C_SCOPE);
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      v_word := xy2_position_16("1" & x"0000");
      check_value(v_word = C_XY2_NO_WORD, ERROR, "17-bit value for a 16-bit position gives NO_WORD", C_SCOPE, ID_NEVER);
      check_alerts("17-bit value for a 16-bit position");
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      v_word := xy2_position_18("100" & x"0000");
      check_alerts("19-bit value for an 18-bit position");
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      v_word := xy2_command(code => "1" & x"00", param => x"00");
      check_alerts("9-bit command code");
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      v_word := xy2_command(code => x"00", param => "1" & x"00");
      check_alerts("9-bit command parameter");

      log(ID_LOG_HDR, "Raw words that are not 20 bits", C_SCOPE);
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      v_word := xy2_raw(b"001_100000000000000_0");
      check_alerts("19-bit raw word");
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      v_word := xy2_raw(b"001_10000000000000000_0");
      check_alerts("21-bit raw word");

      log(ID_LOG_HDR, "Shorter values are zero-extended", C_SCOPE);
      check_value(xy2_position_16(x"F").value, std_logic_vector'(x"0000F"), ERROR, "4-bit value for a 16-bit position", C_SCOPE, msg_id => ID_NEVER);
      check_value(xy2_position_18("11").value, std_logic_vector'(x"00003"), ERROR, "2-bit value for an 18-bit position", C_SCOPE, msg_id => ID_NEVER);
      check_value(xy2_command(code => x"1", param => x"2").value, std_logic_vector'(x"00102"), ERROR, "4-bit command code and parameter", C_SCOPE, msg_id => ID_NEVER);

      log(ID_LOG_HDR, "Words that do not match the axes in use", C_SCOPE);
      v_frames := num_frames;
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      transmit(xy2_axis_words(xy2_position_16(x"0001"), C_XY2_NO_WORD), "NO_WORD on Y with 2 axes");
      check_alerts("NO_WORD on an axis in use");
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      transmit(xy2_axis_words(xy2_position_16(x"0001"), xy2_position_16(x"0002"), xy2_position_16(x"0003")), "Z with 2 axes");
      check_alerts("word on an axis not in use");
      wait for C_FRAME_WAIT;
      check_value(num_frames, v_frames, ERROR, "Nothing sent for invalid words", C_SCOPE, ID_NEVER);

    --============================================================================================================================
    else
      alert(TB_ERROR, "Unsupported test case: " & GC_TESTCASE, C_SCOPE);
    end if;

    -----------------------------------------------------------------------------
    -- Ending the simulation
    -----------------------------------------------------------------------------
    wait for 1000 ns;                   -- to allow some time for completion
    report_alert_counters(FINAL);       -- Report final counters and print conclusion for simulation (Success/Fail)
    log(ID_LOG_HDR, "SIMULATION COMPLETED", C_SCOPE);

    -- Finish the simulation
    std.env.stop;
    wait;                               -- to stop completely
  end process p_controller;

  --------------------------------------------------------------------------------------------------------------------------------
  -- PROCESS: p_scan_head
  -- The scan head: scan-head BFM procedures and checks of what they return
  --------------------------------------------------------------------------------------------------------------------------------
  p_scan_head : process is
    variable v_config   : t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT;
    variable v_received : t_xy2_received_axis_words;

    procedure barrier(constant msg : in string) is
    begin
      wait for 0 ns;
      await_barrier(global_barrier, C_BARRIER_TIMEOUT, msg, ERROR, C_SCOPE);
    end procedure barrier;

    procedure receive(constant msg : in string) is
    begin
      xy2_scan_head_receive(v_received, msg, xy2_if, terminate_loop, C_SCOPE, shared_msg_id_panel, v_config);
    end procedure receive;

    -- The received words equal the expected ones on the axes in use, without parity error; unused axes are NO_WORD
    procedure check_received(
      constant expected : in t_xy2_axis_words;
      constant msg      : in string
    ) is
    begin
      for axis in t_xy2_axis loop
        check_value(v_received(axis).word = expected(axis), ERROR, msg & ", axis " & to_string(axis) & ": expected " &
                    to_string(expected(axis)) & ", received " & to_string(v_received(axis).word), C_SCOPE, ID_NEVER);
        check_value(not v_received(axis).parity_error, ERROR, msg & ", axis " & to_string(axis) & ": no parity error",
                    C_SCOPE, ID_NEVER);
      end loop;
    end procedure check_received;

  begin
    --============================================================================================================================
    if GC_TESTCASE = "transmit_and_receive_word_types" then
      barrier("2 axes");
      for i in C_WORD_TYPES_2_AXES'range loop
        receive("2 axes, slot " & to_string(i));
        check_received(C_WORD_TYPES_2_AXES(i), "2 axes, slot " & to_string(i));
      end loop;
      v_config.num_axes := 3;
      barrier("3 axes");
      receive("3 axes");
      check_received(C_WORD_TYPES_3_AXES, "3 axes");
      barrier("end");

    --============================================================================================================================
    elsif GC_TESTCASE = "back_to_back_transmits" then
      barrier("back to back");
      receive("first slot");
      check_received(C_WORD_TYPES_2_AXES(0), "first slot");
      receive("second slot");
      check_received(C_WORD_TYPES_2_AXES(1), "second slot");
      barrier("end");

    --============================================================================================================================
    elsif GC_TESTCASE = "transmit_raw_words" then
      barrier("raw words");
      for i in C_RAW_WORDS'range loop
        receive("raw slot " & to_string(i));
        check_received(C_RAW_WORDS_RECEIVED(i), "raw slot " & to_string(i));
        for axis in AXIS_X to AXIS_Y loop
          check_value(v_received(axis).line_bits, C_RAW_WORDS(i)(axis).value, MATCH_EXACT, ERROR,
                      "raw slot " & to_string(i) & ", axis " & to_string(axis) & ": line bits as sent", C_SCOPE, msg_id => ID_NEVER);
        end loop;
      end loop;
      barrier("end");

    --============================================================================================================================
    elsif GC_TESTCASE = "receive_started_mid_word" then
      barrier("receive started mid word");
      -- The first slot starts within one bit period; five bit periods later it is under way
      wait for 5 * C_CLOCK_PERIOD;
      receive("started inside the first slot");
      check_received(C_WORD_TYPES_2_AXES(1), "started inside the first slot: the second slot");
      barrier("end");

    end if;
    wait;                               -- to stop completely
  end process p_scan_head;

end architecture func;
