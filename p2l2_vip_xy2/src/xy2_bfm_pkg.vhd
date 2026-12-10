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

--==========================================================================================
--==========================================================================================
package xy2_bfm_pkg is

  --==========================================================================================
  -- Types and constants for XY2 BFM
  --==========================================================================================
  constant C_BFM_SCOPE : string := "XY2 BFM";

  constant C_XY2_WORD_LENGTH           : positive := 20;
  constant C_XY2_SYNC_HIGH_BIT_PERIODS : positive := C_XY2_WORD_LENGTH - 1; -- SYNC is low for the last bit (parity)
  constant C_XY2_CLOCK_PERIOD_DEFAULT  : time     := 500 ns;                 -- 2 MHz
  constant C_XY2_TIMEOUT_DEFAULT       : time     := 1 ms;                   -- 100 frames at 2 MHz

  type t_xy2_role is (CONTROLLER, SCAN_HEAD);
  type t_xy2_axis is (AXIS_X, AXIS_Y, AXIS_Z);
  type t_xy2_word_type is (NO_WORD, POSITION_16, POSITION_18, COMMAND, RAW);

  -- All lines single-ended and active high. The controller drives sendck, sync and the axis channels, the scan
  -- head drives the status lines. channel_z and z_stat are only used with 3 axes.
  type t_xy2_if is record
    sendck    : std_logic;              -- controller to scan head
    sync      : std_logic;              -- controller to scan head
    channel_x : std_logic;              -- controller to scan head
    channel_y : std_logic;              -- controller to scan head
    channel_z : std_logic;              -- controller to scan head
    x_stat    : std_logic;              -- scan head to controller
    y_stat    : std_logic;              -- scan head to controller
    z_stat    : std_logic;              -- scan head to controller
  end record;

  -- One word. The value is right-aligned: POSITION_16 uses bits 15..0, POSITION_18 bits 17..0, COMMAND the code in
  -- bits 15..8 and the parameter in bits 7..0, RAW all 20 bits in line order (bit 19 first). NO_WORD marks an unused
  -- axis.
  type t_xy2_word is record
    word_type : t_xy2_word_type;
    value     : std_ulogic_vector(C_XY2_WORD_LENGTH - 1 downto 0);
  end record;

  constant C_XY2_NO_WORD : t_xy2_word := (
    word_type => NO_WORD,
    value     => (others => '0')
  );

  -- The words of one frame, one per axis
  type t_xy2_axis_words is array (t_xy2_axis) of t_xy2_word;

  -- A received word whose type bits and parity match no type is RAW; status words are always RAW with
  -- parity_error = false. Axes beyond num_axes are C_XY2_NO_WORD.
  type t_xy2_received_word is record
    word         : t_xy2_word;
    line_bits    : std_ulogic_vector(C_XY2_WORD_LENGTH - 1 downto 0); -- as sampled, bit 19 first
    parity_error : boolean;
  end record;

  type t_xy2_received_axis_words is array (t_xy2_axis) of t_xy2_received_word;

  -- Nothing received on this axis
  constant C_XY2_NO_RECEIVED_WORD : t_xy2_received_word := (
    word         => C_XY2_NO_WORD,
    line_bits    => (others => '0'),
    parity_error => false
  );

  -- Error injection for one word
  type t_xy2_word_error is record
    invert_parity     : boolean;                       -- send the inverted parity bit
    replace_type_bits : boolean;                       -- send type_bits instead of the type bits of the word
    type_bits         : std_ulogic_vector(2 downto 0); -- bits 19..17; for POSITION_18 only bit 2 is used (bit 19)
  end record;

  type t_xy2_word_error_array is array (t_xy2_axis) of t_xy2_word_error;

  type t_xy2_error_injection is record
    word                  : t_xy2_word_error_array;
    sync_high_bit_periods : positive;                  -- C_XY2_SYNC_HIGH_BIT_PERIODS = correct framing
  end record;

  constant C_XY2_NO_ERROR_INJECTION : t_xy2_error_injection := (
    word                  => (others => (invert_parity => false, replace_type_bits => false, type_bits => "000")),
    sync_high_bit_periods => C_XY2_SYNC_HIGH_BIT_PERIODS
  );

  -- Configuration record to be assigned in the test harness.
  type t_xy2_bfm_config is record
    num_axes               : natural range 2 to 3; -- 2 (X, Y) or 3 (X, Y, Z)
    status_enabled         : boolean;              -- Status channels in use
    clock_period           : time;                 -- Controller: generated SENDCK period. Scan head: expected period.
    clock_high_time        : time;                 -- Controller: SENDCK high time; change it together with clock_period
    error_injection        : t_xy2_error_injection; -- Controller: error injection for transmits
    default_status         : t_xy2_axis_words;     -- Scan head: status driven in every frame without an armed status
    clock_period_margin    : time;                 -- Scan head: allowed deviation of a measured period from clock_period
    clock_period_severity  : t_alert_level;        -- Scan head: severity of the period and clock-stop check
    setup_time             : time;                 -- Scan head: minimum setup time of sync and the channels before the falling SENDCK edge
    hold_time              : time;                 -- Scan head: minimum hold time after the falling SENDCK edge
    setup_hold_severity    : t_alert_level;        -- Scan head: severity of the setup and hold check
    framing_error_severity : t_alert_level;        -- Scan head: severity when SYNC is high for other than C_XY2_SYNC_HIGH_BIT_PERIODS bits
    gap_severity           : t_alert_level;        -- Scan head: severity when SYNC stays low for more than one bit period
    word_error_severity    : t_alert_level;        -- Scan head: severity of a parity error or an undefined word type
    timeout                : time;                 -- Scan head: longest wait of a receive or expect. Controller: longest wait for a rising SENDCK edge. 0 ns = no timeout
    timeout_severity       : t_alert_level;        -- Severity when the timeout expires
    id_for_bfm             : t_msg_id;             -- Message ID for each transmitted or received frame
    id_for_bfm_wait        : t_msg_id;             -- Message ID while waiting for a frame
  end record;

  constant C_XY2_BFM_CONFIG_DEFAULT : t_xy2_bfm_config := (
    num_axes               => 2,
    status_enabled         => false,
    clock_period           => C_XY2_CLOCK_PERIOD_DEFAULT,
    clock_high_time        => C_XY2_CLOCK_PERIOD_DEFAULT / 2,
    error_injection        => C_XY2_NO_ERROR_INJECTION,
    default_status         => (others => (word_type => RAW, value => (others => '0'))),
    clock_period_margin    => 0 ns,
    clock_period_severity  => ERROR,
    setup_time             => 50 ns,  -- tDS of the XY2-100 timing
    hold_time              => 100 ns, -- tDH of the XY2-100 timing
    setup_hold_severity    => ERROR,
    framing_error_severity => ERROR,
    gap_severity           => ERROR,
    word_error_severity    => ERROR,
    timeout                => C_XY2_TIMEOUT_DEFAULT,
    timeout_severity       => ERROR,
    id_for_bfm             => ID_BFM,
    id_for_bfm_wait        => ID_BFM_WAIT
  );

  --==========================================================================================
  -- BFM procedures
  --==========================================================================================

  ------------------------------------------
  -- init_xy2_if_signals
  ------------------------------------------
  -- Returns an XY2 interface with all signals 'Z', so that only the drivers of the role in use count.
  function init_xy2_if_signals(
    constant dummy : t_void
  ) return t_xy2_if;

  ------------------------------------------
  -- Word constructors
  ------------------------------------------
  -- Position and command values shorter than their field are zero-extended; longer ones raise TB_ERROR.
  -- xy2_position_16: 16-bit position, value 0 to 65535
  impure function xy2_position_16(
    constant value : std_ulogic_vector
  ) return t_xy2_word;

  -- xy2_position_18: 18-bit position, value 0 to 262143
  impure function xy2_position_18(
    constant value : std_ulogic_vector
  ) return t_xy2_word;

  -- xy2_command: 8-bit command code and 8-bit parameter. Use named association (code =>, param =>) to avoid swapping
  -- the two bytes.
  impure function xy2_command(
    constant code  : std_ulogic_vector;
    constant param : std_ulogic_vector
  ) return t_xy2_word;

  -- xy2_raw: the 20 line bits of a word, bit 19 first, sent unchanged. Exactly 20 bits, otherwise TB_ERROR.
  impure function xy2_raw(
    constant bits : std_ulogic_vector
  ) return t_xy2_word;

  -- xy2_axis_words: the words of one frame; z is only used with 3 axes
  function xy2_axis_words(
    constant x : t_xy2_word;
    constant y : t_xy2_word;
    constant z : t_xy2_word := C_XY2_NO_WORD
  ) return t_xy2_axis_words;

  ------------------------------------------
  -- to_string
  ------------------------------------------
  function to_string(
    constant word : t_xy2_word
  ) return string;

  -- Axes with NO_WORD are left out
  function to_string(
    constant words : t_xy2_axis_words
  ) return string;

  -- Axes with NO_WORD are left out
  function to_string(
    constant words : t_xy2_received_axis_words
  ) return string;

  -- Type and value of each received word, as expect and the scoreboard compare them
  function to_axis_words(
    constant received : t_xy2_received_axis_words
  ) return t_xy2_axis_words;

  ------------------------------------------
  -- xy2_controller_transmit
  ------------------------------------------
  -- Sends one frame: the word of each of the config.num_axes axes, framed by SYNC. SENDCK must be running (the
  -- BFM does not drive it). Starts at the next rising SENDCK edge, or at the current one when called at the time of a
  -- rising edge. Changes SYNC and the channels on each rising edge, bit 19 first, and returns at the falling edge where
  -- the scan head samples the last bit, so two calls without delay are back to back. Afterwards SYNC stays '0' and the
  -- channels keep the parity bit until the next transmit. Each wait for a SENDCK edge lasts at most config.timeout,
  -- then an alert with config.timeout_severity. A RAW word is sent as its 20 bits unchanged. config.error_injection is
  -- applied to this frame.
  procedure xy2_controller_transmit(
    constant words        : in    t_xy2_axis_words;
    constant msg          : in    string;
    signal   xy2_if       : inout t_xy2_if;
    constant scope        : in    string           := C_BFM_SCOPE;
    constant msg_id_panel : in    t_msg_id_panel   := shared_msg_id_panel;
    constant config       : in    t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT
  );

  ------------------------------------------
  -- xy2_controller_transmit_and_receive_status
  ------------------------------------------
  -- As xy2_controller_transmit, and returns the status words the scan head sent in the same frame: RAW words with the
  -- 20 bits of each status line in use, sampled on the rising SENDCK edges (status bit n with the SYNC level of forward
  -- bit n). Returns half a bit period later than xy2_controller_transmit, at the rising edge that samples status bit 0;
  -- a transmit called right after it starts at that edge, so the frames are back to back. TB_ERROR, and nothing sent,
  -- with config.status_enabled = false or with config.error_injection.sync_high_bit_periods other than
  -- C_XY2_SYNC_HIGH_BIT_PERIODS (such a frame has no 20-bit status).
  procedure xy2_controller_transmit_and_receive_status(
    constant words        : in    t_xy2_axis_words;
    variable status       : out   t_xy2_received_axis_words;
    constant msg          : in    string;
    signal   xy2_if       : inout t_xy2_if;
    constant scope        : in    string           := C_BFM_SCOPE;
    constant msg_id_panel : in    t_msg_id_panel   := shared_msg_id_panel;
    constant config       : in    t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT
  );

  ------------------------------------------
  -- xy2_scan_head_receive
  ------------------------------------------
  -- Receives one frame: samples SYNC and the channels on falling SENDCK edges and returns the first frame whose
  -- bit 19 is sampled after the call (a word that has already started is skipped). Returns at the falling edge where
  -- the last bit is sampled. Axes beyond config.num_axes are C_XY2_NO_WORD. A word whose type bits and parity match
  -- no type is returned as RAW. A parity error, an undefined type or a bit other than '0'/'1' raises an alert with
  -- config.word_error_severity per axis; SYNC high for other than C_XY2_SYNC_HIGH_BIT_PERIODS bit periods raises an
  -- alert with config.framing_error_severity, and every axis is then RAW with the bits as sampled ('U' if not
  -- sampled). Waits at most config.timeout (0 ns: no timeout) for the frame, then an alert with
  -- config.timeout_severity; terminate_loop = '1' ends the wait.
  -- With config.status_enabled, drives config.default_status (RAW words, otherwise TB_ERROR) on the status lines of the
  -- axes in use, in the frame of the received frame: status bit n on the falling edge where forward bit n is sampled.
  -- When SYNC falls early the rest of the status word is cut off; in a too long frame the lines are '0' after bit 0.
  -- The lines keep the last driven bit until the next status frame.
  -- While it runs, it also checks the lines, each with its own severity in config (NO_ALERT switches a check off):
  -- - clock period: a rising-to-rising SENDCK time shorter than clock_period - clock_period_margin, or no rising edge
  --   within clock_period + clock_period_margin after the last one (or after the call): a stopped clock or a too long
  --   period, reported when the limit has passed, once per stop. A clock that has not started yet (SENDCK unchanged
  --   since time 0) is not checked until its first rising edge;
  -- - setup/hold: SYNC or a channel in use changing less than setup_time before or less than hold_time after a
  --   falling SENDCK edge (the hold window of the edge where the call returns is not checked);
  -- - gap: SYNC low for more than clock_period + clock_period_margin before a word, after SYNC was high (also when
  --   SYNC fell before the call);
  -- - a channel bit other than '0'/'1' gives a RAW word with config.word_error_severity; SYNC other than '0'/'1' in a
  --   frame is a framing error. Status bits are returned as sampled, without an alert.
  -- TB_ERROR, and nothing received, with config.clock_period <= 0 ns or config.clock_period_margin < 0 ns.
  procedure xy2_scan_head_receive(
    variable words          : out   t_xy2_received_axis_words;
    constant msg            : in    string;
    signal   xy2_if         : inout t_xy2_if;
    signal   terminate_loop : in    std_logic;
    constant scope          : in    string           := C_BFM_SCOPE;
    constant msg_id_panel   : in    t_msg_id_panel   := shared_msg_id_panel;
    constant config         : in    t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT
  );

  ------------------------------------------
  -- xy2_scan_head_expect
  ------------------------------------------
  -- Receives frames as xy2_scan_head_receive until one matches words_exp (type and value on the config.num_axes
  -- axes) or max_receptions frames have been received (0 = any number until the timeout); then an alert with
  -- alert_level naming each differing axis. timeout: C_UNDEFINED_TIME = config.timeout, 0 ns = no timeout; at the
  -- timeout an alert with config.timeout_severity. A parity error is reported by its own alert, not as a mismatch.
  -- Drives the status of every received frame as xy2_scan_head_receive. TB_ERROR, and nothing received, with
  -- config.clock_period <= 0 ns or config.clock_period_margin < 0 ns.
  procedure xy2_scan_head_expect(
    constant words_exp      : in    t_xy2_axis_words;
    constant msg            : in    string;
    signal   xy2_if         : inout t_xy2_if;
    signal   terminate_loop : in    std_logic;
    constant max_receptions : in    natural          := 1;
    constant timeout        : in    time             := C_UNDEFINED_TIME;
    constant alert_level    : in    t_alert_level    := ERROR;
    constant scope          : in    string           := C_BFM_SCOPE;
    constant msg_id_panel   : in    t_msg_id_panel   := shared_msg_id_panel;
    constant config         : in    t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT
  );

  ------------------------------------------
  -- xy2_scan_head_transmit_status
  ------------------------------------------
  -- Drives status (RAW words) on the status lines of the axes in use in one status frame, with the timing of
  -- xy2_scan_head_receive, but without sampling the forward words and without any check. The frame is the one whose
  -- bit 19 is sampled at the current time when called at the time of that falling SENDCK edge, otherwise the first
  -- one whose bit 19 is sampled after the call; a caller can therefore choose the status at the start of the frame.
  -- Returns at the falling edge where the last bit is sampled; the lines keep the last driven bit until the next status
  -- frame. Each wait for a SENDCK edge ends at config.timeout after the call (0 ns: no timeout), then an alert with
  -- config.timeout_severity; terminate_loop = '1' ends the wait for the frame. TB_ERROR, and nothing driven, with
  -- config.status_enabled = false, config.clock_period <= 0 ns, config.clock_period_margin < 0 ns or a status word
  -- other than RAW on an axis in use.
  procedure xy2_scan_head_transmit_status(
    constant status         : in    t_xy2_axis_words;
    constant msg            : in    string;
    signal   xy2_if         : inout t_xy2_if;
    signal   terminate_loop : in    std_logic;
    constant scope          : in    string           := C_BFM_SCOPE;
    constant msg_id_panel   : in    t_msg_id_panel   := shared_msg_id_panel;
    constant config         : in    t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT
  );

