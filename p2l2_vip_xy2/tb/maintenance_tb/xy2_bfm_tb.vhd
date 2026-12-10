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
  constant C_BITS_PER_FRAME   : positive := C_XY2_WORD_LENGTH;
  constant C_FRAME_TIME       : time     := C_BITS_PER_FRAME * C_CLOCK_PERIOD;
  constant C_WORD_LINE_BITS  : natural  := C_XY2_WORD_LENGTH;
  -- Longest wait for the recorder to store a frame that has ended
  constant C_FRAME_WAIT      : time     := C_BITS_PER_FRAME * C_CLOCK_PERIOD;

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
  constant C_WORD_TYPES_3_AXES : t_xy2_axis_words := xy2_axis_words(xy2_position_16(x"8000"),
                                                                    xy2_command(code => x"12", param => x"34"),
                                                                    xy2_position_18("10" & x"AAAA"));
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

  -- Expect, receive timeout and error injection: two 16-bit positions and their line bits
  constant C_FRAME_A      : t_xy2_axis_words := xy2_axis_words(xy2_position_16(x"1234"), xy2_position_16(x"5678"));
  constant C_FRAME_A_BITS : t_line_patterns  := (b"001_0001001000110100_0", b"001_0101011001111000_1", C_UNUSED);
  constant C_FRAME_B      : t_xy2_axis_words := xy2_axis_words(xy2_position_16(x"0001"), xy2_position_16(x"0002"));
  constant C_FRAME_C      : t_xy2_axis_words := xy2_axis_words(xy2_position_16(x"0003"), xy2_position_16(x"0004"));

  constant C_TIMEOUT         : time := 50 us; -- receive timeout in receive_timeout, five frames
  constant C_EXPECT_TIMEOUT  : time := 20 us; -- expect's own timeout, shorter than C_TIMEOUT
  -- setup/hold limits of the default config, and the step just inside or outside a limit in setup_hold_check
  constant C_SETUP_TIME      : time := C_XY2_BFM_CONFIG_DEFAULT.setup_time;
  constant C_HOLD_TIME       : time := C_XY2_BFM_CONFIG_DEFAULT.hold_time;
  constant C_LIMIT_STEP      : time := 1 ns;
  -- SENDCK starts this late in clock_period_check, as from a DUT that leaves reset; longer than one period
  constant C_LATE_CLOCK_START : time := 10 * C_CLOCK_PERIOD;

  constant C_NO_WORD_ERROR : t_xy2_word_error := C_XY2_NO_ERROR_INJECTION.word(AXIS_X);

  -- Status words, written out by hand in the three layouts scan heads use: 16-bit "01", D15..D0, "00"; 16-bit
  -- downward compatible "11", D15..D0, "00"; 18-bit "1", D17..D0, "0"
  constant C_STATUS_A : t_xy2_axis_words := xy2_axis_words(xy2_raw(b"01_1100101000110101_00"), xy2_raw(b"1_101100111000101101_0"));
  constant C_STATUS_B : t_xy2_axis_words := xy2_axis_words(xy2_raw(b"11_0000111100001111_00"), xy2_raw(b"01_1111000011110000_00"));
  constant C_STATUS_3_AXES : t_xy2_axis_words := xy2_axis_words(xy2_raw(b"01_0000000000000001_00"),
                                                                xy2_raw(b"11_1000000000000000_00"),
                                                                xy2_raw(b"1_111111111111111111_0"));

  -- Clock periods of clock_rates: 2, 4 and 10 MHz
  type t_time_array is array (natural range <>) of time;
  constant C_CLOCK_RATES : t_time_array := (500 ns, 250 ns, 100 ns);

  function invert_parity_on(constant axis : t_xy2_axis) return t_xy2_error_injection is
    variable v_errors : t_xy2_error_injection := C_XY2_NO_ERROR_INJECTION;
  begin
    v_errors.word(axis).invert_parity := true;
    return v_errors;
  end function invert_parity_on;

  function type_bits_on(
    constant axis          : t_xy2_axis;
    constant type_bits     : std_ulogic_vector(2 downto 0);
    constant invert_parity : boolean := false
  ) return t_xy2_error_injection is
    variable v_errors : t_xy2_error_injection := C_XY2_NO_ERROR_INJECTION;
  begin
    v_errors.word(axis) := (invert_parity => invert_parity, replace_type_bits => true, type_bits => type_bits);
    return v_errors;
  end function type_bits_on;

  function sync_high_for(constant bit_periods : positive) return t_xy2_error_injection is
    variable v_errors : t_xy2_error_injection := C_XY2_NO_ERROR_INJECTION;
  begin
    v_errors.sync_high_bit_periods := bit_periods;
    return v_errors;
  end function sync_high_for;

  -- Every alert so far was expected: the counters match after each step, not only at the end. A mismatch is a
  -- TB_FAILURE, which no test expects: an ERROR would itself take the place of a missing expected ERROR.
  procedure check_alerts(constant msg : in string) is
    type t_alert_level_array is array (natural range <>) of t_alert_level;
    constant C_LEVELS : t_alert_level_array := (NOTE, TB_NOTE, WARNING, TB_WARNING, ERROR, TB_ERROR, FAILURE, TB_FAILURE);
  begin
    for i in C_LEVELS'range loop
      check_value(get_alert_counter(C_LEVELS(i), REGARD), get_alert_counter(C_LEVELS(i), EXPECT), TB_FAILURE,
                  msg & ": " & to_upper(t_alert_level'image(C_LEVELS(i))) & " alerts as expected", C_SCOPE, ID_NEVER);
    end loop;
  end procedure check_alerts;

  -------------------------------------------------------------------------------------------------------------------
  -- Signals
  -------------------------------------------------------------------------------------------------------------------
  signal xy2_if         : t_xy2_if  := init_xy2_if_signals(VOID);
  signal terminate_loop : std_logic := '0';

  -- SENDCK, set by p_controller
  signal clock_enable    : boolean := false;
  signal clock_period    : time    := C_CLOCK_PERIOD;
  signal clock_high_time : time    := C_CLOCK_PERIOD / 2;

  -- Frames seen on the lines, from the rising SYNC edge to the sample with SYNC low after it, and the status bits
  -- of the frame up to the rising edge after that sample
  constant C_MAX_FRAMES        : positive := 16; -- more than any test case sends
  constant C_MAX_RECORDED_BITS : positive := 32; -- longer than any frame the tests send
  type t_recorded_bits is array (t_xy2_axis) of std_ulogic_vector(C_MAX_RECORDED_BITS - 1 downto 0);
  type t_frame is record
    sync_rise_time : time;             -- rising SYNC edge
    sync_high_bits : natural;          -- samples with SYNC high
    gap_bits       : natural;          -- samples with SYNC low between the end of the previous frame and this one
    num_bits       : natural;          -- samples in the frame
    bits           : t_recorded_bits;  -- per axis channel, the last sample rightmost
    status_bits    : t_recorded_bits;  -- per status line, sampled on the rising edge after each forward sample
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
  -- Samples SYNC and the channels on each falling SENDCK edge and the status lines on each rising edge, and stores
  -- each frame. Decodes nothing.
  --------------------------------------------------------------------------------------------------------------------------------
  p_recorder : process is
    variable v_frame    : t_frame;
    variable v_in_frame : boolean := false;
    variable v_ending   : boolean := false; -- the sample with SYNC low has been taken
    variable v_low_bits : natural := 0;
    variable v_count    : natural := 0;

    procedure append_sample is
    begin
      v_frame.bits(AXIS_X) := v_frame.bits(AXIS_X)(C_MAX_RECORDED_BITS - 2 downto 0) & xy2_if.channel_x;
      v_frame.bits(AXIS_Y) := v_frame.bits(AXIS_Y)(C_MAX_RECORDED_BITS - 2 downto 0) & xy2_if.channel_y;
      v_frame.bits(AXIS_Z) := v_frame.bits(AXIS_Z)(C_MAX_RECORDED_BITS - 2 downto 0) & xy2_if.channel_z;
      v_frame.num_bits     := v_frame.num_bits + 1;
    end procedure append_sample;

    procedure append_status_sample is
    begin
      v_frame.status_bits(AXIS_X) := v_frame.status_bits(AXIS_X)(C_MAX_RECORDED_BITS - 2 downto 0) & xy2_if.x_stat;
      v_frame.status_bits(AXIS_Y) := v_frame.status_bits(AXIS_Y)(C_MAX_RECORDED_BITS - 2 downto 0) & xy2_if.y_stat;
      v_frame.status_bits(AXIS_Z) := v_frame.status_bits(AXIS_Z)(C_MAX_RECORDED_BITS - 2 downto 0) & xy2_if.z_stat;
    end procedure append_status_sample;
  begin
    wait until rising_edge(xy2_if.sendck) or falling_edge(xy2_if.sendck);
    if rising_edge(xy2_if.sendck) then
      if v_in_frame then
        append_status_sample;
      end if;
      if v_ending then
        check_value(v_count < C_MAX_FRAMES, TB_FAILURE, "Recorder: more frames than C_MAX_FRAMES", C_SCOPE, ID_NEVER);
        frames(v_count) <= v_frame;
        v_count         := v_count + 1;
        num_frames      <= v_count;
        v_in_frame      := false;
        v_ending        := false;
        v_low_bits      := 0;
      end if;
    elsif xy2_if.sync = '1' then
      if not v_in_frame then
        v_in_frame := true;
        v_frame    := (sync_rise_time => now - xy2_if.sync'last_event,
                       sync_high_bits => 0,
                       gap_bits       => v_low_bits,
                       num_bits       => 0,
                       bits           => (others => (others => '0')),
                       status_bits    => (others => (others => '0')));
      end if;
      v_frame.sync_high_bits := v_frame.sync_high_bits + 1;
      append_sample;
    elsif v_in_frame then
      append_sample;
      v_ending := true;
    else
      v_low_bits := v_low_bits + 1;
    end if;
  end process p_recorder;

  --------------------------------------------------------------------------------------------------------------------------------
  -- PROCESS: p_status_edge_check
  -- The status lines change only on falling SENDCK edges, half a bit period after the forward bit
  --------------------------------------------------------------------------------------------------------------------------------
  p_status_edge_check : process is
  begin
    wait on xy2_if.x_stat, xy2_if.y_stat, xy2_if.z_stat;
    check_value(to_x01(xy2_if.sendck) = '0' and xy2_if.sendck'last_event = 0 ns, ERROR,
                "Status lines change only on falling SENDCK edges", C_SCOPE, ID_NEVER);
  end process p_status_edge_check;

  --------------------------------------------------------------------------------------------------------------------------------
  -- PROCESS: p_controller
  -- The controller: controller BFM procedures. Runs the test case, checks the recorded lines and reports the result.
  --------------------------------------------------------------------------------------------------------------------------------
  p_controller : process is
    variable v_config : t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT;
    variable v_frames : natural;
    variable v_word   : t_xy2_word;
    variable v_status : t_xy2_received_axis_words;
    variable v_period : time;
    variable v_start  : time;
    variable v_errors : natural;

    -- The wait lets the '1' that await_barrier assigns on leaving reach the signal first. Without it, two barriers in
    -- one time step leave global_barrier at '0': no event, both processes would wait for the timeout.
    procedure barrier(constant msg : in string) is
    begin
      wait for 0 ns;
      await_barrier(global_barrier, C_BARRIER_TIMEOUT, msg, ERROR, C_SCOPE);
    end procedure barrier;

    -- Waits until the recorder has stored at least num frames
    procedure await_frames(constant num : in natural) is
    begin
      if num_frames < num then
        wait until num_frames >= num for C_FRAME_WAIT;
      end if;
      check_value(num_frames >= num, ERROR, "Recorder has " & to_string(num) & " frames", C_SCOPE, ID_NEVER);
    end procedure await_frames;

    procedure transmit(constant words : in t_xy2_axis_words; constant msg : in string) is
    begin
      xy2_controller_transmit(words, msg, xy2_if, C_SCOPE, shared_msg_id_panel, v_config);
    end procedure transmit;

    -- Recorded frame idx has correct framing and the expected line bits on the axes in use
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

    -- Recorded frame idx has SYNC high for sync_high bit periods and the given line bits (sync_high + 1 bits) on X
    procedure check_frame_length(
      constant idx       : in natural;
      constant sync_high : in positive;
      constant x_bits    : in std_ulogic_vector;
      constant msg       : in string
    ) is
    begin
      await_frames(idx + 1);
      check_value(frames(idx).sync_high_bits, sync_high, ERROR, msg & ": SYNC high bits", C_SCOPE, ID_NEVER);
      check_value(frames(idx).num_bits, sync_high + 1, ERROR, msg & ": bits in the frame", C_SCOPE, ID_NEVER);
      check_value(frames(idx).bits(AXIS_X)(sync_high downto 0), x_bits, MATCH_EXACT, ERROR,
                  msg & ": line bits of X", C_SCOPE, msg_id => ID_NEVER);
    end procedure check_frame_length;

    procedure transmit_and_receive_status(constant words : in t_xy2_axis_words; constant msg : in string) is
    begin
      xy2_controller_transmit_and_receive_status(words, v_status, msg, xy2_if, C_SCOPE, shared_msg_id_panel, v_config);
    end procedure transmit_and_receive_status;

    -- The status returned by the last transmit_and_receive_status: the expected words, NO_WORD beyond the axes in use
    procedure check_status(
      constant expected : in t_xy2_axis_words;
      constant msg      : in string
    ) is
    begin
      for axis in t_xy2_axis loop
        check_value(v_status(axis).word = expected(axis), ERROR, msg & ", status " & to_string(axis) & ": expected " &
                    to_string(expected(axis)) & ", received " & to_string(v_status(axis).word), C_SCOPE, ID_NEVER);
      end loop;
    end procedure check_status;

    -- The status lines in recorded frame idx carry the expected status words; lines of NO_WORD axes stay 'Z'
    procedure check_frame_status(
      constant idx      : in natural;
      constant expected : in t_xy2_axis_words;
      constant msg      : in string
    ) is
      variable v_expected : t_line_bits;
    begin
      await_frames(idx + 1);
      for axis in t_xy2_axis loop
        v_expected := expected(axis).value;
        if expected(axis).word_type = NO_WORD then
          v_expected := (others => 'Z');
        end if;
        check_value(frames(idx).status_bits(axis)(C_WORD_LINE_BITS - 1 downto 0), v_expected, MATCH_EXACT, ERROR,
                    msg & ": status line bits of " & to_string(axis), C_SCOPE, msg_id => ID_NEVER);
      end loop;
    end procedure check_frame_status;

    -- One SENDCK period of C_CLOCK_PERIOD + change (shorter for a negative change), between two rising edges
    procedure change_one_period(constant change : in time) is
    begin
      wait until rising_edge(xy2_if.sendck);
      clock_period <= C_CLOCK_PERIOD + change;
      wait until rising_edge(xy2_if.sendck);
      clock_period <= C_CLOCK_PERIOD;
    end procedure change_one_period;

    -- C_FRAME_A driven by the testbench as the BFM would, except that SYNC goes to last_sync last_sync_delay after the
    -- rising edge of the last bit (instead of '0' on the edge). SYNC is '0' again from the next rising edge.
    procedure drive_frame_by_hand(
      constant last_sync       : in std_ulogic;
      constant last_sync_delay : in time
    ) is
    begin
      for frame_bit in 0 to C_WORD_LINE_BITS - 1 loop
        wait until rising_edge(xy2_if.sendck);
        if frame_bit < C_XY2_SYNC_HIGH_BIT_PERIODS then
          xy2_if.sync <= '1';
        else
          xy2_if.sync <= last_sync after last_sync_delay;
        end if;
        xy2_if.channel_x <= C_FRAME_A_BITS(AXIS_X)(C_WORD_LINE_BITS - 1 - frame_bit);
        xy2_if.channel_y <= C_FRAME_A_BITS(AXIS_Y)(C_WORD_LINE_BITS - 1 - frame_bit);
      end loop;
      wait until rising_edge(xy2_if.sendck);
      xy2_if.sync <= '0';
    end procedure drive_frame_by_hand;

    -- One transmit with error injection; the config is set back afterwards
    procedure transmit_with(
      constant words  : in t_xy2_axis_words;
      constant errors : in t_xy2_error_injection;
      constant msg    : in string
    ) is
    begin
      v_config.error_injection := errors;
      transmit(words, msg);
      v_config.error_injection := C_XY2_NO_ERROR_INJECTION;
    end procedure transmit_with;

  begin
    -- To avoid that log files from different test cases (run in separate
    -- simulations) overwrite each other.
    set_log_file_name(GC_TESTCASE & "_Log.txt");
    set_alert_file_name(GC_TESTCASE & "_Alert.txt");

    disable_log_msg(ID_BLOCKING); -- the barriers
    log(ID_LOG_HDR_LARGE, "Simulating " & GC_TESTCASE, C_SCOPE);

    -- Idle levels of the controller before its first frame. Driven by this process, which also calls the controller
    -- BFM, so the BFM changes them through the same drivers.
    xy2_if.sync      <= '0';
    xy2_if.channel_x <= '0';
    xy2_if.channel_y <= '0';
    xy2_if.channel_z <= '0';
    clock_enable     <= GC_TESTCASE /= "clock_period_check"; -- this test starts SENDCK itself, late

    --============================================================================================================================
    if GC_TESTCASE = "transmit_and_receive_word_types" then
      log(ID_LOG_HDR, "Every word type with boundary values, 2 axes, back to back", C_SCOPE);
      barrier("2 axes");
      for i in C_WORD_TYPES_2_AXES'range loop
        transmit(C_WORD_TYPES_2_AXES(i), "2 axes, frame " & to_string(i));
      end loop;
      for i in C_WORD_TYPES_2_AXES'range loop
        check_frame(i, C_WORD_TYPES_2_AXES_BITS(i), "2 axes, frame " & to_string(i));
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
      transmit(C_WORD_TYPES_2_AXES(0), "first frame");
      transmit(C_WORD_TYPES_2_AXES(1), "second frame");
      check_frame(0, C_WORD_TYPES_2_AXES_BITS(0), "first frame");
      check_frame(1, C_WORD_TYPES_2_AXES_BITS(1), "second frame");
      check_value(frames(1).sync_rise_time - frames(0).sync_rise_time, C_BITS_PER_FRAME * C_CLOCK_PERIOD, ERROR,
                  "One frame (20 bit periods) between the rising SYNC edges", C_SCOPE, ID_NEVER);
      check_value(frames(1).gap_bits, 0, ERROR, "SYNC low only for the last bit of the first frame", C_SCOPE, ID_NEVER);
      barrier("end");
      check_alerts("back_to_back_transmits");

    --============================================================================================================================
    elsif GC_TESTCASE = "transmit_raw_words" then
      barrier("raw words");
      for i in C_RAW_WORDS'range loop
        transmit(C_RAW_WORDS(i), "raw frame " & to_string(i));
      end loop;
      -- sent unchanged
      for i in C_RAW_WORDS'range loop
        check_frame(i, (C_RAW_WORDS(i)(AXIS_X).value, C_RAW_WORDS(i)(AXIS_Y).value, C_UNUSED), "raw frame " & to_string(i));
      end loop;
      barrier("end");
      check_alerts("transmit_raw_words");

    --============================================================================================================================
    elsif GC_TESTCASE = "receive_started_mid_word" then
      barrier("receive started mid word");
      transmit(C_WORD_TYPES_2_AXES(0), "frame started before the receive");
      transmit(C_WORD_TYPES_2_AXES(1), "frame received");
      barrier("end");
      check_alerts("receive_started_mid_word");

    --============================================================================================================================
    elsif GC_TESTCASE = "invalid_word_arguments" then
      log(ID_LOG_HDR, "Values longer than their field", C_SCOPE);
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      v_word := xy2_position_16("1" & x"0000");
      check_alerts("17-bit value for a 16-bit position");
      check_value(v_word = C_XY2_NO_WORD, ERROR, "17-bit value for a 16-bit position gives NO_WORD", C_SCOPE, ID_NEVER);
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
    elsif GC_TESTCASE = "expect_match_and_mismatch" then
      barrier("matching frame");
      transmit(C_FRAME_A, "A");
      barrier("mismatching frame");
      transmit(C_FRAME_B, "B");
      barrier("expected frame as the third");
      transmit(C_FRAME_B, "B");
      transmit(C_FRAME_C, "C");
      transmit(C_FRAME_A, "A");
      barrier("expected frame missing");
      transmit(C_FRAME_B, "B");
      transmit(C_FRAME_C, "C");
      barrier("any number of frames before the timeout");
      transmit(C_FRAME_B, "B");
      transmit(C_FRAME_C, "C");
      transmit(C_FRAME_A, "A");
      barrier("end");
      check_alerts("expect_match_and_mismatch");

    --============================================================================================================================
    elsif GC_TESTCASE = "receive_timeout" then
      barrier("receive without a frame");
      barrier("frame before the timeout");
      transmit(C_FRAME_A, "A");
      barrier("expect with its own timeout");
      barrier("end");
      check_alerts("receive_timeout");

    --============================================================================================================================
    elsif GC_TESTCASE = "parity_error_injection" then
      barrier("parity on Y");
      transmit_with(C_FRAME_A, invert_parity_on(AXIS_Y), "inverted parity on Y");
      -- Y: the correct parity bit '1' inverted
      check_frame(0, (C_FRAME_A_BITS(AXIS_X), b"001_0101011001111000_0", C_UNUSED), "inverted parity on Y");
      barrier("18-bit position");
      transmit_with(xy2_axis_words(xy2_position_18("01" & x"2345"), xy2_position_16(x"0001")), invert_parity_on(AXIS_X), "18-bit position");
      barrier("command and 18-bit position with D17 = D16 = 1");
      transmit_with(xy2_axis_words(xy2_command(code => x"12", param => x"34"), xy2_position_18("11" & x"ABCD")),
                    (word => (others => (invert_parity => true, replace_type_bits => false, type_bits => "000")),
                     sync_high_bit_periods => C_XY2_SYNC_HIGH_BIT_PERIODS), "other type");
      barrier("NO_ALERT");
      transmit_with(C_FRAME_A, invert_parity_on(AXIS_X), "not reported");
      barrier("end");
      check_alerts("parity_error_injection");

    --============================================================================================================================
    elsif GC_TESTCASE = "type_bits_error_injection" then
      barrier("undefined type bits");
      transmit_with(C_FRAME_A, type_bits_on(AXIS_X, "000"), "type bits 000 on a 16-bit position");
      -- parity over the bits sent: 5 ones in the data, even parity
      check_frame(0, (b"000_0001001000110100_1", C_FRAME_A_BITS(AXIS_Y), C_UNUSED), "type bits 000");
      barrier("command sent as 16-bit position");
      transmit_with(xy2_axis_words(xy2_command(code => x"12", param => x"34"), xy2_position_16(x"0001")),
                    type_bits_on(AXIS_X, "001"), "type bits 001 on a command");
      check_frame(1, (b"001_00010010_00110100_0", C_UNUSED, C_UNUSED), "type bits 001 on a command");
      barrier("18-bit position, bit 19 replaced");
      transmit_with(xy2_axis_words(xy2_position_18("01" & x"2345"), xy2_position_16(x"0001")),
                    type_bits_on(AXIS_X, "011"), "type bit 0 on an 18-bit position");
      -- only bit 19 replaced; odd parity of the 18-bit position over the bits sent
      check_frame(2, (b"0_01_0010001101000101_0", C_UNUSED, C_UNUSED), "type bit 0 on an 18-bit position");
      barrier("type bits and inverted parity");
      transmit_with(C_FRAME_A, type_bits_on(AXIS_X, "010", invert_parity => true), "type bits 010 and inverted parity");
      check_frame(3, (b"010_0001001000110100_1", C_UNUSED, C_UNUSED), "type bits 010 and inverted parity");
      barrier("word error on a RAW word");
      v_frames := num_frames;
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      transmit_with(xy2_axis_words(xy2_raw(C_FRAME_A_BITS(AXIS_X)), xy2_position_16(x"0001")), type_bits_on(AXIS_X, "000"), "RAW");
      check_alerts("word error on a RAW word");
      wait for C_FRAME_WAIT;
      check_value(num_frames, v_frames, ERROR, "Nothing sent for a word error on a RAW word", C_SCOPE, ID_NEVER);
      barrier("end");
      check_alerts("type_bits_error_injection");

    --============================================================================================================================
    elsif GC_TESTCASE = "sync_length_error_injection" then
      barrier("SYNC high for 1 bit period");
      transmit_with(C_FRAME_A, sync_high_for(1), "SYNC 1");
      transmit(C_FRAME_A, "next frame");
      check_frame_length(0, 1, "00", "SYNC 1");
      check_frame(1, C_FRAME_A_BITS, "frame after SYNC 1");
      barrier("SYNC high for 18 bit periods");
      transmit_with(C_FRAME_A, sync_high_for(18), "SYNC 18");
      transmit(C_FRAME_A, "next frame");
      -- the word without its parity bit
      check_frame_length(2, 18, C_FRAME_A_BITS(AXIS_X)(C_WORD_LINE_BITS - 1 downto 1), "SYNC 18");
      check_frame(3, C_FRAME_A_BITS, "frame after SYNC 18");
      barrier("SYNC high for 21 bit periods");
      transmit_with(C_FRAME_A, sync_high_for(21), "SYNC 21");
      transmit(C_FRAME_A, "next frame");
      -- the word followed by two '0' bits
      check_frame_length(4, 21, C_FRAME_A_BITS(AXIS_X) & "00", "SYNC 21");
      check_frame(5, C_FRAME_A_BITS, "frame after SYNC 21");
      barrier("end");
      check_alerts("sync_length_error_injection");

    --============================================================================================================================
    elsif GC_TESTCASE = "status_transfer" then
      log(ID_LOG_HDR, "Status disabled: the scan head drives nothing", C_SCOPE);
      barrier("status disabled");
      transmit(C_FRAME_A, "status disabled");
      check_frame(0, C_FRAME_A_BITS, "status disabled");
      check_frame_status(0, (others => C_XY2_NO_WORD), "status disabled");
      v_frames := num_frames;
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      transmit_and_receive_status(C_FRAME_A, "status disabled");
      check_alerts("transmit and receive status with status disabled");
      wait for C_FRAME_WAIT;
      check_value(num_frames, v_frames, ERROR, "Nothing sent with status disabled", C_SCOPE, ID_NEVER);

      log(ID_LOG_HDR, "2 axes: the status of the same frame, back to back", C_SCOPE);
      v_config.status_enabled := true;
      barrier("2 axes");
      transmit_and_receive_status(C_FRAME_A, "2 axes, first frame");
      check_status(C_STATUS_A, "2 axes, first frame");
      transmit_and_receive_status(C_FRAME_B, "2 axes, second frame");
      check_status(C_STATUS_B, "2 axes, second frame");
      check_frame(1, C_FRAME_A_BITS, "2 axes, first frame");
      check_frame_status(1, C_STATUS_A, "2 axes, first frame");
      check_frame_status(2, C_STATUS_B, "2 axes, second frame");
      check_value(frames(2).sync_rise_time - frames(1).sync_rise_time, C_FRAME_TIME, ERROR,
                  "Back to back after transmit and receive status", C_SCOPE, ID_NEVER);

      log(ID_LOG_HDR, "3 axes", C_SCOPE);
      v_config.num_axes := 3;
      barrier("3 axes");
      transmit_and_receive_status(C_WORD_TYPES_3_AXES, "3 axes");
      check_status(C_STATUS_3_AXES, "3 axes");
      check_frame(3, C_WORD_TYPES_3_AXES_BITS, "3 axes");
      check_frame_status(3, C_STATUS_3_AXES, "3 axes");

      log(ID_LOG_HDR, "Status in frames with a wrong SYNC length", C_SCOPE);
      barrier("SYNC length");
      transmit_with(C_WORD_TYPES_3_AXES, sync_high_for(18), "SYNC 18");
      transmit_with(C_WORD_TYPES_3_AXES, sync_high_for(21), "SYNC 21");
      await_frames(6);
      -- SYNC 18: cut off before bit 0
      check_value(frames(4).status_bits(AXIS_X)(18 downto 0), C_STATUS_3_AXES(AXIS_X).value(C_WORD_LINE_BITS - 1 downto 1),
                  MATCH_EXACT, ERROR, "SYNC 18: status bits 19..1", C_SCOPE, msg_id => ID_NEVER);
      -- SYNC 21: the status word followed by two '0' bits
      check_value(frames(5).status_bits(AXIS_X)(21 downto 0), C_STATUS_3_AXES(AXIS_X).value & "00",
                  MATCH_EXACT, ERROR, "SYNC 21: status bits 19..0, then '0'", C_SCOPE, msg_id => ID_NEVER);
      v_frames := num_frames;
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      v_config.error_injection := sync_high_for(18);
      transmit_and_receive_status(C_WORD_TYPES_3_AXES, "SYNC 18");
      v_config.error_injection := C_XY2_NO_ERROR_INJECTION;
      check_alerts("transmit and receive status with SYNC 18");
      wait for C_FRAME_WAIT;
      check_value(num_frames, v_frames, ERROR, "Nothing sent with a SYNC length error", C_SCOPE, ID_NEVER);
      barrier("default status not RAW");
      barrier("end");
      check_alerts("status_transfer");

    --============================================================================================================================
    elsif GC_TESTCASE = "clock_rates" then
      v_config.num_axes       := 3;
      v_config.status_enabled := true;
      for i in C_CLOCK_RATES'range loop
        v_period                 := C_CLOCK_RATES(i);
        log(ID_LOG_HDR, "Clock period " & to_string(v_period, ns), C_SCOPE);
        clock_period             <= v_period;
        clock_high_time          <= v_period / 2;
        v_config.clock_period    := v_period;
        v_config.clock_high_time := v_period / 2;
        -- let the clock run at the new period before the scan head measures it
        wait for 2 * C_CLOCK_PERIOD;
        barrier("clock period " & to_string(v_period, ns));
        transmit_and_receive_status(C_WORD_TYPES_3_AXES, "first frame");
        check_status(C_STATUS_3_AXES, "first frame at " & to_string(v_period, ns));
        transmit_and_receive_status(C_WORD_TYPES_3_AXES, "second frame");
        check_status(C_STATUS_3_AXES, "second frame at " & to_string(v_period, ns));
        check_frame(2 * i, C_WORD_TYPES_3_AXES_BITS, "first frame at " & to_string(v_period, ns));
        check_frame_status(2 * i, C_STATUS_3_AXES, "first frame at " & to_string(v_period, ns));
        await_frames(2 * i + 2);
        check_value(frames(2 * i + 1).sync_rise_time - frames(2 * i).sync_rise_time, C_BITS_PER_FRAME * v_period, ERROR,
                    "Back to back at " & to_string(v_period, ns), C_SCOPE, ID_NEVER);
      end loop;
      barrier("end");
      check_alerts("clock_rates");

    --============================================================================================================================
    elsif GC_TESTCASE = "clock_period_check" then
      log(ID_LOG_HDR, "SENDCK starting after the scan head's receive call raises no clock alert", C_SCOPE);
      barrier("clock not started");
      wait for C_LATE_CLOCK_START;
      clock_enable <= true;
      transmit(C_FRAME_A, "first frame after SENDCK started");
      log(ID_LOG_HDR, "A gap with the clock running raises no clock alert", C_SCOPE);
      barrier("gap");
      wait for 5 * C_CLOCK_PERIOD;
      transmit(C_FRAME_A, "after a gap");
      log(ID_LOG_HDR, "One period 20 ns too long, one 20 ns too short", C_SCOPE);
      barrier("long period");
      change_one_period(20 ns);
      transmit(C_FRAME_A, "after a long period");
      barrier("short period");
      change_one_period(-20 ns);
      transmit(C_FRAME_A, "after a short period");
      barrier("periods inside the margin");
      change_one_period(20 ns);
      change_one_period(-20 ns);
      transmit(C_FRAME_A, "after periods within the margin");
      log(ID_LOG_HDR, "Stopped clock", C_SCOPE);
      barrier("stopped clock");
      wait until rising_edge(xy2_if.sendck);
      clock_enable <= false;
      v_errors     := get_alert_counter(ERROR);
      -- the scan head expects the next rising edge one period after this one. TB_FAILURE, as in check_alerts.
      wait for C_CLOCK_PERIOD - 1 ns;
      check_value(get_alert_counter(ERROR), v_errors, TB_FAILURE, "No clock-stop alert before one period", C_SCOPE, ID_NEVER);
      wait for 2 ns;
      check_value(get_alert_counter(ERROR), v_errors + 1, TB_FAILURE, "Clock-stop alert one period after the last rising edge",
                  C_SCOPE, ID_NEVER);
      barrier("clock stopped");
      clock_enable <= true;
      barrier("end");
      check_alerts("clock_period_check");

    --============================================================================================================================
    elsif GC_TESTCASE = "setup_hold_check" then
      barrier("data changing on the rising edge");
      transmit(C_FRAME_A, "data on the rising edge");
      barrier("setup within the limit");
      wait until falling_edge(xy2_if.sendck);
      wait for C_CLOCK_PERIOD - C_SETUP_TIME; -- exactly setup_time before the next falling edge
      xy2_if.channel_x <= not xy2_if.channel_x;
      transmit(C_FRAME_A, "after a change within the setup limit");
      barrier("setup on channel X");
      wait until falling_edge(xy2_if.sendck);
      wait for C_CLOCK_PERIOD - (C_SETUP_TIME - C_LIMIT_STEP); -- just less than setup_time before the next falling edge
      xy2_if.channel_x <= not xy2_if.channel_x;
      transmit(C_FRAME_A, "after a setup violation");
      barrier("hold within the limit");
      wait until falling_edge(xy2_if.sendck);
      wait for C_HOLD_TIME;             -- exactly hold_time after the falling edge
      xy2_if.channel_y <= not xy2_if.channel_y;
      transmit(C_FRAME_A, "after a change within the hold limit");
      barrier("hold on channel Y");
      wait until falling_edge(xy2_if.sendck);
      wait for C_HOLD_TIME - C_LIMIT_STEP; -- just less than hold_time after the falling edge
      xy2_if.channel_y <= not xy2_if.channel_y;
      transmit(C_FRAME_A, "after a hold violation");
      barrier("setup on SYNC");
      -- SYNC falls 20 ns before the falling edge where the last bit is sampled
      drive_frame_by_hand('0', clock_high_time - 20 ns);
      barrier("NO_ALERT");
      wait until falling_edge(xy2_if.sendck);
      wait for C_CLOCK_PERIOD - 20 ns;
      xy2_if.channel_x <= not xy2_if.channel_x;
      transmit(C_FRAME_A, "setup violation not reported");
      barrier("end");
      check_alerts("setup_hold_check");

    --============================================================================================================================
    elsif GC_TESTCASE = "gap_check" then
      barrier("SYNC low before the first word, then back to back");
      wait for 5 * C_CLOCK_PERIOD;
      transmit(C_FRAME_A, "first word");
      transmit(C_FRAME_B, "back to back");
      barrier("gap");
      wait for 3 * C_CLOCK_PERIOD;
      transmit(C_FRAME_A, "after a gap");
      barrier("gap of one bit period");
      transmit(C_FRAME_A, "before the gap");
      wait for C_CLOCK_PERIOD;          -- SYNC low for two bit periods, one more than back to back
      transmit(C_FRAME_B, "after a gap of one bit period");
      barrier("SYNC fell before the call");
      transmit(C_FRAME_B, "before the call");
      wait for C_FRAME_TIME;
      transmit(C_FRAME_A, "after a gap");
      barrier("NO_ALERT");
      wait for 3 * C_CLOCK_PERIOD;
      transmit(C_FRAME_A, "gap not reported");
      barrier("end");
      check_alerts("gap_check");

    --============================================================================================================================
    elsif GC_TESTCASE = "invalid_line_levels" then
      barrier("'X' and 'Z' on the channels");
      -- C_FRAME_A with an 'X' data bit on X and a 'Z' parity bit on Y
      transmit(xy2_axis_words(xy2_raw("0010001001000X101000"), xy2_raw("0010101011001111000Z")), "'X' and 'Z'");
      barrier("'X' on SYNC");
      drive_frame_by_hand('X', 0 ns);
      barrier("'X' on a status line");
      v_config.status_enabled := true;
      wait for 2 * C_CLOCK_PERIOD;      -- the scan head drives x_stat to 'X' first
      transmit_and_receive_status(C_FRAME_A, "'X' on x_stat");
      check_value(v_status(AXIS_X).line_bits, (C_WORD_LINE_BITS - 1 downto 0 => 'X'), MATCH_EXACT, ERROR,
                  "x_stat returned as sampled", C_SCOPE, msg_id => ID_NEVER);
      check_value(v_status(AXIS_Y).line_bits, (C_WORD_LINE_BITS - 1 downto 0 => 'Z'), MATCH_EXACT, ERROR,
                  "y_stat (not driven) returned as sampled", C_SCOPE, msg_id => ID_NEVER);
      barrier("end");
      check_alerts("invalid_line_levels");

    --============================================================================================================================
    elsif GC_TESTCASE = "transmit_without_clock" then
      clock_enable <= false;
      wait for 2 * C_CLOCK_PERIOD;      -- the clock has stopped
      v_config.timeout := 10 us;
      v_frames         := num_frames;
      v_start          := now;
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      transmit(C_FRAME_A, "no clock");
      check_alerts("transmit without clock");
      check_value(now - v_start, v_config.timeout, ERROR, "Transmit returns at the timeout", C_SCOPE, ID_NEVER);
      check_value(num_frames, v_frames, ERROR, "Nothing sent without clock", C_SCOPE, ID_NEVER);

    --============================================================================================================================
    elsif GC_TESTCASE = "transmit_status_without_receive" then
      v_config.status_enabled := true;
      barrier("invalid calls");
      barrier("next frame");
      transmit_and_receive_status(C_FRAME_A, "status sent by a call before the frame");
      check_status(C_STATUS_A, "status sent by a call before the frame");
      check_frame_status(0, C_STATUS_A, "status sent by a call before the frame");

      log(ID_LOG_HDR, "Called at the falling edge that samples bit 19: that frame; later in a frame: the next one", C_SCOPE);
      barrier("at the frame start");
      transmit_and_receive_status(C_FRAME_B, "status sent by a call at the frame start");
      check_status(C_STATUS_B, "status sent by a call at the frame start");
      check_frame_status(1, C_STATUS_B, "status sent by a call at the frame start");
      barrier("inside a frame");
      transmit_and_receive_status(C_FRAME_A, "frame in which the call is made");
      transmit_and_receive_status(C_FRAME_B, "next frame");
      check_status(C_STATUS_A, "status sent by a call inside the frame before");
      check_frame_status(3, C_STATUS_A, "status sent by a call inside the frame before");

      log(ID_LOG_HDR, "Frames with a wrong SYNC length", C_SCOPE);
      barrier("SYNC length");
      transmit_with(C_FRAME_A, sync_high_for(18), "SYNC 18");
      transmit_with(C_FRAME_A, sync_high_for(21), "SYNC 21");
      await_frames(6);
      -- SYNC 18: cut off before bit 0
      check_value(frames(4).status_bits(AXIS_X)(18 downto 0), C_STATUS_A(AXIS_X).value(C_WORD_LINE_BITS - 1 downto 1),
                  MATCH_EXACT, ERROR, "SYNC 18: status bits 19..1", C_SCOPE, msg_id => ID_NEVER);
      -- SYNC 21: the status word followed by two '0' bits
      check_value(frames(5).status_bits(AXIS_X)(21 downto 0), C_STATUS_B(AXIS_X).value & "00",
                  MATCH_EXACT, ERROR, "SYNC 21: status bits 19..0, then '0'", C_SCOPE, msg_id => ID_NEVER);

      log(ID_LOG_HDR, "No frame: timeout, and terminate_loop", C_SCOPE);
      barrier("timeout");
      barrier("terminate");
      wait for 3 * C_CLOCK_PERIOD;
      terminate_loop <= '1';
      wait for C_CLOCK_PERIOD;
      terminate_loop <= '0';
      barrier("end");
      check_alerts("transmit_status_without_receive");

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
    variable v_start    : time;

    procedure barrier(constant msg : in string) is
    begin
      wait for 0 ns;
      await_barrier(global_barrier, C_BARRIER_TIMEOUT, msg, ERROR, C_SCOPE);
    end procedure barrier;

    procedure receive(constant msg : in string) is
    begin
      xy2_scan_head_receive(v_received, msg, xy2_if, terminate_loop, C_SCOPE, shared_msg_id_panel, v_config);
    end procedure receive;

    procedure transmit_status(constant status : in t_xy2_axis_words; constant msg : in string) is
    begin
      xy2_scan_head_transmit_status(status, msg, xy2_if, terminate_loop, C_SCOPE, shared_msg_id_panel, v_config);
    end procedure transmit_status;

    procedure expect(
      constant words          : in t_xy2_axis_words;
      constant msg            : in string;
      constant max_receptions : in natural := 1;
      constant timeout        : in time    := C_UNDEFINED_TIME
    ) is
    begin
      xy2_scan_head_expect(words, msg, xy2_if, terminate_loop, max_receptions, timeout, ERROR, C_SCOPE,
                           shared_msg_id_panel, v_config);
    end procedure expect;

    -- One received axis: word and parity error flag
    procedure check_axis(
      constant axis         : in t_xy2_axis;
      constant expected     : in t_xy2_word;
      constant parity_error : in boolean;
      constant msg          : in string
    ) is
    begin
      check_value(v_received(axis).word = expected, ERROR, msg & ", axis " & to_string(axis) & ": expected " &
                  to_string(expected) & ", received " & to_string(v_received(axis).word), C_SCOPE, ID_NEVER);
      check_value(v_received(axis).parity_error = parity_error, ERROR, msg & ", axis " & to_string(axis) &
                  ": parity error flag " & to_string(parity_error), C_SCOPE, ID_NEVER);
    end procedure check_axis;

    -- A frame with a framing error: X is RAW with the sampled line bits, 'U' where nothing was sampled
    procedure check_framing_error(
      constant sampled : in std_ulogic_vector;
      constant msg     : in string
    ) is
      variable v_bits : std_ulogic_vector(C_WORD_LINE_BITS - 1 downto 0) := (others => 'U');
    begin
      v_bits(C_WORD_LINE_BITS - 1 downto C_WORD_LINE_BITS - sampled'length) := sampled;
      check_value(v_received(AXIS_X).word.word_type = RAW, ERROR, msg & ": X is RAW", C_SCOPE, ID_NEVER);
      check_value(v_received(AXIS_X).line_bits, v_bits, MATCH_EXACT, ERROR, msg & ": X line bits as sampled", C_SCOPE,
                  msg_id => ID_NEVER);
    end procedure check_framing_error;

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
    -- The steps of a test case leave gaps between frames; only gap_check checks them
    v_config.gap_severity := NO_ALERT;
    --============================================================================================================================
    if GC_TESTCASE = "transmit_and_receive_word_types" then
      barrier("2 axes");
      for i in C_WORD_TYPES_2_AXES'range loop
        receive("2 axes, frame " & to_string(i));
        check_received(C_WORD_TYPES_2_AXES(i), "2 axes, frame " & to_string(i));
      end loop;
      v_config.num_axes := 3;
      barrier("3 axes");
      receive("3 axes");
      check_received(C_WORD_TYPES_3_AXES, "3 axes");
      barrier("end");

    --============================================================================================================================
    elsif GC_TESTCASE = "back_to_back_transmits" then
      barrier("back to back");
      receive("first frame");
      check_received(C_WORD_TYPES_2_AXES(0), "first frame");
      receive("second frame");
      check_received(C_WORD_TYPES_2_AXES(1), "second frame");
      barrier("end");

    --============================================================================================================================
    elsif GC_TESTCASE = "transmit_raw_words" then
      barrier("raw words");
      -- undefined type bits: one word-error alert per word (000 in frame 0, 010 and 011 in frame 1)
      for i in C_RAW_WORDS'range loop
        increment_expected_alerts_and_stop_limit(ERROR, i + 1);
        receive("raw frame " & to_string(i));
        check_alerts("raw frame " & to_string(i));
        check_received(C_RAW_WORDS_RECEIVED(i), "raw frame " & to_string(i));
        for axis in AXIS_X to AXIS_Y loop
          check_value(v_received(axis).line_bits, C_RAW_WORDS(i)(axis).value, MATCH_EXACT, ERROR,
                      "raw frame " & to_string(i) & ", axis " & to_string(axis) & ": line bits as sent", C_SCOPE, msg_id => ID_NEVER);
        end loop;
      end loop;
      barrier("end");

    --============================================================================================================================
    elsif GC_TESTCASE = "receive_started_mid_word" then
      barrier("receive started mid word");
      -- The first frame starts within one bit period; five bit periods later it is under way
      wait for 5 * C_CLOCK_PERIOD;
      receive("started inside the first frame");
      check_received(C_WORD_TYPES_2_AXES(1), "started inside the first frame: the second frame");
      barrier("end");

    --============================================================================================================================
    elsif GC_TESTCASE = "expect_match_and_mismatch" then
      barrier("matching frame");
      expect(C_FRAME_A, "A");
      check_alerts("matching frame");
      barrier("mismatching frame");
      v_start := now;
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      expect(C_FRAME_A, "A, B sent");
      check_alerts("mismatching frame");
      -- the mismatch alert after the frame, not the timeout alert
      check_value(now - v_start < 2 * C_FRAME_TIME, ERROR, "Mismatch reported after one frame", C_SCOPE, ID_NEVER);
      barrier("expected frame as the third");
      expect(C_FRAME_A, "A as the third frame", max_receptions => 3);
      check_alerts("expected frame as the third");
      barrier("expected frame missing");
      v_start := now;
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      expect(C_FRAME_A, "A not among two frames", max_receptions => 2);
      check_alerts("expected frame missing");
      check_value(now - v_start < 3 * C_FRAME_TIME, ERROR, "Mismatch reported after two frames", C_SCOPE, ID_NEVER);
      barrier("any number of frames before the timeout");
      expect(C_FRAME_A, "A among any number of frames", max_receptions => 0, timeout => C_TIMEOUT);
      check_alerts("any number of frames before the timeout");
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      expect(C_FRAME_A, "no limit at all", max_receptions => 0, timeout => 0 ns);
      check_alerts("max_receptions 0 and timeout 0 ns");
      barrier("end");

    --============================================================================================================================
    elsif GC_TESTCASE = "receive_timeout" then
      v_config.timeout := C_TIMEOUT;
      barrier("receive without a frame");
      v_start := now;
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      receive("no frame");
      check_alerts("receive without a frame");
      check_value(now - v_start, C_TIMEOUT, ERROR, "Receive timeout alert at config.timeout", C_SCOPE, ID_NEVER);
      barrier("frame before the timeout");
      receive("A");
      check_received(C_FRAME_A, "frame before the timeout");
      check_alerts("frame before the timeout");
      barrier("expect with its own timeout");
      v_start := now;
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      expect(C_FRAME_A, "no frame", timeout => C_EXPECT_TIMEOUT);
      check_alerts("expect with its own timeout");
      check_value(now - v_start, C_EXPECT_TIMEOUT, ERROR, "Expect timeout alert at its own timeout", C_SCOPE, ID_NEVER);
      barrier("end");

    --============================================================================================================================
    elsif GC_TESTCASE = "parity_error_injection" then
      barrier("parity on Y");
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      receive("inverted parity on Y");
      check_alerts("parity on Y");
      check_axis(AXIS_X, C_FRAME_A(AXIS_X), false, "inverted parity on Y");
      check_axis(AXIS_Y, C_FRAME_A(AXIS_Y), true, "inverted parity on Y");
      barrier("18-bit position");
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      receive("18-bit position");
      check_alerts("18-bit position");
      check_axis(AXIS_X, xy2_position_18("01" & x"2345"), true, "18-bit position");
      barrier("command and 18-bit position with D17 = D16 = 1");
      receive("other type");
      -- the inverted parity bit turns each word into the other type with the same 19 bits, without an alert
      check_axis(AXIS_X, xy2_position_18("11" & x"1234"), false, "command received as 18-bit position");
      check_axis(AXIS_Y, xy2_command(code => x"AB", param => x"CD"), false, "18-bit position received as command");
      check_alerts("command and 18-bit position with D17 = D16 = 1");
      barrier("NO_ALERT");
      v_config.word_error_severity := NO_ALERT;
      receive("not reported");
      check_axis(AXIS_X, C_FRAME_A(AXIS_X), true, "parity error not reported");
      check_alerts("NO_ALERT");
      barrier("end");

    --============================================================================================================================
    elsif GC_TESTCASE = "type_bits_error_injection" then
      barrier("undefined type bits");
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      receive("type bits 000");
      check_alerts("undefined type bits");
      check_axis(AXIS_X, xy2_raw(b"000_0001001000110100_1"), false, "type bits 000");
      check_axis(AXIS_Y, C_FRAME_A(AXIS_Y), false, "type bits 000");
      barrier("command sent as 16-bit position");
      receive("type bits 001 on a command");
      check_axis(AXIS_X, xy2_position_16(x"1234"), false, "type bits 001 on a command");
      check_alerts("command sent as 16-bit position");
      barrier("18-bit position, bit 19 replaced");
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      receive("type bit 0 on an 18-bit position");
      check_alerts("18-bit position, bit 19 replaced");
      -- type bits 001: a 16-bit position, whose even parity the odd 18-bit parity breaks
      check_axis(AXIS_X, xy2_position_16(x"2345"), true, "type bit 0 on an 18-bit position");
      barrier("type bits and inverted parity");
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      receive("type bits 010 and inverted parity");
      check_alerts("type bits and inverted parity");
      check_axis(AXIS_X, xy2_raw(b"010_0001001000110100_1"), false, "type bits 010 and inverted parity");
      barrier("word error on a RAW word");
      barrier("end");

    --============================================================================================================================
    elsif GC_TESTCASE = "sync_length_error_injection" then
      barrier("SYNC high for 1 bit period");
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      receive("SYNC 1");
      check_alerts("SYNC high for 1 bit period");
      check_framing_error("00", "SYNC 1");
      receive("next frame");
      check_received(C_FRAME_A, "frame after SYNC 1");
      barrier("SYNC high for 18 bit periods");
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      receive("SYNC 18");
      check_alerts("SYNC high for 18 bit periods");
      check_framing_error(C_FRAME_A_BITS(AXIS_X)(C_WORD_LINE_BITS - 1 downto 1), "SYNC 18");
      receive("next frame");
      check_received(C_FRAME_A, "frame after SYNC 18");
      barrier("SYNC high for 21 bit periods");
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      receive("SYNC 21");
      check_alerts("SYNC high for 21 bit periods");
      check_framing_error(C_FRAME_A_BITS(AXIS_X), "SYNC 21");
      receive("next frame");
      check_received(C_FRAME_A, "frame after SYNC 21");
      barrier("end");

    --============================================================================================================================
    elsif GC_TESTCASE = "status_transfer" then
      barrier("status disabled");
      receive("status disabled");
      check_received(C_FRAME_A, "status disabled");
      v_config.status_enabled := true;
      v_config.default_status := C_STATUS_A;
      barrier("2 axes");
      receive("2 axes, first frame");
      check_received(C_FRAME_A, "2 axes, first frame");
      -- the next frame starts one bit period later
      v_config.default_status := C_STATUS_B;
      receive("2 axes, second frame");
      check_received(C_FRAME_B, "2 axes, second frame");
      v_config.num_axes       := 3;
      v_config.default_status := C_STATUS_3_AXES;
      barrier("3 axes");
      receive("3 axes");
      check_received(C_WORD_TYPES_3_AXES, "3 axes");
      barrier("SYNC length");
      increment_expected_alerts_and_stop_limit(ERROR, 2); -- one framing alert per frame
      receive("SYNC 18");
      receive("SYNC 21");
      check_alerts("SYNC length");
      barrier("default status not RAW");
      v_config.default_status(AXIS_Y) := xy2_position_16(x"0001");
      v_start := now;
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      receive("default status not RAW");
      check_alerts("default status not RAW");
      check_value(now, v_start, ERROR, "Receive returns at once with an invalid default status", C_SCOPE, ID_NEVER);
      barrier("end");

    --============================================================================================================================
    elsif GC_TESTCASE = "clock_rates" then
      v_config.num_axes       := 3;
      v_config.status_enabled := true;
      v_config.default_status := C_STATUS_3_AXES;
      for i in C_CLOCK_RATES'range loop
        v_config.clock_period := C_CLOCK_RATES(i);
        -- at 10 MHz with 50 % duty cycle the data is stable for only half a period after the sampling edge
        v_config.hold_time    := minimum(C_XY2_BFM_CONFIG_DEFAULT.hold_time, C_CLOCK_RATES(i) / 2);
        barrier("clock period " & to_string(C_CLOCK_RATES(i), ns));
        for frame in 1 to 2 loop
          receive("frame " & to_string(frame) & " at " & to_string(C_CLOCK_RATES(i), ns));
          check_received(C_WORD_TYPES_3_AXES, "frame " & to_string(frame) & " at " & to_string(C_CLOCK_RATES(i), ns));
        end loop;
      end loop;
      barrier("end");

    --============================================================================================================================
    elsif GC_TESTCASE = "clock_period_check" then
      barrier("clock not started");
      receive("called before SENDCK started");
      check_alerts("receive called before SENDCK started");
      check_received(C_FRAME_A, "first frame after SENDCK started");
      barrier("gap");
      receive("after a gap");
      check_received(C_FRAME_A, "after a gap");
      check_alerts("gap with the clock running");
      barrier("long period");
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      receive("after a long period");
      check_alerts("long period");
      check_received(C_FRAME_A, "after a long period");
      barrier("short period");
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      receive("after a short period");
      check_alerts("short period");
      check_received(C_FRAME_A, "after a short period");
      v_config.clock_period_margin := 30 ns;
      barrier("periods inside the margin");
      receive("after periods within the margin");
      check_alerts("periods inside the margin");
      v_config.clock_period_margin := 0 ns;
      v_config.timeout             := C_TIMEOUT;
      barrier("stopped clock");
      v_start := now;
      increment_expected_alerts_and_stop_limit(ERROR, 2); -- clock stop, then the receive timeout
      receive("stopped clock");
      check_alerts("stopped clock");
      check_value(now - v_start, C_TIMEOUT, ERROR, "Receive still ends at its timeout", C_SCOPE, ID_NEVER);
      barrier("clock stopped");
      log(ID_LOG_HDR, "TB_ERROR, and nothing received or driven, with clock_period <= 0 ns or clock_period_margin < 0 ns",
          C_SCOPE);
      v_config.status_enabled := true;
      v_start                 := now;
      v_config.clock_period   := 0 ns;
      increment_expected_alerts_and_stop_limit(TB_ERROR, 3); -- receive, expect, transmit_status
      receive("clock_period 0 ns");
      expect(C_FRAME_A, "clock_period 0 ns");
      transmit_status(C_STATUS_A, "clock_period 0 ns");
      check_alerts("clock_period 0 ns");
      v_config.clock_period        := C_CLOCK_PERIOD;
      v_config.clock_period_margin := -1 ns;
      increment_expected_alerts_and_stop_limit(TB_ERROR, 3); -- receive, expect, transmit_status
      receive("clock_period_margin -1 ns");
      expect(C_FRAME_A, "clock_period_margin -1 ns");
      transmit_status(C_STATUS_A, "clock_period_margin -1 ns");
      check_alerts("clock_period_margin -1 ns");
      check_value(now, v_start, ERROR, "Invalid calls return at once", C_SCOPE, ID_NEVER);
      check_value(xy2_if.x_stat, 'Z', MATCH_EXACT, ERROR, "Status line X not driven", C_SCOPE, ID_NEVER);
      check_value(xy2_if.y_stat, 'Z', MATCH_EXACT, ERROR, "Status line Y not driven", C_SCOPE, ID_NEVER);
      barrier("end");

    --============================================================================================================================
    elsif GC_TESTCASE = "setup_hold_check" then
      barrier("data changing on the rising edge");
      receive("data on the rising edge");
      check_alerts("data changing on the rising edge");
      barrier("setup within the limit");
      receive("after a change within the setup limit");
      check_alerts("setup within the limit");
      barrier("setup on channel X");
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      receive("after a setup violation");
      check_alerts("setup on channel X");
      check_received(C_FRAME_A, "after a setup violation");
      barrier("hold within the limit");
      receive("after a change within the hold limit");
      check_alerts("hold within the limit");
      barrier("hold on channel Y");
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      receive("after a hold violation");
      check_alerts("hold on channel Y");
      check_received(C_FRAME_A, "after a hold violation");
      barrier("setup on SYNC");
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      receive("SYNC falling late");
      check_alerts("setup on SYNC");
      check_received(C_FRAME_A, "SYNC falling late");
      v_config.setup_hold_severity := NO_ALERT;
      barrier("NO_ALERT");
      receive("setup violation not reported");
      check_alerts("NO_ALERT");
      barrier("end");

    --============================================================================================================================
    elsif GC_TESTCASE = "gap_check" then
      v_config.gap_severity := ERROR;
      barrier("SYNC low before the first word, then back to back");
      receive("first word");
      receive("back to back");
      check_alerts("SYNC low before the first word, then back to back");
      barrier("gap");
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      receive("after a gap");
      check_alerts("gap");
      check_received(C_FRAME_A, "after a gap");
      barrier("gap of one bit period");
      v_config.gap_severity := NO_ALERT;  -- the frame before follows the gap of the step before
      receive("before the gap");
      v_config.gap_severity := ERROR;
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      receive("after a gap of one bit period");
      check_alerts("gap of one bit period");
      check_received(C_FRAME_B, "after a gap of one bit period");
      barrier("SYNC fell before the call");
      -- called in the gap after the first frame
      wait for C_FRAME_TIME + 2 * C_CLOCK_PERIOD;
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      receive("called in a gap");
      check_alerts("SYNC fell before the call");
      check_received(C_FRAME_A, "called in a gap");
      v_config.gap_severity := NO_ALERT;
      barrier("NO_ALERT");
      receive("gap not reported");
      check_alerts("NO_ALERT");
      barrier("end");

    --============================================================================================================================
    elsif GC_TESTCASE = "invalid_line_levels" then
      barrier("'X' and 'Z' on the channels");
      increment_expected_alerts_and_stop_limit(ERROR, 2); -- one word-error alert per axis
      receive("'X' and 'Z'");
      check_alerts("'X' and 'Z' on the channels");
      check_axis(AXIS_X, xy2_raw("0010001001000X101000"), false, "'X' on channel X");
      check_axis(AXIS_Y, xy2_raw("0010101011001111000Z"), false, "'Z' on channel Y");
      barrier("'X' on SYNC");
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      receive("'X' on SYNC");
      check_alerts("'X' on SYNC");
      check_framing_error(C_FRAME_A_BITS(AXIS_X), "'X' on SYNC");
      barrier("'X' on a status line");
      wait until falling_edge(xy2_if.sendck);
      xy2_if.x_stat <= 'X';
      barrier("end");

    --============================================================================================================================
    elsif GC_TESTCASE = "transmit_status_without_receive" then
      log(ID_LOG_HDR, "TB_ERROR, and nothing driven, with status disabled or a status word other than RAW", C_SCOPE);
      barrier("invalid calls");
      v_start := now;
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      transmit_status(C_STATUS_A, "status disabled");
      check_alerts("status disabled");
      v_config.status_enabled := true;
      increment_expected_alerts_and_stop_limit(TB_ERROR, 1);
      transmit_status(xy2_axis_words(xy2_raw(C_STATUS_A(AXIS_X).value), xy2_position_16(x"0001")), "position word on Y");
      check_alerts("status word other than RAW");
      check_value(now, v_start, ERROR, "Invalid calls return at once", C_SCOPE, ID_NEVER);
      check_value(xy2_if.x_stat, 'Z', MATCH_EXACT, ERROR, "Status line X not driven", C_SCOPE, ID_NEVER);
      check_value(xy2_if.y_stat, 'Z', MATCH_EXACT, ERROR, "Status line Y not driven", C_SCOPE, ID_NEVER);
      barrier("next frame");
      transmit_status(C_STATUS_A, "called before the frame");
      barrier("at the frame start");
      -- the falling edge that samples bit 19 of the next frame
      wait until falling_edge(xy2_if.sendck) and xy2_if.sync = '1';
      transmit_status(C_STATUS_B, "called at the frame start");
      barrier("inside a frame");
      wait until falling_edge(xy2_if.sendck) and xy2_if.sync = '1';
      wait until falling_edge(xy2_if.sendck);
      wait until falling_edge(xy2_if.sendck);
      transmit_status(C_STATUS_A, "called at the third sample of a frame");
      barrier("SYNC length");
      transmit_status(C_STATUS_A, "SYNC 18");
      transmit_status(C_STATUS_B, "SYNC 21");
      barrier("timeout");
      v_config.timeout := C_TIMEOUT;
      v_start          := now;
      increment_expected_alerts_and_stop_limit(ERROR, 1);
      transmit_status(C_STATUS_A, "no frame");
      check_alerts("no frame");
      check_value(now - v_start, C_TIMEOUT, ERROR, "Returns at the timeout", C_SCOPE, ID_NEVER);
      barrier("terminate");
      v_start := now;
      transmit_status(C_STATUS_A, "terminated");
      check_alerts("terminated");
      check_value(now - v_start, 3 * C_CLOCK_PERIOD, ERROR, "Returns when terminate_loop is set", C_SCOPE, ID_NEVER);
      barrier("end");

    end if;
    wait;                               -- to stop completely
  end process p_scan_head;

end architecture func;
