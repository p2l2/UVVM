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
  constant C_XY2_TIMEOUT_DEFAULT       : time     := 1 ms;                   -- 100 word slots at 2 MHz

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
    id_for_bfm             : t_msg_id;             -- Message ID for each transmitted or received word slot
    id_for_bfm_wait        : t_msg_id;             -- Message ID while waiting for a word slot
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

  ------------------------------------------
  -- xy2_controller_transmit
  ------------------------------------------
  -- Sends one word slot: the word of each of the config.num_axes axes, framed by SYNC. SENDCK must be running (the
  -- BFM does not drive it). Starts at the next rising SENDCK edge, changes SYNC and the channels on each rising edge,
  -- bit 19 first, and returns at the falling edge where the scan head samples the last bit, so two calls without
  -- delay are back to back. Afterwards SYNC stays '0' and the channels keep the parity bit until the next transmit.
  -- Each wait for a SENDCK edge lasts at most config.timeout, then an alert with config.timeout_severity.
  -- A RAW word is sent as its 20 bits unchanged.
  procedure xy2_controller_transmit(
    constant words        : in    t_xy2_axis_words;
    constant msg          : in    string;
    signal   xy2_if       : inout t_xy2_if;
    constant scope        : in    string           := C_BFM_SCOPE;
    constant msg_id_panel : in    t_msg_id_panel   := shared_msg_id_panel;
    constant config       : in    t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT
  );

  ------------------------------------------
  -- xy2_scan_head_receive
  ------------------------------------------
  -- Receives one word slot: samples SYNC and the channels on falling SENDCK edges and returns the first slot whose
  -- bit 19 is sampled after the call (a word that has already started is skipped). Returns at the falling edge where
  -- the last bit is sampled. Axes beyond config.num_axes are C_XY2_NO_WORD. A word whose type bits and parity match
  -- no type is returned as RAW. Waits at most config.timeout (0 ns: no timeout) for the slot, then an alert with
  -- config.timeout_severity; terminate_loop = '1' ends the wait.
  procedure xy2_scan_head_receive(
    variable words          : out   t_xy2_received_axis_words;
    constant msg            : in    string;
    signal   xy2_if         : inout t_xy2_if;
    signal   terminate_loop : in    std_logic;
    constant scope          : in    string           := C_BFM_SCOPE;
    constant msg_id_panel   : in    t_msg_id_panel   := shared_msg_id_panel;
    constant config         : in    t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT
  );

  --<USER_INPUT> Insert BFM procedure declarations here, e.g. read and write operations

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
  constant C_FIRST_BIT             : natural := C_XY2_WORD_LENGTH - 1;

  subtype t_line_bits is std_ulogic_vector(C_XY2_WORD_LENGTH - 1 downto 0);
  type t_line_bits_array is array (t_xy2_axis) of t_line_bits;

  constant C_NO_RECEIVED_WORD : t_xy2_received_word := (
    word         => C_XY2_NO_WORD,
    line_bits    => (others => '0'),
    parity_error => false
  );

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

  -- The 20 line bits of a word, bit 19 first. Parity over bits 19..1: odd for 18-bit positions, even otherwise.
  function encode(
    constant word : t_xy2_word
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
    v_bits(C_PARITY_BIT) := xor v_bits(C_FIRST_BIT downto C_PARITY_BIT + 1);
    if word.word_type = POSITION_18 then
      v_bits(C_PARITY_BIT) := not v_bits(C_PARITY_BIT);
    end if;
    return v_bits;
  end function encode;

  -- The word that line bits form. Type bits and parity that match no type, and bits other than '0'/'1', give RAW.
  function decode(
    constant bits : t_line_bits
  ) return t_xy2_received_word is
    variable v_received  : t_xy2_received_word := C_NO_RECEIVED_WORD;
    variable v_even      : boolean;
  begin
    v_received.line_bits := bits;
    if not is_binary(bits) then
      v_received.word := (word_type => RAW, value => bits);
      return v_received;
    end if;
    v_even := (xor bits) = '0';
    if bits(C_FIRST_BIT downto C_FIRST_BIT - 2) = C_TYPE_BITS_POSITION_16 then
      v_received.word.word_type                                := POSITION_16;
      v_received.word.value(C_POSITION_16_WIDTH - 1 downto 0)  := bits(C_POSITION_16_WIDTH downto C_PARITY_BIT + 1);
      v_received.parity_error                                  := not v_even;
    elsif bits(C_FIRST_BIT) = '1' then
      if bits(C_FIRST_BIT downto C_FIRST_BIT - 2) = C_TYPE_BITS_COMMAND and v_even then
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

  -- One word slot from the first bit 19 sampled after the call. A rising SYNC since the previous sample marks bit 19:
  -- SYNC changes on the rising edge, so at the sampling edge it has been high for less than a bit period.
  procedure receive_slot(
    variable words          : out   t_xy2_received_axis_words;
    variable outcome        : out   t_receive_outcome;
    signal   xy2_if         : inout t_xy2_if;
    signal   terminate_loop : in    std_logic;
    constant config         : in    t_xy2_bfm_config
  ) is
    constant C_DEADLINE : time := deadline_after(config.timeout);
    variable v_found    : boolean;
    variable v_bits     : t_line_bits_array := (others => (others => '0'));
  begin
    words := (others => C_NO_RECEIVED_WORD);
    -- Bit 19 of the next word; terminate_loop ends only this wait
    loop
      wait until falling_edge(xy2_if.sendck) or terminate_loop = '1' for C_DEADLINE - now;
      if terminate_loop = '1' then
        outcome := TERMINATED;
        return;
      elsif not falling_edge(xy2_if.sendck) then
        outcome := TIMED_OUT;
        return;
      end if;
      exit when to_x01(xy2_if.sync) = '1' and xy2_if.sync'last_event < config.clock_period;
    end loop;
    -- Bits 19 to 0. A started word is always completed.
    for bit_idx in C_FIRST_BIT downto C_PARITY_BIT loop
      if bit_idx /= C_FIRST_BIT then
        wait_for_sendck_edge('0', xy2_if, C_DEADLINE, v_found);
        if not v_found then
          outcome := TIMED_OUT;
          return;
        end if;
      end if;
      for axis in t_xy2_axis loop
        v_bits(axis)(bit_idx) := channel_value(xy2_if, axis);
      end loop;
    end loop;
    for axis in t_xy2_axis loop
      if is_active(axis, config.num_axes) then
        words(axis) := decode(v_bits(axis));
      end if;
    end loop;
    outcome := RECEIVED;
  end procedure receive_slot;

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
    variable v_words : t_xy2_axis_words;
  begin
    for axis in t_xy2_axis loop
      v_words(axis) := words(axis).word;
    end loop;
    return to_string(v_words);
  end function to_string;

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
    constant C_PROC_CALL     : string := "xy2_controller_transmit(" & to_string(words) & ")";
    constant C_NO_CLOCK_MSG  : string := C_PROC_CALL & "=> Failed. SENDCK not running: no edge within " &
                                         to_string(config.timeout, ns) & "." & add_msg_delimiter(msg);
    variable v_bits          : t_line_bits_array;
    variable v_found         : boolean;
  begin
    if not words_are_valid(words, config.num_axes, C_PROC_CALL, msg, scope) then
      return;
    end if;
    for axis in t_xy2_axis loop
      v_bits(axis) := encode(words(axis));
    end loop;
    log(config.id_for_bfm_wait, C_PROC_CALL & " waiting for the next rising SENDCK edge." & add_msg_delimiter(msg), scope, msg_id_panel);
    for bit_idx in C_FIRST_BIT downto C_PARITY_BIT loop
      wait_for_sendck_edge('1', xy2_if, deadline_after(config.timeout), v_found);
      if not v_found then
        alert(config.timeout_severity, C_NO_CLOCK_MSG, scope);
        return;
      end if;
      if bit_idx = C_PARITY_BIT then
        xy2_if.sync <= '0';
      else
        xy2_if.sync <= '1';
      end if;
      for axis in t_xy2_axis loop
        if is_active(axis, config.num_axes) then
          drive_channel(xy2_if, axis, v_bits(axis)(bit_idx));
        end if;
      end loop;
    end loop;
    -- The scan head samples the last bit here
    wait_for_sendck_edge('0', xy2_if, deadline_after(config.timeout), v_found);
    if not v_found then
      alert(config.timeout_severity, C_NO_CLOCK_MSG, scope);
      return;
    end if;
    log(config.id_for_bfm, C_PROC_CALL & " completed." & add_msg_delimiter(msg), scope, msg_id_panel);
  end procedure xy2_controller_transmit;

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
    log(config.id_for_bfm_wait, C_PROC_CALL & " waiting for a word slot." & add_msg_delimiter(msg), scope, msg_id_panel);
    receive_slot(v_words, v_outcome, xy2_if, terminate_loop, config);
    words := v_words;
    case v_outcome is
      when RECEIVED =>
        log(config.id_for_bfm, C_PROC_CALL & "=> " & to_string(v_words) & "." & add_msg_delimiter(msg), scope, msg_id_panel);
      when TERMINATED =>
        log(ID_TERMINATE_CMD, C_PROC_CALL & "=> terminated." & add_msg_delimiter(msg), scope, msg_id_panel);
      when TIMED_OUT =>
        alert(config.timeout_severity, C_PROC_CALL & "=> Failed. Timeout after " & to_string(config.timeout, ns) &
              ", no word slot received." & add_msg_delimiter(msg), scope);
    end case;
  end procedure xy2_scan_head_receive;

  --<USER_INPUT> Insert BFM procedure implementation here.

end package body xy2_bfm_pkg;
