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

  signal link_a : t_xy2_if := init_xy2_if_signals(VOID);
  signal link_b : t_xy2_if := init_xy2_if_signals(VOID);
  signal link_c : t_xy2_if := init_xy2_if_signals(VOID);

  -- All lines of a link released
  procedure check_released(
    constant link     : in t_xy2_if;
    constant link_msg : in string
  ) is
  begin
    check_value(link.sendck, 'Z', MATCH_EXACT, ERROR, link_msg & ": sendck released", C_SCOPE);
    check_value(link.sync, 'Z', MATCH_EXACT, ERROR, link_msg & ": sync released", C_SCOPE);
    check_value(link.channel_x, 'Z', MATCH_EXACT, ERROR, link_msg & ": channel_x released", C_SCOPE);
    check_value(link.channel_y, 'Z', MATCH_EXACT, ERROR, link_msg & ": channel_y released", C_SCOPE);
    check_value(link.channel_z, 'Z', MATCH_EXACT, ERROR, link_msg & ": channel_z released", C_SCOPE);
    check_value(link.x_stat, 'Z', MATCH_EXACT, ERROR, link_msg & ": x_stat released", C_SCOPE);
    check_value(link.y_stat, 'Z', MATCH_EXACT, ERROR, link_msg & ": y_stat released", C_SCOPE);
    check_value(link.z_stat, 'Z', MATCH_EXACT, ERROR, link_msg & ": z_stat released", C_SCOPE);
  end procedure check_released;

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
  begin
    -- To avoid that log files from different test cases (run in separate
    -- simulations) overwrite each other.
    set_log_file_name(GC_TESTCASE & "_Log.txt");
    set_alert_file_name(GC_TESTCASE & "_Alert.txt");

    await_uvvm_initialization(VOID);

    log(ID_LOG_HDR_LARGE, "Simulating " & GC_TESTCASE, C_SCOPE);

    --============================================================================================================================
    if GC_TESTCASE = "harness_startup" then
      -- All seven VVCs start, none drives a line yet
      check_released(link_a, "link A");
      check_released(link_b, "link B");
      check_released(link_c, "link C");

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
