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
-- BFM TB without VVCs: the controller and scan-head BFM procedures connected through one interface signal.
entity xy2_bfm_tb is
  generic(
    GC_TESTCASE : string := "UVVM"
  );
end entity;

-- Test case architecture
architecture func of xy2_bfm_tb is

  constant C_SCOPE : string := C_TB_SCOPE_DEFAULT;

  signal xy2_if : t_xy2_if := init_xy2_if_signals(VOID);

begin

  ------------------------------------------------
  -- PROCESS: p_main
  ------------------------------------------------
  p_main : process is
  begin
    -- To avoid that log files from different test cases (run in separate
    -- simulations) overwrite each other.
    set_log_file_name(GC_TESTCASE & "_Log.txt");
    set_alert_file_name(GC_TESTCASE & "_Alert.txt");

    log(ID_LOG_HDR_LARGE, "Simulating " & GC_TESTCASE, C_SCOPE);

    --============================================================================================================================
    if GC_TESTCASE = "interface_init" then
      -- init_xy2_if_signals releases every line
      check_value(xy2_if.sendck, 'Z', MATCH_EXACT, ERROR, "sendck released", C_SCOPE);
      check_value(xy2_if.sync, 'Z', MATCH_EXACT, ERROR, "sync released", C_SCOPE);
      check_value(xy2_if.channel_x, 'Z', MATCH_EXACT, ERROR, "channel_x released", C_SCOPE);
      check_value(xy2_if.channel_y, 'Z', MATCH_EXACT, ERROR, "channel_y released", C_SCOPE);
      check_value(xy2_if.channel_z, 'Z', MATCH_EXACT, ERROR, "channel_z released", C_SCOPE);
      check_value(xy2_if.x_stat, 'Z', MATCH_EXACT, ERROR, "x_stat released", C_SCOPE);
      check_value(xy2_if.y_stat, 'Z', MATCH_EXACT, ERROR, "y_stat released", C_SCOPE);
      check_value(xy2_if.z_stat, 'Z', MATCH_EXACT, ERROR, "z_stat released", C_SCOPE);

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
  end process p_main;

end architecture func;