end package xy2_bfm_pkg;

--==========================================================================================
--==========================================================================================
package body xy2_bfm_pkg is

  function init_xy2_if_signals(
    constant dummy : t_void
  ) return t_xy2_if is
    variable v_if : t_xy2_if;
  begin
    v_if.sendck    := 'Z';
    v_if.sync      := 'Z';
    v_if.channel_x := 'Z';
    v_if.channel_y := 'Z';
    v_if.channel_z := 'Z';
    v_if.x_stat    := 'Z';
    v_if.y_stat    := 'Z';
    v_if.z_stat    := 'Z';
    return v_if;
  end function init_xy2_if_signals;

  --==========================================================================================
  -- Private constants and helpers
  --==========================================================================================
  constant C_POSITION_16_WIDTH     : positive := 16;
  constant C_POSITION_18_WIDTH     : positive := 18;
  constant C_COMMAND_FIELD_WIDTH   : positive := 8;  -- command code and parameter
  constant C_COMMAND_WIDTH         : positive := 2 * C_COMMAND_FIELD_WIDTH;
  constant C_TYPE_BITS_POSITION_16 : std_ulogic_vector(2 downto 0) := "001";
  constant C_TYPE_BITS_COMMAND     : std_ulogic_vector(2 downto 0) := "111";
  constant C_PARITY_BIT            : natural := 0;
  constant C_NO_WORD_ERROR         : t_xy2_word_error := C_XY2_NO_ERROR_INJECTION.word(AXIS_X);
  constant C_FIRST_BIT             : natural := C_XY2_WORD_LENGTH - 1;
  constant C_TYPE_BITS_LOW         : natural := C_FIRST_BIT - C_TYPE_BITS_POSITION_16'length + 1; -- lowest of the type bits

  subtype t_line_bits is std_ulogic_vector(C_XY2_WORD_LENGTH - 1 downto 0);
  type t_line_bits_array is array (t_xy2_axis) of t_line_bits;

  type t_receive_outcome is (RECEIVED, TIMED_OUT, TERMINATED);

  function axis_name(
    constant axis : t_xy2_axis
  ) return string is
  begin
    case axis is
      when AXIS_X => return "X";
      when AXIS_Y => return "Y";
      when AXIS_Z => return "Z";
    end case;
  end function axis_name;

  -- Axis in use with num_axes axes
  function is_active(
    constant axis     : t_xy2_axis;
    constant num_axes : natural
  ) return boolean is
  begin
    return t_xy2_axis'pos(axis) < num_axes;
  end function is_active;

  function is_binary(
    constant bits : std_ulogic_vector
  ) return boolean is
  begin
    for i in bits'range loop
      if bits(i) /= '0' and bits(i) /= '1' then
        return false;
      end if;
    end loop;
    return true;
  end function is_binary;

  -- A word with the value right-aligned; TB_ERROR if the value is longer than the field
  impure function make_word(
    constant word_type : t_xy2_word_type;
    constant value     : std_ulogic_vector;
    constant width     : positive;
    constant name      : string
  ) return t_xy2_word is
    constant C_VALUE : std_ulogic_vector(value'length - 1 downto 0) := value;
    variable v_word  : t_xy2_word := (word_type => word_type, value => (others => '0'));
  begin
    if C_VALUE'length > width then
      tb_error(name & "() value " & to_string(C_VALUE, HEX, AS_IS, INCL_RADIX) & " is " & to_string(C_VALUE'length) &
               " bits long, the field has " & to_string(width) & " bits.", C_BFM_SCOPE);
      return C_XY2_NO_WORD;
    end if;
    v_word.value(C_VALUE'range) := C_VALUE;
    return v_word;
  end function make_word;

  -- The 20 line bits of a word, bit 19 first, with an injected word error. Parity over the bits sent (19..1): odd for
  -- 18-bit positions, even otherwise; then inverted if error.invert_parity.
  function encode(
    constant word  : t_xy2_word;
    constant error : t_xy2_word_error
  ) return t_line_bits is
    variable v_bits : t_line_bits;
  begin
    case word.word_type is
      when POSITION_16 => v_bits := C_TYPE_BITS_POSITION_16 & word.value(C_POSITION_16_WIDTH - 1 downto 0) & '0';
      when POSITION_18 => v_bits := '1' & word.value(C_POSITION_18_WIDTH - 1 downto 0) & '0';
      when COMMAND     => v_bits := C_TYPE_BITS_COMMAND & word.value(C_COMMAND_WIDTH - 1 downto 0) & '0';
      when RAW         => return word.value;
      when NO_WORD     => return (others => '0');
    end case;
    if error.replace_type_bits then
      if word.word_type = POSITION_18 then
        v_bits(C_FIRST_BIT) := error.type_bits(error.type_bits'high);
      else
        v_bits(C_FIRST_BIT downto C_TYPE_BITS_LOW) := error.type_bits;
      end if;
    end if;
    v_bits(C_PARITY_BIT) := xor v_bits(C_FIRST_BIT downto C_PARITY_BIT + 1);
    if word.word_type = POSITION_18 then
      v_bits(C_PARITY_BIT) := not v_bits(C_PARITY_BIT);
    end if;
    if error.invert_parity then
      v_bits(C_PARITY_BIT) := not v_bits(C_PARITY_BIT);
    end if;
    return v_bits;
  end function encode;

  -- The word that line bits form. Type bits and parity that match no type, and bits other than '0'/'1', give RAW.
  function decode(
    constant bits : t_line_bits
  ) return t_xy2_received_word is
    variable v_received  : t_xy2_received_word := C_XY2_NO_RECEIVED_WORD;
    variable v_even      : boolean;
  begin
    v_received.line_bits := bits;
    if not is_binary(bits) then
      v_received.word := (word_type => RAW, value => bits);
      return v_received;
    end if;
    v_even := (xor bits) = '0';
    if bits(C_FIRST_BIT downto C_TYPE_BITS_LOW) = C_TYPE_BITS_POSITION_16 then
      v_received.word.word_type                                := POSITION_16;
      v_received.word.value(C_POSITION_16_WIDTH - 1 downto 0)  := bits(C_POSITION_16_WIDTH downto C_PARITY_BIT + 1);
      v_received.parity_error                                  := not v_even;
    elsif bits(C_FIRST_BIT) = '1' then
      if bits(C_FIRST_BIT downto C_TYPE_BITS_LOW) = C_TYPE_BITS_COMMAND and v_even then
        v_received.word.word_type                                         := COMMAND;
        v_received.word.value(C_COMMAND_WIDTH - 1 downto 0)     := bits(C_COMMAND_WIDTH downto C_PARITY_BIT + 1);
      else
        v_received.word.word_type                                := POSITION_18;
        v_received.word.value(C_POSITION_18_WIDTH - 1 downto 0)  := bits(C_POSITION_18_WIDTH downto C_PARITY_BIT + 1);
        v_received.parity_error                                  := v_even;
      end if;
    else
      v_received.word := (word_type => RAW, value => bits);
    end if;
    return v_received;
  end function decode;

  -- TB_ERROR for NO_WORD on an axis in use and for a word on an axis beyond config.num_axes
  impure function words_are_valid(
    constant words     : t_xy2_axis_words;
    constant num_axes  : natural;
    constant proc_call : string;
    constant msg       : string;
    constant scope     : string
  ) return boolean is
    variable v_valid : boolean := true;
  begin
    for axis in t_xy2_axis loop
      if is_active(axis, num_axes) and words(axis).word_type = NO_WORD then
        tb_error(proc_call & "=> NO_WORD on axis " & axis_name(axis) & ", which is in use with " & to_string(num_axes) &
                 " axes." & add_msg_delimiter(msg), scope);
        v_valid := false;
      elsif not is_active(axis, num_axes) and words(axis).word_type /= NO_WORD then
        tb_error(proc_call & "=> A word on axis " & axis_name(axis) & ", which is not in use with " & to_string(num_axes) &
                 " axes." & add_msg_delimiter(msg), scope);
        v_valid := false;
      end if;
    end loop;
    return v_valid;
  end function words_are_valid;

  procedure drive_channel(
    signal   xy2_if : inout t_xy2_if;
    constant axis   : in    t_xy2_axis;
    constant value  : in    std_ulogic
  ) is
  begin
    case axis is
      when AXIS_X => xy2_if.channel_x <= value;
      when AXIS_Y => xy2_if.channel_y <= value;
      when AXIS_Z => xy2_if.channel_z <= value;
    end case;
  end procedure drive_channel;

  function channel_value(
    constant xy2_if : t_xy2_if;
    constant axis   : t_xy2_axis
  ) return std_ulogic is
  begin
    case axis is
      when AXIS_X => return xy2_if.channel_x;
      when AXIS_Y => return xy2_if.channel_y;
      when AXIS_Z => return xy2_if.channel_z;
    end case;
  end function channel_value;

  procedure drive_status(
    signal   xy2_if : inout t_xy2_if;
    constant axis   : in    t_xy2_axis;
    constant value  : in    std_ulogic
  ) is
  begin
    case axis is
      when AXIS_X => xy2_if.x_stat <= value;
      when AXIS_Y => xy2_if.y_stat <= value;
      when AXIS_Z => xy2_if.z_stat <= value;
    end case;
  end procedure drive_status;

  function status_value(
    constant xy2_if : t_xy2_if;
    constant axis   : t_xy2_axis
  ) return std_ulogic is
  begin
    case axis is
      when AXIS_X => return xy2_if.x_stat;
      when AXIS_Y => return xy2_if.y_stat;
      when AXIS_Z => return xy2_if.z_stat;
    end case;
  end function status_value;

  -- TB_ERROR for a status word other than RAW on an axis in use; name is the status as the caller knows it
  impure function status_is_valid(
    constant status    : t_xy2_axis_words;
    constant name      : string;
    constant num_axes  : natural;
    constant proc_call : string;
    constant msg       : string;
    constant scope     : string
  ) return boolean is
    variable v_valid : boolean := true;
  begin
    for axis in t_xy2_axis loop
      if is_active(axis, num_axes) and status(axis).word_type /= RAW then
        tb_error(proc_call & "=> " & name & " on axis " & axis_name(axis) & " is " &
                 to_upper(t_xy2_word_type'image(status(axis).word_type)) & ", status words are RAW." &
                 add_msg_delimiter(msg), scope);
        v_valid := false;
      end if;
    end loop;
    return v_valid;
  end function status_is_valid;

  -- The default status is checked only when it is driven
  impure function default_status_is_valid(
    constant config    : t_xy2_bfm_config;
    constant proc_call : string;
    constant msg       : string;
    constant scope     : string
  ) return boolean is
  begin
    return not config.status_enabled or
           status_is_valid(config.default_status, "config.default_status", config.num_axes, proc_call, msg, scope);
  end function default_status_is_valid;

  -- clock_period and clock_period_margin, which the scan-head procedures use to find a frame and to check the timing
  impure function clock_config_is_valid(
    constant config    : t_xy2_bfm_config;
    constant proc_call : string;
    constant msg       : string;
    constant scope     : string
  ) return boolean is
  begin
    if config.clock_period <= 0 ns or config.clock_period_margin < 0 ns then
      tb_error(proc_call & "=> config.clock_period must be > 0 ns and config.clock_period_margin >= 0 ns, are " &
               to_string(config.clock_period, ns) & " and " & to_string(config.clock_period_margin, ns) &
               "; call ignored." & add_msg_delimiter(msg), scope);
      return false;
    end if;
    return true;
  end function clock_config_is_valid;

  -- The status bit the scan head drives at sample number sample of a frame: bit 19 first, '0' after bit 0
  function status_bit(
    constant status : t_xy2_word;
    constant sample : natural
  ) return std_ulogic is
  begin
    if sample > C_FIRST_BIT then
      return '0';
    end if;
    return status.value(C_FIRST_BIT - sample);
  end function status_bit;

  -- Samples status bit frame_bit of every axis
  procedure sample_status(
    variable bits      : inout t_line_bits_array;
    signal   xy2_if    : in    t_xy2_if;
    constant frame_bit : in    natural
  ) is
  begin
    for axis in t_xy2_axis loop
      bits(axis)(C_FIRST_BIT - frame_bit) := status_value(xy2_if, axis);
    end loop;
  end procedure sample_status;

  -- Sampled line bits as received words without decoding (status words, frames with a framing error): RAW on the axes
  -- in use, NO_WORD beyond
  function raw_words(
    constant bits     : t_line_bits_array;
    constant num_axes : natural
  ) return t_xy2_received_axis_words is
    variable v_words : t_xy2_received_axis_words := (others => C_XY2_NO_RECEIVED_WORD);
  begin
    for axis in t_xy2_axis loop
      if is_active(axis, num_axes) then
        v_words(axis) := (word => (word_type => RAW, value => bits(axis)), line_bits => bits(axis), parity_error => false);
      end if;
    end loop;
    return v_words;
  end function raw_words;

  -- A rising SENDCK edge at the current time: a transmit called here starts at this edge
  function at_rising_edge(
    signal xy2_if : in t_xy2_if
  ) return boolean is
  begin
    return to_x01(xy2_if.sendck) = '1' and xy2_if.sendck'last_event = 0 ns;
  end function at_rising_edge;

  -- A falling SENDCK edge at the current time that samples bit 19: SYNC has risen since the previous sample
  function at_frame_start(
    signal   xy2_if : in t_xy2_if;
    constant config : in t_xy2_bfm_config
  ) return boolean is
  begin
    return to_x01(xy2_if.sendck) = '0' and xy2_if.sendck'last_event = 0 ns and
           to_x01(xy2_if.sync) = '1' and xy2_if.sync'last_event < config.clock_period;
  end function at_frame_start;

  -- now + timeout; time'high for timeout 0 ns (no limit)
  impure function deadline_after(
    constant timeout : time
  ) return time is
  begin
    if timeout = 0 ns then
      return time'high;
    end if;
    return now + timeout;
  end function deadline_after;

  -- Waits for a rising (level '1') or falling (level '0') SENDCK edge until the deadline. found = false if none came.
  procedure wait_for_sendck_edge(
    constant level    : in  std_ulogic;
    signal   xy2_if   : in  t_xy2_if;
    constant deadline : in  time;
    variable found    : out boolean
  ) is
  begin
    wait until xy2_if.sendck'event and to_x01(xy2_if.sendck) = level for deadline - now;
    found := xy2_if.sendck'event and to_x01(xy2_if.sendck) = level;
  end procedure wait_for_sendck_edge;

  -- ", <axis>: <text>" for each axis in use where the received word differs from the expected one
  function mismatch_entry(
    constant received : t_xy2_received_axis_words;
    constant expected : t_xy2_axis_words;
    constant axis     : t_xy2_axis
  ) return string is
  begin
    if received(axis).word = expected(axis) then
      return "";
    end if;
    return ", " & axis_name(axis) & ": expected " & to_string(expected(axis)) & ", received " & to_string(received(axis).word);
  end function mismatch_entry;

  -- The differing axes, e.g. "X: expected POSITION_16 x"0001", received POSITION_16 x"0002"", or "" if all match
  function mismatch_text(
    constant received : t_xy2_received_axis_words;
    constant expected : t_xy2_axis_words
  ) return string is
    constant C_ENTRIES : string := mismatch_entry(received, expected, AXIS_X) & mismatch_entry(received, expected, AXIS_Y) &
                                   mismatch_entry(received, expected, AXIS_Z);
  begin
    if C_ENTRIES'length = 0 then
      return "";
    end if;
    return C_ENTRIES(C_ENTRIES'low + 2 to C_ENTRIES'high); -- without the leading ", "
  end function mismatch_text;

  -- What the scan-head checks remember between SENDCK edges
  type t_line_checks is record
    last_rise       : time;    -- last rising SENDCK edge, or the call if SENDCK was not high then
    last_rise_known : boolean; -- last_rise is an edge, so the next period can be measured
    clock_started   : boolean; -- SENDCK has changed: before the call or since; the clock-stop check runs only then
    clock_stopped   : boolean; -- the clock-stop alert was raised; cleared by the next rising edge
    last_fall       : time;    -- last falling SENDCK edge, whose hold window is checked at last_fall + hold_time
    hold_pending    : boolean;
    setup_violated  : boolean; -- the setup check at last_fall failed; the hold check of that edge is skipped
    sync_fall       : time;    -- last falling SYNC transition after a frame
    after_frame     : boolean; -- SYNC was high before sync_fall
  end record;

  -- Time since SYNC or a channel of an axis in use last changed; time'high if none ever changed
  function time_since_line_change(
    signal   xy2_if   : in t_xy2_if;
    constant num_axes : in natural
  ) return time is
    variable v_since : time := xy2_if.sync'last_event;
  begin
    if is_active(AXIS_X, num_axes) then
      v_since := minimum(v_since, xy2_if.channel_x'last_event);
    end if;
    if is_active(AXIS_Y, num_axes) then
      v_since := minimum(v_since, xy2_if.channel_y'last_event);
    end if;
    if is_active(AXIS_Z, num_axes) then
      v_since := minimum(v_since, xy2_if.channel_z'last_event);
    end if;
    return v_since;
  end function time_since_line_change;

  -- Remembers a falling SYNC transition that ended a frame, for the gap check. 'last_event is time'high until a signal's
  -- first event, so the guard keeps now - 'last_event in range.
  procedure track_sync_fall(
    variable checks : inout t_line_checks;
    signal   xy2_if : in    t_xy2_if
  ) is
  begin
    if to_x01(xy2_if.sync) = '0' and to_x01(xy2_if.sync'last_value) = '1' and xy2_if.sync'last_event <= now then
      checks.sync_fall   := now - xy2_if.sync'last_event;
      checks.after_frame := true;
    end if;
  end procedure track_sync_fall;

  -- The state at the call, from the signal attributes: the last SENDCK edge before the call counts
  procedure init_line_checks(
    variable checks : out t_line_checks;
    signal   xy2_if : in  t_xy2_if;
    constant config : in  t_xy2_bfm_config
  ) is
    variable v_checks : t_line_checks := (last_rise => now, last_rise_known => false, clock_started => false,
                                          clock_stopped => false, last_fall => now, hold_pending => false,
                                          setup_violated => false, sync_fall => now, after_frame => false);
  begin
    -- only real edges: 'last_event is time'high before the first event, and at time 0 SENDCK may go from 'U' or 'Z'
    -- to '0'
    if xy2_if.sendck'last_event <= now and to_x01(xy2_if.sendck'last_value) /= to_x01(xy2_if.sendck) and
       to_x01(xy2_if.sendck'last_value) /= 'X' then
      v_checks.clock_started := true;
      if to_x01(xy2_if.sendck) = '1' then
        v_checks.last_rise       := now - xy2_if.sendck'last_event;
        v_checks.last_rise_known := true;
      elsif to_x01(xy2_if.sendck) = '0' then
        v_checks.last_fall    := now - xy2_if.sendck'last_event;
        v_checks.hold_pending := config.hold_time > 0 ns;
      end if;
    end if;
    checks := v_checks;
  end procedure init_line_checks;

  -- Hold check of the last falling edge, once its hold window has passed, or at the next falling edge (at_next_fall)
  -- if the window is longer than the clock period
  procedure check_hold(
    variable checks       : inout t_line_checks;
    signal   xy2_if       : in    t_xy2_if;
    constant at_next_fall : in    boolean;
    constant proc_call    : in    string;
    constant msg          : in    string;
    constant scope        : in    string;
    constant config       : in    t_xy2_bfm_config
  ) is
    constant C_SINCE  : time := time_since_line_change(xy2_if, config.num_axes);
    variable v_change : time;
  begin
    if not checks.hold_pending or (now < checks.last_fall + config.hold_time and not at_next_fall) then
      return;
    end if;
    checks.hold_pending := false;
    if C_SINCE > now or checks.setup_violated then
      return;
    end if;
    -- a change at the time of the next falling edge belongs to its setup check
    v_change := now - C_SINCE;
    if v_change >= checks.last_fall and v_change < checks.last_fall + config.hold_time and v_change < now then
      alert(config.setup_hold_severity, proc_call & "=> Hold time violation: SYNC or a channel changed " &
            to_string(v_change - checks.last_fall, ns) & " after the falling SENDCK edge, hold_time is " &
            to_string(config.hold_time, ns) & "." & add_msg_delimiter(msg), scope);
    end if;
  end procedure check_hold;

  -- Setup check at a falling edge; then the hold window of this edge starts
  procedure check_setup(
    variable checks    : inout t_line_checks;
    signal   xy2_if    : in    t_xy2_if;
    constant proc_call : in    string;
    constant msg       : in    string;
    constant scope     : in    string;
    constant config    : in    t_xy2_bfm_config
  ) is
    constant C_SINCE : time := time_since_line_change(xy2_if, config.num_axes);
  begin
    checks.setup_violated := C_SINCE < config.setup_time;
    if checks.setup_violated then
      alert(config.setup_hold_severity, proc_call & "=> Setup time violation: SYNC or a channel changed " &
            to_string(C_SINCE, ns) & " before the falling SENDCK edge, setup_time is " & to_string(config.setup_time, ns) &
            "." & add_msg_delimiter(msg), scope);
    end if;
    checks.last_fall    := now;
    checks.hold_pending := config.hold_time > 0 ns;
  end procedure check_setup;

  -- Period check at a rising edge. A too long period has been reported by check_clock_stop when its limit passed, so
  -- only the lower limit is checked here.
  procedure check_period(
    variable checks    : inout t_line_checks;
    constant proc_call : in    string;
    constant msg       : in    string;
    constant scope     : in    string;
    constant config    : in    t_xy2_bfm_config
  ) is
    constant C_PERIOD : time := now - checks.last_rise;
  begin
    if checks.last_rise_known and C_PERIOD < config.clock_period - config.clock_period_margin then
      alert(config.clock_period_severity, proc_call & "=> SENDCK period too short: " & to_string(C_PERIOD, ns) & ", expected " &
            to_string(config.clock_period, ns) & " +/- " & to_string(config.clock_period_margin, ns) & "." &
            add_msg_delimiter(msg), scope);
    end if;
    checks.last_rise       := now;
    checks.last_rise_known := true;
    checks.clock_started   := true;
    checks.clock_stopped   := false;
  end procedure check_period;

  -- The latest time for the next rising edge; later than that the clock has stopped
  function clock_stop_limit(
    constant checks : t_line_checks;
    constant config : t_xy2_bfm_config
  ) return time is
  begin
    return checks.last_rise + config.clock_period + config.clock_period_margin;
  end function clock_stop_limit;

  -- Clock-stop alert once no rising edge came by the limit; once per stop
  procedure check_clock_stop(
    variable checks    : inout t_line_checks;
    constant proc_call : in    string;
    constant msg       : in    string;
    constant scope     : in    string;
    constant config    : in    t_xy2_bfm_config
  ) is
  begin
    if checks.clock_started and not checks.clock_stopped and now > clock_stop_limit(checks, config) then
      alert(config.clock_period_severity, proc_call & "=> SENDCK stopped or period too long: no rising edge within " &
            to_string(config.clock_period + config.clock_period_margin, ns) & " (clock_period " &
            to_string(config.clock_period, ns) & " + clock_period_margin)." & add_msg_delimiter(msg), scope);
      checks.clock_stopped := true;
    end if;
  end procedure check_clock_stop;

  -- The next time a check is due without a SENDCK edge: the deadline, the end of a hold window, or just after the
  -- clock-stop limit (one resolution step later, so that a rising edge exactly at the limit is seen first)
  function next_check_time(
    constant checks   : t_line_checks;
    constant deadline : time;
    constant config   : t_xy2_bfm_config
  ) return time is
    variable v_time : time := deadline;
  begin
    if checks.hold_pending then
      v_time := minimum(v_time, checks.last_fall + config.hold_time);
    end if;
    if checks.clock_started and not checks.clock_stopped then
      v_time := minimum(v_time, clock_stop_limit(checks, config) + std.env.resolution_limit);
    end if;
    return v_time;
  end function next_check_time;

  -- Gap check at bit 19: SYNC low for more than one bit period since the frame before
  procedure check_gap(
    constant checks    : in t_line_checks;
    signal   xy2_if    : in t_xy2_if;
    constant proc_call : in string;
    constant msg       : in string;
    constant scope     : in string;
    constant config    : in t_xy2_bfm_config
  ) is
    constant C_SYNC_LOW : time := now - xy2_if.sync'last_event - checks.sync_fall;
  begin
    if checks.after_frame and C_SYNC_LOW > config.clock_period + config.clock_period_margin then
      alert(config.gap_severity, proc_call & "=> Gap before this word: SYNC low for " & to_string(C_SYNC_LOW, ns) &
            ", back to back is one bit period (" & to_string(config.clock_period, ns) & ")." & add_msg_delimiter(msg), scope);
    end if;
  end procedure check_gap;

  -- One frame from the first bit 19 sampled after the call, until the deadline. A rising SYNC since the previous
  -- sample marks bit 19: SYNC changes on the rising edge, so at the sampling edge it has been high for less than a
  -- bit period. The frame ends at the first sample with SYNC low. Raises the word-error and framing alerts, and while
  -- it runs the clock period, clock-stop, setup/hold and gap alerts. With config.status_enabled, drives
  -- config.default_status on the status lines of the axes in use, one bit per sample.
  procedure receive_frame(
    variable words          : out   t_xy2_received_axis_words;
    variable outcome        : out   t_receive_outcome;
    signal   xy2_if         : inout t_xy2_if;
    signal   terminate_loop : in    std_logic;
    constant deadline       : in    time;
    constant proc_call      : in    string;
    constant msg            : in    string;
    constant scope          : in    string;
    constant config         : in    t_xy2_bfm_config
  ) is
    variable v_checks      : t_line_checks;
    variable v_in_frame    : boolean           := false;
    variable v_sync_valid  : boolean           := true; -- SYNC sampled only as '0'/'1' in the frame
    variable v_bits        : t_line_bits_array := (others => (others => 'U'));
    variable v_num_samples : natural           := 0;
    variable v_sync_high   : natural           := 0;
    variable v_word        : t_xy2_received_word;
  begin
    words := (others => C_XY2_NO_RECEIVED_WORD);
    init_line_checks(v_checks, xy2_if, config);
    -- Each SENDCK edge until the frame has ended. terminate_loop ends only the wait for bit 19; a started frame is
    -- completed unless the deadline passes first (e.g. SYNC stuck high or SENDCK stopped).
    loop
      wait until rising_edge(xy2_if.sendck) or falling_edge(xy2_if.sendck) or terminate_loop = '1'
        for next_check_time(v_checks, deadline, config) - now;
      track_sync_fall(v_checks, xy2_if);
      if rising_edge(xy2_if.sendck) then
        check_hold(v_checks, xy2_if, at_next_fall => false, proc_call => proc_call, msg => msg, scope => scope, config => config);
        check_period(v_checks, proc_call, msg, scope, config);
      elsif falling_edge(xy2_if.sendck) then
        check_hold(v_checks, xy2_if, at_next_fall => true, proc_call => proc_call, msg => msg, scope => scope, config => config);
        check_setup(v_checks, xy2_if, proc_call, msg, scope, config);
        if not v_in_frame and at_frame_start(xy2_if, config) then
          check_gap(v_checks, xy2_if, proc_call, msg, scope, config);
          v_in_frame := true;
        end if;
        -- Status bit n is driven at the sample of forward bit n, so the controller samples it on the next rising edge
        if v_in_frame then
          if v_num_samples < C_XY2_WORD_LENGTH then
            for axis in t_xy2_axis loop
              v_bits(axis)(C_FIRST_BIT - v_num_samples) := channel_value(xy2_if, axis);
            end loop;
          end if;
          if config.status_enabled then
            for axis in t_xy2_axis loop
              if is_active(axis, config.num_axes) then
                drive_status(xy2_if, axis, status_bit(config.default_status(axis), v_num_samples));
              end if;
            end loop;
          end if;
          v_num_samples := v_num_samples + 1;
          v_sync_valid  := v_sync_valid and is_binary((0 => xy2_if.sync));
          exit when to_x01(xy2_if.sync) /= '1';
          v_sync_high := v_sync_high + 1;
        end if;
      else
        check_hold(v_checks, xy2_if, at_next_fall => false, proc_call => proc_call, msg => msg, scope => scope, config => config);
        check_clock_stop(v_checks, proc_call, msg, scope, config);
        if terminate_loop = '1' and not v_in_frame then
          outcome := TERMINATED;
          return;
        elsif now >= deadline then
          outcome := TIMED_OUT;
          return;
        end if;
      end if;
    end loop;
    outcome := RECEIVED;
    if v_sync_high /= C_XY2_SYNC_HIGH_BIT_PERIODS or not v_sync_valid then
      if v_sync_valid then
        alert(config.framing_error_severity, proc_call & "=> Framing error: SYNC high for " & to_string(v_sync_high) &
              " bit periods, expected " & to_string(C_XY2_SYNC_HIGH_BIT_PERIODS) & "." & add_msg_delimiter(msg), scope);
      else
        alert(config.framing_error_severity, proc_call & "=> Framing error: SYNC sampled as '" & to_string(xy2_if.sync) &
              "' after " & to_string(v_sync_high) & " bit periods high." & add_msg_delimiter(msg), scope);
      end if;
      words := raw_words(v_bits, config.num_axes);
      return;
    end if;
    for axis in t_xy2_axis loop
      if is_active(axis, config.num_axes) then
        v_word      := decode(v_bits(axis));
        words(axis) := v_word;
        if v_word.parity_error then
          alert(config.word_error_severity, proc_call & "=> Parity error on axis " & axis_name(axis) & ": " &
                to_string(v_word.word) & ", line bits " & to_string(v_word.line_bits, BIN, AS_IS, INCL_RADIX) & "." &
                add_msg_delimiter(msg), scope);
        elsif not is_binary(v_word.line_bits) then
          alert(config.word_error_severity, proc_call & "=> Invalid line level on axis " & axis_name(axis) & ": line bits " &
                to_string(v_word.line_bits, BIN, AS_IS, INCL_RADIX) & "." & add_msg_delimiter(msg), scope);
        elsif v_word.word.word_type = RAW then
          alert(config.word_error_severity, proc_call & "=> Undefined word on axis " & axis_name(axis) & ": line bits " &
                to_string(v_word.line_bits, BIN, AS_IS, INCL_RADIX) & "." & add_msg_delimiter(msg), scope);
        end if;
      end if;
    end loop;
  end procedure receive_frame;

  -- Appended to the completion log of a transmit
  function injection_note(
    constant config : t_xy2_bfm_config
  ) return string is
  begin
    if config.error_injection = C_XY2_NO_ERROR_INJECTION then
      return "";
    end if;
    return " with error injection";
  end function injection_note;

  -- One frame, from the rising SENDCK edge at the current time if there is one, else from the next one. With
  -- receive_status, also samples the status lines of the axes in use on the rising edges (status bit n with the SYNC
  -- level of forward bit n) and returns at the rising edge after the frame, where status bit 0 is sampled.
  -- completed = false if the words are invalid or a SENDCK edge did not come.
  procedure transmit_frame(
    constant words          : in    t_xy2_axis_words;
    constant receive_status : in    boolean;
    variable status         : out   t_xy2_received_axis_words;
    variable completed      : out   boolean;
    signal   xy2_if         : inout t_xy2_if;
    constant proc_call      : in    string;
    constant msg            : in    string;
    constant scope          : in    string;
    constant config         : in    t_xy2_bfm_config
  ) is
    constant C_ERRORS       : t_xy2_error_injection := config.error_injection;
    constant C_SYNC_HIGH    : positive := C_ERRORS.sync_high_bit_periods;
    constant C_NO_CLOCK_MSG : string := proc_call & "=> Failed. SENDCK not running: no edge within " &
                                        to_string(config.timeout, ns) & "." & add_msg_delimiter(msg);
    variable v_bits         : t_line_bits_array;
    variable v_status_bits  : t_line_bits_array := (others => (others => 'U'));
    variable v_found        : boolean := true;  -- false once a SENDCK edge did not come
    variable v_bit          : std_ulogic;
  begin
    completed := false;
    status    := (others => C_XY2_NO_RECEIVED_WORD);
    if not words_are_valid(words, config.num_axes, proc_call, msg, scope) then
      return;
    end if;
    for axis in t_xy2_axis loop
      if words(axis).word_type = RAW and C_ERRORS.word(axis) /= C_NO_WORD_ERROR then
        tb_error(proc_call & "=> Word error injection on axis " & axis_name(axis) & ", which carries a RAW word." &
                 add_msg_delimiter(msg), scope);
        return;
      end if;
      v_bits(axis) := encode(words(axis), C_ERRORS.word(axis));
    end loop;
    -- SYNC high for C_SYNC_HIGH bit periods, then low for one; the channels carry the word from bit 19 downward,
    -- cut off or followed by '0' bits when the frame is not 20 bits long
    for frame_bit in 0 to C_SYNC_HIGH loop
      if frame_bit > 0 or not at_rising_edge(xy2_if) then
        wait_for_sendck_edge('1', xy2_if, deadline_after(config.timeout), v_found);
        exit when not v_found;
      end if;
      if receive_status and frame_bit > 0 then
        sample_status(v_status_bits, xy2_if, frame_bit - 1);
      end if;
      if frame_bit < C_SYNC_HIGH then
        xy2_if.sync <= '1';
      else
        xy2_if.sync <= '0';
      end if;
      for axis in t_xy2_axis loop
        if is_active(axis, config.num_axes) then
          v_bit := '0';
          if frame_bit <= C_FIRST_BIT then
            v_bit := v_bits(axis)(C_FIRST_BIT - frame_bit);
          end if;
          drive_channel(xy2_if, axis, v_bit);
        end if;
      end loop;
    end loop;
    -- The scan head samples the last bit here
    if v_found then
      wait_for_sendck_edge('0', xy2_if, deadline_after(config.timeout), v_found);
    end if;
    -- and changes status bit 0, which is sampled on the next rising edge
    if v_found and receive_status then
      wait_for_sendck_edge('1', xy2_if, deadline_after(config.timeout), v_found);
      if v_found then
        sample_status(v_status_bits, xy2_if, C_FIRST_BIT);
      end if;
    end if;
    if receive_status then
      status := raw_words(v_status_bits, config.num_axes);
    end if;
    if not v_found then
      alert(config.timeout_severity, C_NO_CLOCK_MSG, scope);
      return;
    end if;
    completed := true;
  end procedure transmit_frame;

  --==========================================================================================
  -- Word constructors
  --==========================================================================================
  impure function xy2_position_16(
    constant value : std_ulogic_vector
  ) return t_xy2_word is
  begin
    return make_word(POSITION_16, value, C_POSITION_16_WIDTH, "xy2_position_16");
  end function xy2_position_16;

  impure function xy2_position_18(
    constant value : std_ulogic_vector
  ) return t_xy2_word is
  begin
    return make_word(POSITION_18, value, C_POSITION_18_WIDTH, "xy2_position_18");
  end function xy2_position_18;

  impure function xy2_command(
    constant code  : std_ulogic_vector;
    constant param : std_ulogic_vector
  ) return t_xy2_word is
    constant C_CODE  : t_xy2_word := make_word(COMMAND, code, C_COMMAND_FIELD_WIDTH, "xy2_command");
    constant C_PARAM : t_xy2_word := make_word(COMMAND, param, C_COMMAND_FIELD_WIDTH, "xy2_command");
    variable v_word  : t_xy2_word := (word_type => COMMAND, value => (others => '0'));
  begin
    if C_CODE.word_type = NO_WORD or C_PARAM.word_type = NO_WORD then
      return C_XY2_NO_WORD;
    end if;
    v_word.value(C_COMMAND_WIDTH - 1 downto C_COMMAND_FIELD_WIDTH) := C_CODE.value(C_COMMAND_FIELD_WIDTH - 1 downto 0);
    v_word.value(C_COMMAND_FIELD_WIDTH - 1 downto 0)                         := C_PARAM.value(C_COMMAND_FIELD_WIDTH - 1 downto 0);
    return v_word;
  end function xy2_command;

  impure function xy2_raw(
    constant bits : std_ulogic_vector
  ) return t_xy2_word is
  begin
    if bits'length /= C_XY2_WORD_LENGTH then
      tb_error("xy2_raw() bits are " & to_string(bits'length) & " bits long, a word has exactly " &
               to_string(C_XY2_WORD_LENGTH) & " bits.", C_BFM_SCOPE);
      return C_XY2_NO_WORD;
    end if;
    return (word_type => RAW, value => bits);
  end function xy2_raw;

  function xy2_axis_words(
    constant x : t_xy2_word;
    constant y : t_xy2_word;
    constant z : t_xy2_word := C_XY2_NO_WORD
  ) return t_xy2_axis_words is
  begin
    return (AXIS_X => x, AXIS_Y => y, AXIS_Z => z);
  end function xy2_axis_words;

  --==========================================================================================
  -- to_string
  --==========================================================================================
  function to_string(
    constant word : t_xy2_word
  ) return string is
  begin
    case word.word_type is
      when NO_WORD =>
        return "NO_WORD";
      when POSITION_16 =>
        return "POSITION_16 " & to_string(word.value(C_POSITION_16_WIDTH - 1 downto 0), HEX, AS_IS, INCL_RADIX);
      when POSITION_18 =>
        return "POSITION_18 " & to_string(word.value(C_POSITION_18_WIDTH - 1 downto 0), HEX, AS_IS, INCL_RADIX);
      when COMMAND =>
        return "COMMAND code " &
               to_string(word.value(C_COMMAND_WIDTH - 1 downto C_COMMAND_FIELD_WIDTH), HEX, AS_IS, INCL_RADIX) &
               " param " & to_string(word.value(C_COMMAND_FIELD_WIDTH - 1 downto 0), HEX, AS_IS, INCL_RADIX);
      when RAW =>
        return "RAW " & to_string(word.value, BIN, AS_IS, INCL_RADIX);
    end case;
  end function to_string;

  -- ", <axis>: <word>" for one axis of to_string(t_xy2_axis_words), empty for NO_WORD
  function axis_entry(
    constant words : t_xy2_axis_words;
    constant axis  : t_xy2_axis
  ) return string is
  begin
    if words(axis).word_type = NO_WORD then
      return "";
    end if;
    return ", " & axis_name(axis) & ": " & to_string(words(axis));
  end function axis_entry;

  function to_string(
    constant words : t_xy2_axis_words
  ) return string is
    constant C_ENTRIES : string := axis_entry(words, AXIS_X) & axis_entry(words, AXIS_Y) & axis_entry(words, AXIS_Z);
  begin
    if C_ENTRIES'length = 0 then
      return "()";
    end if;
    return "(" & C_ENTRIES(C_ENTRIES'low + 2 to C_ENTRIES'high) & ")"; -- without the leading ", "
  end function to_string;

  function to_string(
    constant words : t_xy2_received_axis_words
  ) return string is
  begin
    return to_string(to_axis_words(words));
  end function to_string;

  function to_axis_words(
    constant received : t_xy2_received_axis_words
  ) return t_xy2_axis_words is
    variable v_words : t_xy2_axis_words;
  begin
    for axis in t_xy2_axis loop
      v_words(axis) := received(axis).word;
    end loop;
    return v_words;
  end function to_axis_words;

  --==========================================================================================
  -- BFM procedures
  --==========================================================================================
  procedure xy2_controller_transmit(
    constant words        : in    t_xy2_axis_words;
    constant msg          : in    string;
    signal   xy2_if       : inout t_xy2_if;
    constant scope        : in    string           := C_BFM_SCOPE;
    constant msg_id_panel : in    t_msg_id_panel   := shared_msg_id_panel;
    constant config       : in    t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT
  ) is
    constant C_PROC_CALL : string := "xy2_controller_transmit(" & to_string(words) & ")";
    variable v_status    : t_xy2_received_axis_words;
    variable v_completed : boolean;
  begin
    log(config.id_for_bfm_wait, C_PROC_CALL & " waiting for the next rising SENDCK edge." & add_msg_delimiter(msg), scope, msg_id_panel);
    transmit_frame(words          => words,
                   receive_status => false,
                   status         => v_status,  -- not used: no status is sampled
                   completed      => v_completed,
                   xy2_if         => xy2_if,
                   proc_call      => C_PROC_CALL,
                   msg            => msg,
                   scope          => scope,
                   config         => config);
    if v_completed then
      log(config.id_for_bfm, C_PROC_CALL & " completed" & injection_note(config) & "." & add_msg_delimiter(msg), scope,
          msg_id_panel);
    end if;
  end procedure xy2_controller_transmit;

  procedure xy2_controller_transmit_and_receive_status(
    constant words        : in    t_xy2_axis_words;
    variable status       : out   t_xy2_received_axis_words;
    constant msg          : in    string;
    signal   xy2_if       : inout t_xy2_if;
    constant scope        : in    string           := C_BFM_SCOPE;
    constant msg_id_panel : in    t_msg_id_panel   := shared_msg_id_panel;
    constant config       : in    t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT
  ) is
    constant C_PROC_CALL : string := "xy2_controller_transmit_and_receive_status(" & to_string(words) & ")";
    variable v_status    : t_xy2_received_axis_words := (others => C_XY2_NO_RECEIVED_WORD);
    variable v_completed : boolean;
  begin
    status := v_status;
    if not config.status_enabled then
      tb_error(C_PROC_CALL & "=> config.status_enabled is false: there is no status to receive." & add_msg_delimiter(msg), scope);
      return;
    elsif config.error_injection.sync_high_bit_periods /= C_XY2_SYNC_HIGH_BIT_PERIODS then
      tb_error(C_PROC_CALL & "=> config.error_injection.sync_high_bit_periods is " &
               to_string(config.error_injection.sync_high_bit_periods) & ": a frame without " &
               to_string(C_XY2_SYNC_HIGH_BIT_PERIODS) & " SYNC high bit periods has no 20-bit status. Use xy2_controller_transmit." &
               add_msg_delimiter(msg), scope);
      return;
    end if;
    log(config.id_for_bfm_wait, C_PROC_CALL & " waiting for the next rising SENDCK edge." & add_msg_delimiter(msg), scope, msg_id_panel);
    transmit_frame(words          => words,
                   receive_status => true,
                   status         => v_status,
                   completed      => v_completed,
                   xy2_if         => xy2_if,
                   proc_call      => C_PROC_CALL,
                   msg            => msg,
                   scope          => scope,
                   config         => config);
    status := v_status;
    if v_completed then
      log(config.id_for_bfm, C_PROC_CALL & "=> status " & to_string(v_status) & injection_note(config) & "." &
          add_msg_delimiter(msg), scope, msg_id_panel);
    end if;
  end procedure xy2_controller_transmit_and_receive_status;

  procedure xy2_scan_head_receive(
    variable words          : out   t_xy2_received_axis_words;
    constant msg            : in    string;
    signal   xy2_if         : inout t_xy2_if;
    signal   terminate_loop : in    std_logic;
    constant scope          : in    string           := C_BFM_SCOPE;
    constant msg_id_panel   : in    t_msg_id_panel   := shared_msg_id_panel;
    constant config         : in    t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT
  ) is
    constant C_PROC_CALL : string := "xy2_scan_head_receive()";
    variable v_words     : t_xy2_received_axis_words;
    variable v_outcome   : t_receive_outcome;
  begin
    words := (others => C_XY2_NO_RECEIVED_WORD);
    if not clock_config_is_valid(config, C_PROC_CALL, msg, scope) or
       not default_status_is_valid(config, C_PROC_CALL, msg, scope) then
      return;
    end if;
    log(config.id_for_bfm_wait, C_PROC_CALL & " waiting for a frame." & add_msg_delimiter(msg), scope, msg_id_panel);
    receive_frame(v_words, v_outcome, xy2_if, terminate_loop, deadline_after(config.timeout), C_PROC_CALL, msg, scope, config);
    words := v_words;
    case v_outcome is
      when RECEIVED =>
        log(config.id_for_bfm, C_PROC_CALL & "=> " & to_string(v_words) & "." & add_msg_delimiter(msg), scope, msg_id_panel);
      when TERMINATED =>
        log(ID_TERMINATE_CMD, C_PROC_CALL & "=> terminated." & add_msg_delimiter(msg), scope, msg_id_panel);
      when TIMED_OUT =>
        alert(config.timeout_severity, C_PROC_CALL & "=> Failed. Timeout after " & to_string(config.timeout, ns) &
              ", no frame received." & add_msg_delimiter(msg), scope);
    end case;
  end procedure xy2_scan_head_receive;

  procedure xy2_scan_head_expect(
    constant words_exp      : in    t_xy2_axis_words;
    constant msg            : in    string;
    signal   xy2_if         : inout t_xy2_if;
    signal   terminate_loop : in    std_logic;
    constant max_receptions : in    natural          := 1;
    constant timeout        : in    time             := C_UNDEFINED_TIME;
    constant alert_level    : in    t_alert_level    := ERROR;
    constant scope          : in    string           := C_BFM_SCOPE;
    constant msg_id_panel   : in    t_msg_id_panel   := shared_msg_id_panel;
    constant config         : in    t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT
  ) is
    constant C_PROC_CALL  : string := "xy2_scan_head_expect(" & to_string(words_exp) & ")";
    variable v_timeout    : time   := timeout;
    variable v_deadline   : time;
    variable v_received   : t_xy2_received_axis_words;
    variable v_outcome    : t_receive_outcome;
    variable v_num_frames  : natural := 0;
  begin
    if v_timeout = C_UNDEFINED_TIME then
      v_timeout := config.timeout;
    end if;
    if max_receptions = 0 and v_timeout = 0 ns then
      tb_error(C_PROC_CALL & "=> max_receptions = 0 and no timeout: the expect could wait forever." & add_msg_delimiter(msg), scope);
      return;
    end if;
    if not clock_config_is_valid(config, C_PROC_CALL, msg, scope) or
       not words_are_valid(words_exp, config.num_axes, C_PROC_CALL, msg, scope) or
       not default_status_is_valid(config, C_PROC_CALL, msg, scope) then
      return;
    end if;
    v_deadline := deadline_after(v_timeout);
    log(config.id_for_bfm_wait, C_PROC_CALL & " waiting for a matching frame." & add_msg_delimiter(msg), scope, msg_id_panel);
    loop
      receive_frame(v_received, v_outcome, xy2_if, terminate_loop, v_deadline, C_PROC_CALL, msg, scope, config);
      case v_outcome is
        when TERMINATED =>
          log(ID_TERMINATE_CMD, C_PROC_CALL & "=> terminated." & add_msg_delimiter(msg), scope, msg_id_panel);
          return;
        when TIMED_OUT =>
          alert(config.timeout_severity, C_PROC_CALL & "=> Failed. Timeout after " & to_string(v_timeout, ns) & ", " &
                to_string(v_num_frames) & " frames received, none matching." & add_msg_delimiter(msg), scope);
          return;
        when RECEIVED =>
          v_num_frames := v_num_frames + 1;
      end case;
      if mismatch_text(v_received, words_exp) = "" then
        log(config.id_for_bfm, C_PROC_CALL & "=> OK, received in frame " & to_string(v_num_frames) & "." &
            add_msg_delimiter(msg), scope, msg_id_panel);
        return;
      elsif max_receptions > 0 and v_num_frames >= max_receptions then
        alert(alert_level, C_PROC_CALL & "=> Failed after " & to_string(v_num_frames) & " frames. Last frame: " &
              mismatch_text(v_received, words_exp) & "." & add_msg_delimiter(msg), scope);
        return;
      end if;
    end loop;
  end procedure xy2_scan_head_expect;

  procedure xy2_scan_head_transmit_status(
    constant status         : in    t_xy2_axis_words;
    constant msg            : in    string;
    signal   xy2_if         : inout t_xy2_if;
    signal   terminate_loop : in    std_logic;
    constant scope          : in    string           := C_BFM_SCOPE;
    constant msg_id_panel   : in    t_msg_id_panel   := shared_msg_id_panel;
    constant config         : in    t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT
  ) is
    constant C_PROC_CALL    : string := "xy2_scan_head_transmit_status(" & to_string(status) & ")";
    constant C_DEADLINE     : time   := deadline_after(config.timeout);
    constant C_TIMEOUT_MSG  : string := C_PROC_CALL & "=> Failed. Timeout after " & to_string(config.timeout, ns) &
                                        ", status frame not completed." & add_msg_delimiter(msg);
    variable v_num_samples  : natural := 0;
    variable v_found        : boolean;
  begin
    if not config.status_enabled then
      tb_error(C_PROC_CALL & "=> config.status_enabled is false; no status sent." & add_msg_delimiter(msg), scope);
      return;
    elsif not clock_config_is_valid(config, C_PROC_CALL, msg, scope) or
          not status_is_valid(status, "status", config.num_axes, C_PROC_CALL, msg, scope) then
      return;
    end if;
    if not at_frame_start(xy2_if, config) then
      log(config.id_for_bfm_wait, C_PROC_CALL & " waiting for a status frame." & add_msg_delimiter(msg), scope, msg_id_panel);
      loop
        wait until falling_edge(xy2_if.sendck) or terminate_loop = '1' for C_DEADLINE - now;
        if terminate_loop = '1' then
          log(ID_TERMINATE_CMD, C_PROC_CALL & "=> terminated." & add_msg_delimiter(msg), scope, msg_id_panel);
          return;
        end if;
        exit when at_frame_start(xy2_if, config);
        if now >= C_DEADLINE then
          alert(config.timeout_severity, C_TIMEOUT_MSG, scope);
          return;
        end if;
      end loop;
    end if;
    -- Status bit n at the sample of forward bit n, until the sample with SYNC low ends the frame
    loop
      for axis in t_xy2_axis loop
        if is_active(axis, config.num_axes) then
          drive_status(xy2_if, axis, status_bit(status(axis), v_num_samples));
        end if;
      end loop;
      v_num_samples := v_num_samples + 1;
      exit when to_x01(xy2_if.sync) /= '1';
      wait_for_sendck_edge('0', xy2_if, C_DEADLINE, v_found);
      if not v_found then
        alert(config.timeout_severity, C_TIMEOUT_MSG, scope);
        return;
      end if;
    end loop;
    log(config.id_for_bfm, C_PROC_CALL & "=> sent." & add_msg_delimiter(msg), scope, msg_id_panel);
  end procedure xy2_scan_head_transmit_status;

end package body xy2_bfm_pkg;
