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

  --<USER_INPUT> Insert BFM procedure implementation here.

end package body xy2_bfm_pkg;
