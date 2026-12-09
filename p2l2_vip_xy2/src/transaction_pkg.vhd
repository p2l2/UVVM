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

use work.xy2_bfm_pkg.all;

--==========================================================================================
--==========================================================================================
package transaction_pkg is

  --==========================================================================================
  -- t_operation
  -- - VVC and BFM operations
  --==========================================================================================
  type t_operation is (
    -- UVVM common
    NO_OPERATION,
    AWAIT_COMPLETION,
    AWAIT_ANY_COMPLETION,
    ENABLE_LOG_MSG,
    DISABLE_LOG_MSG,
    FLUSH_COMMAND_QUEUE,
    FETCH_RESULT,
    INSERT_DELAY,
    TERMINATE_CURRENT_COMMAND,
    -- VVC local
    CONTROLLER_TRANSMIT,
    CONTROLLER_TRANSMIT_AND_RECEIVE_STATUS,
    CONTROLLER_RECEIVE_STATUS,
    CONTROLLER_INSERT_GAP,
    SCAN_HEAD_RECEIVE,
    SCAN_HEAD_EXPECT,
    SCAN_HEAD_TRANSMIT_STATUS
  );

  -- Constants for the maximum sizes to use in this VVC, set in adaptations_pkg
  alias C_VVC_CMD_STRING_MAX_LENGTH is C_XY2_VVC_CMD_STRING_MAX_LENGTH;
  alias C_VVC_MAX_INSTANCE_NUM      is C_XY2_VVC_MAX_INSTANCE_NUM;

  --==========================================================================================
  -- Transaction info types, constants and global signal
  --==========================================================================================

  -- VVC Meta
  type t_vvc_meta is record
    msg     : string(1 to C_VVC_CMD_STRING_MAX_LENGTH);
    cmd_idx : integer;
  end record t_vvc_meta;

  constant C_VVC_META_DEFAULT : t_vvc_meta := (
    msg     => (others => ' '),
    cmd_idx => -1
  );

  -- NOTE:
  --   If compound transaction is needed see example usage in Bitvis VIP SBI.
  --   If sub transaction is needed see example usage in Bitvis VIP Avalon-MM.
  -- Base transaction, one per command. A field the command does not use keeps its default:
  -- - words: controller transmit and transmit-and-receive-status: the words sent; controller receive-status: the words
  --   of its repeat frame; scan-head receive: the words received
  -- - status: controller status commands: the status received; scan-head transmit-status: the status sent
  -- Received words and status are set when the command completes.
  type t_base_transaction is record
    operation           : t_operation;
    words               : t_xy2_axis_words;
    words_exp           : t_xy2_axis_words;       -- scan-head expect
    status              : t_xy2_axis_words;
    error_injection     : t_xy2_error_injection;  -- controller transmit commands, as copied when the method was called
    num_bit_periods     : natural;                -- controller insert-gap
    vvc_meta            : t_vvc_meta;
    transaction_status  : t_transaction_status;
  end record t_base_transaction;

  constant C_BASE_TRANSACTION_SET_DEFAULT : t_base_transaction := (
    operation           => NO_OPERATION,
    words               => (others => C_XY2_NO_WORD),
    words_exp           => (others => C_XY2_NO_WORD),
    status              => (others => C_XY2_NO_WORD),
    error_injection     => C_XY2_NO_ERROR_INJECTION,
    num_bit_periods     => 0,
    vvc_meta            => C_VVC_META_DEFAULT,
    transaction_status  => INACTIVE
  );

  -- Transaction group
  type t_transaction_group is record
    bt : t_base_transaction;
  end record t_transaction_group;

  constant C_TRANSACTION_GROUP_DEFAULT : t_transaction_group := (
    bt => C_BASE_TRANSACTION_SET_DEFAULT
  );

  -- Global vvc_transaction_info trigger signal
  type t_xy2_transaction_trigger_array is array (natural range <>) of std_logic;
  signal global_xy2_vvc_transaction_trigger : t_xy2_transaction_trigger_array(0 to C_VVC_MAX_INSTANCE_NUM - 1) := (others => 'Z');

  -- Shared vvc_transaction_info info variable
  type t_xy2_transaction_group_array is array (natural range <>) of t_transaction_group;
  shared variable shared_xy2_vvc_transaction_info : t_xy2_transaction_group_array(0 to C_VVC_MAX_INSTANCE_NUM - 1) := (others => C_TRANSACTION_GROUP_DEFAULT);

end package transaction_pkg;
