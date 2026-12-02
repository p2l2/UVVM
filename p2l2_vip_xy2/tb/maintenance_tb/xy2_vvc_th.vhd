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

-- Include Verification IPs
library p2l2_vip_xy2;
use p2l2_vip_xy2.xy2_bfm_pkg.all;

--=================================================================================================
-- Test harness entity
-- No DUT: on each link a controller VVC sends to scan-head VVCs. The links are ports, so the test sequencer can
-- watch the lines.
--   Link A: 2 axes, status enabled: controller 1, scan head 2, and scan head 3 with status disabled, which drives
--           nothing and only observes
--   Link B: 3 axes, status enabled: controller 4, scan head 5
--   Link C: 2 axes, status disabled: controller 6, scan head 7
--=================================================================================================
entity xy2_vvc_th is
  generic(
    GC_XY2_CONFIG : t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT
  );
  port(
    link_a : inout t_xy2_if := init_xy2_if_signals(VOID);
    link_b : inout t_xy2_if := init_xy2_if_signals(VOID);
    link_c : inout t_xy2_if := init_xy2_if_signals(VOID)
  );
end entity xy2_vvc_th;

--=================================================================================================
-- Test harness architecture
--=================================================================================================
architecture struct_vvc of xy2_vvc_th is
begin

  -----------------------------
  -- UVVM engine
  -----------------------------
  i_ti_uvvm_engine : entity uvvm_vvc_framework.ti_uvvm_engine;

  -----------------------------
  -- Link A
  -----------------------------
  i_controller_a : entity work.xy2_vvc
    generic map(
      GC_ROLE           => CONTROLLER,
      GC_NUM_AXES       => 2,
      GC_STATUS_ENABLED => true,
      GC_INSTANCE_IDX   => 1,
      GC_XY2_CONFIG     => GC_XY2_CONFIG
    )
    port map(
      xy2_vvc_if => link_a
    );

  i_scan_head_a : entity work.xy2_vvc
    generic map(
      GC_ROLE           => SCAN_HEAD,
      GC_NUM_AXES       => 2,
      GC_STATUS_ENABLED => true,
      GC_INSTANCE_IDX   => 2,
      GC_XY2_CONFIG     => GC_XY2_CONFIG
    )
    port map(
      xy2_vvc_if => link_a
    );

  i_observer_a : entity work.xy2_vvc
    generic map(
      GC_ROLE           => SCAN_HEAD,
      GC_NUM_AXES       => 2,
      GC_STATUS_ENABLED => false,
      GC_INSTANCE_IDX   => 3,
      GC_XY2_CONFIG     => GC_XY2_CONFIG
    )
    port map(
      xy2_vvc_if => link_a
    );

  -----------------------------
  -- Link B
  -----------------------------
  i_controller_b : entity work.xy2_vvc
    generic map(
      GC_ROLE           => CONTROLLER,
      GC_NUM_AXES       => 3,
      GC_STATUS_ENABLED => true,
      GC_INSTANCE_IDX   => 4,
      GC_XY2_CONFIG     => GC_XY2_CONFIG
    )
    port map(
      xy2_vvc_if => link_b
    );

  i_scan_head_b : entity work.xy2_vvc
    generic map(
      GC_ROLE           => SCAN_HEAD,
      GC_NUM_AXES       => 3,
      GC_STATUS_ENABLED => true,
      GC_INSTANCE_IDX   => 5,
      GC_XY2_CONFIG     => GC_XY2_CONFIG
    )
    port map(
      xy2_vvc_if => link_b
    );

  -----------------------------
  -- Link C
  -----------------------------
  i_controller_c : entity work.xy2_vvc
    generic map(
      GC_ROLE           => CONTROLLER,
      GC_NUM_AXES       => 2,
      GC_STATUS_ENABLED => false,
      GC_INSTANCE_IDX   => 6,
      GC_XY2_CONFIG     => GC_XY2_CONFIG
    )
    port map(
      xy2_vvc_if => link_c
    );

  i_scan_head_c : entity work.xy2_vvc
    generic map(
      GC_ROLE           => SCAN_HEAD,
      GC_NUM_AXES       => 2,
      GC_STATUS_ENABLED => false,
      GC_INSTANCE_IDX   => 7,
      GC_XY2_CONFIG     => GC_XY2_CONFIG
    )
    port map(
      xy2_vvc_if => link_c
    );

end architecture struct_vvc;
