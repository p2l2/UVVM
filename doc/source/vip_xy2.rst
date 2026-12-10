##################################################################################################################################
P2L2 VIP XY2-100
##################################################################################################################################

**Quick Access**

* `BFM`_

  * :ref:`xy2_controller_transmit_bfm`
  * :ref:`xy2_controller_transmit_and_receive_status_bfm`
  * :ref:`xy2_scan_head_receive_bfm`
  * :ref:`xy2_scan_head_expect_bfm`
  * :ref:`xy2_scan_head_transmit_status_bfm`
  * :ref:`init_xy2_if_signals_bfm`
  * :ref:`xy2_word_functions`

* `VVC`_

  * :ref:`xy2_controller_transmit_vvc`
  * :ref:`xy2_controller_transmit_and_receive_status_vvc`
  * :ref:`xy2_controller_receive_status_vvc`
  * :ref:`xy2_controller_insert_gap_vvc`
  * :ref:`xy2_scan_head_receive_vvc`
  * :ref:`xy2_scan_head_expect_vvc`
  * :ref:`xy2_scan_head_transmit_status_vvc`

* :ref:`xy2_additional_doc`


**********************************************************************************************************************************
BFM
**********************************************************************************************************************************
BFM functionality is implemented in xy2_bfm_pkg.vhd

The BFM handles both sides of an XY2-100 link, including the XY2-100-E extensions: 18-bit position words, command
words, a third axis (Z) and serial status channels, one per axis (see :ref:`xy2_protocol`):

* **Controller**: sends frames of position or command words to the scan head, and receives the status the scan head
  sends in the same frame.
* **Scan head**: receives and checks the frames of a controller, and sends status.

The BFM never drives SENDCK. A testbench that uses the BFM directly must generate it, for example with
clock_generator() from UVVM-Util (see the example in :ref:`xy2_controller_transmit_bfm`). The VVC generates SENDCK
itself.

.. _t_xy2_if:

Signal Record
==================================================================================================================================
**t_xy2_if**

All lines are single-ended and active high. Use :ref:`init_xy2_if_signals_bfm` to initialise the record to 'Z'.

+-------------------------+------------------------------+----------------------------------------------------------------------------+
| Record element          | Type                         | Description                                                                |
+=========================+==============================+============================================================================+
| sendck                  | std_logic                    | SENDCK, clock, controller to scan head                                     |
+-------------------------+------------------------------+----------------------------------------------------------------------------+
| sync                    | std_logic                    | SYNC, frame signal, controller to scan head                                |
+-------------------------+------------------------------+----------------------------------------------------------------------------+
| channel_x               | std_logic                    | Data channel X, controller to scan head                                    |
+-------------------------+------------------------------+----------------------------------------------------------------------------+
| channel_y               | std_logic                    | Data channel Y, controller to scan head                                    |
+-------------------------+------------------------------+----------------------------------------------------------------------------+
| channel_z               | std_logic                    | Data channel Z, controller to scan head. Only used with 3 axes.            |
+-------------------------+------------------------------+----------------------------------------------------------------------------+
| x_stat                  | std_logic                    | Status channel X, scan head to controller                                  |
+-------------------------+------------------------------+----------------------------------------------------------------------------+
| y_stat                  | std_logic                    | Status channel Y, scan head to controller                                  |
+-------------------------+------------------------------+----------------------------------------------------------------------------+
| z_stat                  | std_logic                    | Status channel Z, scan head to controller. Only used with 3 axes.          |
+-------------------------+------------------------------+----------------------------------------------------------------------------+

Types
==================================================================================================================================
+--------------------------------+-------------------------------------------------------------------------------------------------+
| Type                           | Values                                                                                          |
+================================+=================================================================================================+
| t_xy2_role                     | CONTROLLER, SCAN_HEAD. Role of a VVC instance, see the generic GC_ROLE.                         |
+--------------------------------+-------------------------------------------------------------------------------------------------+
| t_xy2_axis                     | AXIS_X, AXIS_Y, AXIS_Z. Index of the per-axis arrays. AXIS_Z is only used with 3 axes.          |
+--------------------------------+-------------------------------------------------------------------------------------------------+
| t_xy2_word_type                | NO_WORD, POSITION_16, POSITION_18, COMMAND, RAW. NO_WORD marks an axis that is not in use. RAW  |
|                                | is a word given or received as its 20 line bits, see :ref:`t_xy2_word <t_xy2_word>`.            |
+--------------------------------+-------------------------------------------------------------------------------------------------+

.. _t_xy2_word:

**t_xy2_word**

One word. The value is right-aligned. Build words with the :ref:`xy2_word_functions` rather than with an aggregate.

+----------------------------+------------------------------------+-------------------------------------------------------------------+
| Record element             | Type                               | Description                                                       |
+============================+====================================+===================================================================+
| word_type                  | t_xy2_word_type                    | Type of the word                                                  |
+----------------------------+------------------------------------+-------------------------------------------------------------------+
| value                      | std_ulogic_vector(19 downto 0)     | POSITION_16: the position in bits 15..0.                          |
|                            |                                    |                                                                   |
|                            |                                    | POSITION_18: the position in bits 17..0.                          |
|                            |                                    |                                                                   |
|                            |                                    | COMMAND: the command code in bits 15..8 and the parameter in bits |
|                            |                                    | 7..0.                                                             |
|                            |                                    |                                                                   |
|                            |                                    | RAW: all 20 bits in line order, bit 19 first.                     |
|                            |                                    |                                                                   |
|                            |                                    | NO_WORD: all zero.                                                |
+----------------------------+------------------------------------+-------------------------------------------------------------------+

.. _t_xy2_axis_words:

**t_xy2_axis_words**

array (t_xy2_axis) of t_xy2_word: the words of one frame, one per axis. Build it with :ref:`xy2_axis_words() <xy2_axis_words_func>`.

.. _t_xy2_received_word:

**t_xy2_received_word**

A received word: the decoded word and the bits as sampled.

+----------------------------+------------------------------------+-------------------------------------------------------------------+
| Record element             | Type                               | Description                                                       |
+============================+====================================+===================================================================+
| word                       | t_xy2_word                         | The decoded word, see the table below. Expect and the scoreboard  |
|                            |                                    | compare this element only.                                        |
+----------------------------+------------------------------------+-------------------------------------------------------------------+
| line_bits                  | std_ulogic_vector(19 downto 0)     | The 20 bits as sampled, bit 19 first                              |
+----------------------------+------------------------------------+-------------------------------------------------------------------+
| parity_error               | boolean                            | The parity bit does not match the type bits. Always false for a   |
|                            |                                    | status word.                                                      |
+----------------------------+------------------------------------+-------------------------------------------------------------------+

A forward word (controller to scan head) is decoded from its type bits (bits 19..17) and its parity bit P (bit 0),
see :ref:`xy2_protocol`:

+---------------------------+--------------------------------------------+--------------------------------------------+
| Bits 19..17               | P even                                     | P odd                                      |
+===========================+============================================+============================================+
| 001                       | POSITION_16                                | POSITION_16, parity_error                  |
+---------------------------+--------------------------------------------+--------------------------------------------+
| 111                       | COMMAND                                    | POSITION_18                                |
+---------------------------+--------------------------------------------+--------------------------------------------+
| 1xx (other)               | POSITION_18, parity_error                  | POSITION_18                                |
+---------------------------+--------------------------------------------+--------------------------------------------+
| 000, 010, 011             | RAW (undefined type)                       | RAW (undefined type)                       |
+---------------------------+--------------------------------------------+--------------------------------------------+

* For a RAW word, word.value and line_bits are equal.
* A word with a bit sampled as other than '0' or '1' is RAW.
* A frame with a framing error (SYNC high for other than 19 bit periods) is RAW on every axis in use. line_bits holds
  the bits as sampled, bit 19 first. In a too short frame, the bits not sampled are 'U'. In a too long frame, line_bits
  holds the first 20 bits.
* A received status word is RAW, with parity_error = false: status words have no parity bit.

.. _t_xy2_received_axis_words:

**t_xy2_received_axis_words**

array (t_xy2_axis) of t_xy2_received_word: the received words of one frame. Axes beyond num_axes are
C_XY2_NO_RECEIVED_WORD.

.. _t_xy2_error_injection:

**t_xy2_error_injection**

Errors injected into a transmitted frame, see :ref:`xy2_error_injection`. Default value is C_XY2_NO_ERROR_INJECTION.

+----------------------------+------------------------------------+----------------------------+-----------------------------------------+
| Record element             | Type                               | Default                    | Description                             |
+============================+====================================+============================+=========================================+
| word                       | t_xy2_word_error_array             | no errors                  | array (t_xy2_axis) of t_xy2_word_error: |
|                            |                                    |                            | the word errors per axis                |
+----------------------------+------------------------------------+----------------------------+-----------------------------------------+
| sync_high_bit_periods      | positive                           | C_XY2_SYNC_HIGH_BIT_PERIO\ | Number of bit periods SYNC is high. 19  |
|                            |                                    | DS (19)                    | is a correct frame; any other value is  |
|                            |                                    |                            | a framing error.                        |
+----------------------------+------------------------------------+----------------------------+-----------------------------------------+

**t_xy2_word_error**

+----------------------------+------------------------------------+----------------------------+-----------------------------------------+
| Record element             | Type                               | Default                    | Description                             |
+============================+====================================+============================+=========================================+
| invert_parity              | boolean                            | false                      | Send the inverted parity bit            |
+----------------------------+------------------------------------+----------------------------+-----------------------------------------+
| replace_type_bits          | boolean                            | false                      | Send type_bits instead of the type bits |
|                            |                                    |                            | of the word                             |
+----------------------------+------------------------------------+----------------------------+-----------------------------------------+
| type_bits                  | std_ulogic_vector(2 downto 0)      | "000"                      | Bits 19..17 to send with                |
|                            |                                    |                            | replace_type_bits. For a POSITION_18    |
|                            |                                    |                            | word only type_bits(2) is used (bit     |
|                            |                                    |                            | 19).                                    |
+----------------------------+------------------------------------+----------------------------+-----------------------------------------+

Constants
----------------------------------------------------------------------------------------------------------------------------------
+--------------------------------+----------------------------+-----------------------------------------------------------------------+
| Constant                       | Value                      | Description                                                           |
+================================+============================+=======================================================================+
| C_XY2_WORD_LENGTH              | 20                         | Bits per word                                                         |
+--------------------------------+----------------------------+-----------------------------------------------------------------------+
| C_XY2_SYNC_HIGH_BIT_PERIODS    | 19                         | Bit periods SYNC is high in a correct frame                           |
+--------------------------------+----------------------------+-----------------------------------------------------------------------+
| C_XY2_CLOCK_PERIOD_DEFAULT     | 500 ns                     | SENDCK period of XY2-100 (2 MHz)                                      |
+--------------------------------+----------------------------+-----------------------------------------------------------------------+
| C_XY2_TIMEOUT_DEFAULT          | 1 ms                       | Default timeout, 100 frames at 2 MHz                                  |
+--------------------------------+----------------------------+-----------------------------------------------------------------------+
| C_XY2_NO_WORD                  | (NO_WORD, all zero)        | An axis that is not in use                                            |
+--------------------------------+----------------------------+-----------------------------------------------------------------------+
| C_XY2_NO_RECEIVED_WORD         | (C_XY2_NO_WORD, all zero,  | Nothing received on this axis                                         |
|                                | false)                     |                                                                       |
+--------------------------------+----------------------------+-----------------------------------------------------------------------+
| C_XY2_NO_ERROR_INJECTION       | no errors, 19              | A correct frame                                                       |
+--------------------------------+----------------------------+-----------------------------------------------------------------------+
| C_BFM_SCOPE                    | "XY2 BFM"                  | Default scope of the BFM procedures                                   |
+--------------------------------+----------------------------+-----------------------------------------------------------------------+

.. _t_xy2_bfm_config:

Configuration Record
==================================================================================================================================
**t_xy2_bfm_config**

Default value for the record is C_XY2_BFM_CONFIG_DEFAULT. The column "Role" tells which role uses an element. In the
VVC, num_axes and status_enabled are set by the generics GC_NUM_AXES and GC_STATUS_ENABLED.

+--------------------------+------------------------+--------------------------+------------+-----------------------------------------------+
| Record element           | Type                   | Default                  | Role       | Description                                   |
+==========================+========================+==========================+============+===============================================+
| num_axes                 | natural range 2 to 3   | 2                        | both       | 2 (X, Y) or 3 (X, Y, Z)                       |
+--------------------------+------------------------+--------------------------+------------+-----------------------------------------------+
| status_enabled           | boolean                | false                    | both       | The status channels are in use                |
+--------------------------+------------------------+--------------------------+------------+-----------------------------------------------+
| clock_period             | time                   | C_XY2_CLOCK_PERIOD_DEFA\ | both       | Controller: the SENDCK period the VVC         |
|                          |                        | ULT (500 ns)             |            | generates. Scan head: the expected SENDCK     |
|                          |                        |                          |            | period, used by the protocol checks. One bit  |
|                          |                        |                          |            | period is one SENDCK period. Must be above 0  |
|                          |                        |                          |            | ns.                                           |
+--------------------------+------------------------+--------------------------+------------+-----------------------------------------------+
| clock_high_time          | time                   | 250 ns                   | controller | SENDCK high time generated by the VVC. Change |
|                          |                        |                          |            | it together with clock_period.                |
+--------------------------+------------------------+--------------------------+------------+-----------------------------------------------+
| error_injection          | :ref:`t_xy2_error_inj\ | C_XY2_NO_ERROR_INJECTION | controller | Errors injected into transmitted frames, see  |
|                          | ection                 |                          |            | :ref:`xy2_error_injection`                    |
|                          | <t_xy2_error_injectio\ |                          |            |                                               |
|                          | n>`                    |                          |            |                                               |
+--------------------------+------------------------+--------------------------+------------+-----------------------------------------------+
| default_status           | :ref:`t_xy2_axis_words | RAW, all zero            | scan head  | Status sent in every frame that gets no other |
|                          | <t_xy2_axis_words>`    |                          |            | status. Must be RAW on the axes in use,       |
|                          |                        |                          |            | otherwise a TB_ERROR.                         |
+--------------------------+------------------------+--------------------------+------------+-----------------------------------------------+
| clock_period_margin      | time                   | 0 ns                     | scan head  | Allowed deviation of a measured SENDCK period |
|                          |                        |                          |            | from clock_period. Must not be negative.      |
+--------------------------+------------------------+--------------------------+------------+-----------------------------------------------+
| clock_period_severity    | :ref:`t_alert_level`   | ERROR                    | scan head  | Severity of the clock period check, see       |
|                          |                        |                          |            | :ref:`xy2_protocol_checks`                    |
+--------------------------+------------------------+--------------------------+------------+-----------------------------------------------+
| setup_time               | time                   | 50 ns                    | scan head  | Minimum setup time of SYNC and the channels   |
|                          |                        |                          |            | before the falling SENDCK edge (tDS of        |
|                          |                        |                          |            | XY2-100)                                      |
+--------------------------+------------------------+--------------------------+------------+-----------------------------------------------+
| hold_time                | time                   | 100 ns                   | scan head  | Minimum hold time after the falling SENDCK    |
|                          |                        |                          |            | edge (tDH of XY2-100). Lower it for clocks    |
|                          |                        |                          |            | above 5 MHz with 50 % duty cycle.             |
+--------------------------+------------------------+--------------------------+------------+-----------------------------------------------+
| setup_hold_severity      | :ref:`t_alert_level`   | ERROR                    | scan head  | Severity of the setup and hold check          |
+--------------------------+------------------------+--------------------------+------------+-----------------------------------------------+
| framing_error_severity   | :ref:`t_alert_level`   | ERROR                    | scan head  | Severity when SYNC is high for other than 19  |
|                          |                        |                          |            | bit periods                                   |
+--------------------------+------------------------+--------------------------+------------+-----------------------------------------------+
| gap_severity             | :ref:`t_alert_level`   | ERROR                    | scan head  | Severity when SYNC stays low for more than    |
|                          |                        |                          |            | one bit period                                |
+--------------------------+------------------------+--------------------------+------------+-----------------------------------------------+
| word_error_severity      | :ref:`t_alert_level`   | ERROR                    | scan head  | Severity of a parity error, an undefined word |
|                          |                        |                          |            | type or a bit that is not '0' or '1'          |
+--------------------------+------------------------+--------------------------+------------+-----------------------------------------------+
| timeout                  | time                   | C_XY2_TIMEOUT_DEFAULT (1 | both       | Scan head: longest wait of a receive or       |
|                          |                        | ms)                      |            | expect. Controller: longest wait for a rising |
|                          |                        |                          |            | SENDCK edge in a transmit. 0 ns means no      |
|                          |                        |                          |            | timeout.                                      |
+--------------------------+------------------------+--------------------------+------------+-----------------------------------------------+
| timeout_severity         | :ref:`t_alert_level`   | ERROR                    | both       | Severity when the timeout expires             |
+--------------------------+------------------------+--------------------------+------------+-----------------------------------------------+
| id_for_bfm               | :ref:`t_msg_id         | ID_BFM                   | both       | Message ID used for logging each transmitted  |
|                          | <message_ids>`         |                          |            | or received frame                             |
+--------------------------+------------------------+--------------------------+------------+-----------------------------------------------+
| id_for_bfm_wait          | :ref:`t_msg_id         | ID_BFM_WAIT              | both       | Message ID used for logging while waiting for |
|                          | <message_ids>`         |                          |            | a frame                                       |
+--------------------------+------------------------+--------------------------+------------+-----------------------------------------------+

* Severity elements switch their check off with NO_ALERT.
* setup_time, hold_time and clock_period_margin are requirements: 0 ns is a requirement of zero, not "off".
* The defaults are for XY2-100 at 2 MHz. For a faster clock (e.g. 4 or 10 MHz), set clock_period and clock_high_time
  on the controller (it generates SENDCK) and on the scan head (its checks use them). Also set hold_time to at most
  half the clock period: the controller changes the lines half a period after the falling edge. At 10 MHz, the default
  hold_time of 100 ns raises a hold alert on every bit.

Methods
==================================================================================================================================
* All signals are active high.
* All parameters in brackets are optional.
* Controller procedures change SYNC and the channels on the rising SENDCK edge. Scan-head procedures sample them on
  the falling edge, see :ref:`xy2_protocol`.


.. _xy2_controller_transmit_bfm:

xy2_controller_transmit()
----------------------------------------------------------------------------------------------------------------------------------
Sends one frame: one word for each of the config.num_axes axes, framed by SYNC. SENDCK must be running.

* Starts at the next rising SENDCK edge. When called exactly at a rising edge, it starts at that edge.
* Changes SYNC and the channels on each rising edge, bit 19 first.
* Returns at the falling edge where the scan head samples the last bit (P). So two calls in a row send back-to-back
  frames.
* After the frame, SYNC stays '0' and the channels keep the parity bit until the next transmit.
* For a gap of N bit periods, wait N times config.clock_period between two calls.
* A RAW word is sent unchanged, as its 20 bits. The other word types get their type bits and parity bit added.
* config.error_injection is applied to this frame, see :ref:`xy2_error_injection`.
* Each wait for a SENDCK edge lasts at most config.timeout (0 ns: no limit). At the timeout, an alert with
  config.timeout_severity is raised, and the frame is not finished.
* Raises a TB_ERROR and sends nothing if an axis in use has NO_WORD, or an axis beyond config.num_axes has a word.

.. code-block::

    xy2_controller_transmit(words, msg, xy2_if, [scope, [msg_id_panel, [config]]])

+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| Object   | Name                 | Dir.   | Type                               | Description                                             |
+==========+======================+========+====================================+=========================================================+
| constant | words                | in     | :ref:`t_xy2_axis_words             | The words of the frame, one per axis: a word for each   |
|          |                      |        | <t_xy2_axis_words>`                | axis in use (config.num_axes), NO_WORD for the others.  |
|          |                      |        |                                    | A RAW word is sent unchanged.                           |
|          |                      |        |                                    |                                                         |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | msg                  | in     | string                             | A custom message to be appended in the log/alert        |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| signal   | xy2_if               | inout  | :ref:`t_xy2_if <t_xy2_if>`         | The XY2 interface, see :ref:`t_xy2_if`                  |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | scope                | in     | string                             | Describes the scope from which the log/alert            |
|          |                      |        |                                    | originates. Default value is C_BFM_SCOPE ("XY2 BFM").   |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | msg_id_panel         | in     | t_msg_id_panel                     | Controls verbosity within a specified scope. Default    |
|          |                      |        |                                    | value is shared_msg_id_panel. For more information see  |
|          |                      |        |                                    | :ref:`vvc_framework_verbosity_ctrl`.                    |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | config               | in     | :ref:`t_xy2_bfm_config             | Configuration of BFM behavior and restrictions. Default |
|          |                      |        | <t_xy2_bfm_config>`                | value is C_XY2_BFM_CONFIG_DEFAULT.                      |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+

.. code-block::

    -- Examples:
    xy2_controller_transmit(xy2_axis_words(xy2_position_16(x"8000"), xy2_position_16(x"8000")), "Centre", xy2_if, C_SCOPE, shared_msg_id_panel, C_XY2_BFM_CONFIG_DEFAULT);
    xy2_controller_transmit(xy2_axis_words(xy2_command(code => x"05", param => x"01"), xy2_position_16(x"8000")), "Command on X", xy2_if, C_SCOPE, shared_msg_id_panel, C_XY2_BFM_CONFIG_DEFAULT);

    -- Suggested usage (requires local overload, see 'Local BFM overloads' section):
    xy2_controller_transmit(xy2_axis_words(xy2_position_16(x"8000"), xy2_position_16(x"8000")), "Centre");

    -- SENDCK for a testbench that uses the BFM directly (concurrent procedure call):
    clock_generator(xy2_if.sendck, C_XY2_CLOCK_PERIOD_DEFAULT);


.. _xy2_controller_transmit_and_receive_status_bfm:

xy2_controller_transmit_and_receive_status()
----------------------------------------------------------------------------------------------------------------------------------
Sends one frame as :ref:`xy2_controller_transmit_bfm` does. Returns the status that the scan head sent in the same
frame.

* The status lines are sampled on rising SENDCK edges. Status bit n is sampled on the rising edge after the falling
  edge that samples forward bit n (see :ref:`xy2_protocol`).
* status holds one RAW word per status line in use, with its 20 bits. Axes beyond config.num_axes are
  C_XY2_NO_RECEIVED_WORD. Status bits are returned as sampled, without an alert.
* Returns half a bit period later than xy2_controller_transmit(): at the rising edge that samples status bit 0. A
  transmit called right after it starts at that same edge, so the frames are still back to back.
* Raises a TB_ERROR and sends nothing if config.status_enabled = false.
* Also raises a TB_ERROR and sends nothing if config.error_injection.sync_high_bit_periods is not 19. Such a frame
  has no 20-bit status. Use xy2_controller_transmit() to inject framing errors.

.. code-block::

    xy2_controller_transmit_and_receive_status(words, status, msg, xy2_if, [scope, [msg_id_panel, [config]]])

+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| Object   | Name                 | Dir.   | Type                               | Description                                             |
+==========+======================+========+====================================+=========================================================+
| constant | words                | in     | :ref:`t_xy2_axis_words             | The words of the frame, one per axis: a word for each   |
|          |                      |        | <t_xy2_axis_words>`                | axis in use (config.num_axes), NO_WORD for the others.  |
|          |                      |        |                                    | A RAW word is sent unchanged.                           |
|          |                      |        |                                    |                                                         |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| variable | status               | out    | :ref:`t_xy2_received_axis_words    | The status words received in this frame                 |
|          |                      |        | <t_xy2_received_axis_words>`       |                                                         |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | msg                  | in     | string                             | A custom message to be appended in the log/alert        |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| signal   | xy2_if               | inout  | :ref:`t_xy2_if <t_xy2_if>`         | The XY2 interface, see :ref:`t_xy2_if`                  |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | scope                | in     | string                             | Describes the scope from which the log/alert            |
|          |                      |        |                                    | originates. Default value is C_BFM_SCOPE ("XY2 BFM").   |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | msg_id_panel         | in     | t_msg_id_panel                     | Controls verbosity within a specified scope. Default    |
|          |                      |        |                                    | value is shared_msg_id_panel. For more information see  |
|          |                      |        |                                    | :ref:`vvc_framework_verbosity_ctrl`.                    |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | config               | in     | :ref:`t_xy2_bfm_config             | Configuration of BFM behavior and restrictions. Default |
|          |                      |        | <t_xy2_bfm_config>`                | value is C_XY2_BFM_CONFIG_DEFAULT.                      |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+

.. code-block::

    -- Examples:
    v_xy2_config.status_enabled := true;
    xy2_controller_transmit_and_receive_status(xy2_axis_words(xy2_position_16(x"8000"), xy2_position_16(x"8000")), v_status, "Centre, read status", xy2_if, C_SCOPE, shared_msg_id_panel, v_xy2_config);
    check_value(v_status(AXIS_X).word.value, x"0000A", ERROR, "Status of X");


.. _xy2_scan_head_receive_bfm:

xy2_scan_head_receive()
----------------------------------------------------------------------------------------------------------------------------------
Receives one frame and returns its words.

* Samples SYNC and the channels on the falling SENDCK edges.
* Returns the first frame that starts after the call (see the frame start in :ref:`xy2_protocol`). A frame that has
  already started is skipped.
* Returns at the falling edge that samples the last bit (P). After a framing error, it returns at the first sample
  with SYNC low.
* The words are decoded as described in :ref:`t_xy2_received_word <t_xy2_received_word>`. Axes beyond config.num_axes are
  C_XY2_NO_RECEIVED_WORD.
* A parity error, an undefined word type or a bit other than '0'/'1' raises an alert with config.word_error_severity.
  There is one alert per axis.
* SYNC high for other than 19 bit periods raises an alert with config.framing_error_severity.
* While it runs, it makes the :ref:`xy2_protocol_checks`.
* Waits at most config.timeout for the frame (0 ns: no timeout). At the timeout, an alert with config.timeout_severity
  is raised, and words are C_XY2_NO_RECEIVED_WORD. terminate_loop = '1' ends the wait.
* With config.status_enabled, it sends config.default_status in the received frame, as
  :ref:`xy2_scan_head_transmit_status_bfm` does. default_status must be RAW on the axes in use, otherwise a TB_ERROR.
* Raises a TB_ERROR and returns at once if config.clock_period <= 0 ns or config.clock_period_margin < 0 ns. Finding
  the frame start and the protocol checks need these values.

.. code-block::

    xy2_scan_head_receive(words, msg, xy2_if, terminate_loop, [scope, [msg_id_panel, [config]]])

+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| Object   | Name                 | Dir.   | Type                               | Description                                             |
+==========+======================+========+====================================+=========================================================+
| variable | words                | out    | :ref:`t_xy2_received_axis_words    | The received words of the frame                         |
|          |                      |        | <t_xy2_received_axis_words>`       |                                                         |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | msg                  | in     | string                             | A custom message to be appended in the log/alert        |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| signal   | xy2_if               | inout  | :ref:`t_xy2_if <t_xy2_if>`         | The XY2 interface, see :ref:`t_xy2_if`                  |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| signal   | terminate_loop       | in     | std_logic                          | '1' ends the wait for a frame, and the procedure        |
|          |                      |        |                                    | returns without a frame. The VVC connects               |
|          |                      |        |                                    | terminate_current_command to it.                        |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | scope                | in     | string                             | Describes the scope from which the log/alert            |
|          |                      |        |                                    | originates. Default value is C_BFM_SCOPE ("XY2 BFM").   |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | msg_id_panel         | in     | t_msg_id_panel                     | Controls verbosity within a specified scope. Default    |
|          |                      |        |                                    | value is shared_msg_id_panel. For more information see  |
|          |                      |        |                                    | :ref:`vvc_framework_verbosity_ctrl`.                    |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | config               | in     | :ref:`t_xy2_bfm_config             | Configuration of BFM behavior and restrictions. Default |
|          |                      |        | <t_xy2_bfm_config>`                | value is C_XY2_BFM_CONFIG_DEFAULT.                      |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+

.. code-block::

    -- Examples:
    xy2_scan_head_receive(v_words, "Next frame", xy2_if, terminate_loop, C_SCOPE, shared_msg_id_panel, C_XY2_BFM_CONFIG_DEFAULT);
    check_value(v_words(AXIS_X).word.word_type = POSITION_16, ERROR, "X is a 16-bit position");
    check_value(v_words(AXIS_X).word.value(15 downto 0), x"8000", ERROR, "X position");


.. _xy2_scan_head_expect_bfm:

xy2_scan_head_expect()
----------------------------------------------------------------------------------------------------------------------------------
Receives frames as :ref:`xy2_scan_head_receive_bfm` does, until one matches words_exp. Then reports the result.

* A frame matches when, on each of the config.num_axes axes, the word type and value equal words_exp.
* A parity error is reported by its own alert, not as a mismatch: a word with a parity error keeps its type and value,
  so it matches. If config.word_error_severity is NO_ALERT, a parity error is not reported at all.
* A frame with a framing error is RAW on every axis (see :ref:`t_xy2_received_word <t_xy2_received_word>`). So it does
  not match expected position or command words.
* A match is logged with config.id_for_bfm.
* If max_receptions frames are received and none matches, an alert with alert_level is raised. It names each differing
  axis, with the expected and the received word.
* At the timeout, an alert with config.timeout_severity is raised. terminate_loop = '1' ends the wait.
* Raises a TB_ERROR if an axis in use has NO_WORD, or an axis beyond config.num_axes has a word.
* Raises a TB_ERROR and returns at once if config.clock_period <= 0 ns or config.clock_period_margin < 0 ns, as
  xy2_scan_head_receive() does.
* Sends the status of every received frame, as xy2_scan_head_receive() does.

.. code-block::

    xy2_scan_head_expect(words_exp, msg, xy2_if, terminate_loop, [max_receptions, [timeout, [alert_level, [scope, [msg_id_panel, [config]]]]]])

+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| Object   | Name                 | Dir.   | Type                               | Description                                             |
+==========+======================+========+====================================+=========================================================+
| constant | words_exp            | in     | :ref:`t_xy2_axis_words             | The expected words. Use the same word types as the      |
|          |                      |        | <t_xy2_axis_words>`                | controller sends.                                       |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | msg                  | in     | string                             | A custom message to be appended in the log/alert        |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| signal   | xy2_if               | inout  | :ref:`t_xy2_if <t_xy2_if>`         | The XY2 interface, see :ref:`t_xy2_if`                  |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| signal   | terminate_loop       | in     | std_logic                          | '1' ends the wait for a frame, and the procedure        |
|          |                      |        |                                    | returns without a frame. The VVC connects               |
|          |                      |        |                                    | terminate_current_command to it.                        |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | max_receptions       | in     | natural                            | Maximum number of frames to receive, the matching one   |
|          |                      |        |                                    | included. 0 means no limit: only the timeout ends the   |
|          |                      |        |                                    | wait. Default value is 1.                               |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | timeout              | in     | time                               | Maximum time to wait for a matching frame.              |
|          |                      |        |                                    | C_UNDEFINED_TIME (default) uses config.timeout. 0 ns    |
|          |                      |        |                                    | means no timeout. max_receptions = 0 with no timeout    |
|          |                      |        |                                    | raises a TB_ERROR, because the expect could wait        |
|          |                      |        |                                    | forever.                                                |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | alert_level          | in     | :ref:`t_alert_level`               | Severity of the alert when max_receptions frames have   |
|          |                      |        |                                    | been received and none matched. Default value is ERROR. |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | scope                | in     | string                             | Describes the scope from which the log/alert            |
|          |                      |        |                                    | originates. Default value is C_BFM_SCOPE ("XY2 BFM").   |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | msg_id_panel         | in     | t_msg_id_panel                     | Controls verbosity within a specified scope. Default    |
|          |                      |        |                                    | value is shared_msg_id_panel. For more information see  |
|          |                      |        |                                    | :ref:`vvc_framework_verbosity_ctrl`.                    |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | config               | in     | :ref:`t_xy2_bfm_config             | Configuration of BFM behavior and restrictions. Default |
|          |                      |        | <t_xy2_bfm_config>`                | value is C_XY2_BFM_CONFIG_DEFAULT.                      |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+

.. code-block::

    -- Examples:
    xy2_scan_head_expect(xy2_axis_words(xy2_position_16(x"8000"), xy2_position_16(x"8000")), "Centre", xy2_if, terminate_loop, 1, C_UNDEFINED_TIME, ERROR, C_SCOPE, shared_msg_id_panel, C_XY2_BFM_CONFIG_DEFAULT);
    xy2_scan_head_expect(xy2_axis_words(xy2_position_16(x"FFFF"), xy2_position_16(x"0000")), "Corner within 10 frames", xy2_if, terminate_loop, 10);


.. _xy2_scan_head_transmit_status_bfm:

xy2_scan_head_transmit_status()
----------------------------------------------------------------------------------------------------------------------------------
Sends status words in one status frame, on the status lines of the axes in use. It does not receive the forward words.

* Status bit 19 is driven first. Status bit n is driven on the falling SENDCK edge that samples forward bit n.
* If SYNC falls early, the rest of the status word is cut off. In a too long frame, the lines are '0' after bit 0.
* Which frame: when called exactly at a frame start, it uses that frame. Otherwise it uses the first frame that starts
  after the call (see the frame start in :ref:`xy2_protocol`). So a caller can choose the status at the start of a
  frame.
* Returns at the falling edge that samples the last bit. The lines then keep the last bit until the next status frame.
  This lets the controller sample status bit 0 at the next rising edge.
* Runs no protocol check.
* Each wait for a SENDCK edge ends at config.timeout after the call (0 ns: no timeout). At the timeout, an alert with
  config.timeout_severity is raised. terminate_loop = '1' ends the wait for the frame.
* Raises a TB_ERROR and drives nothing if:

  * config.status_enabled = false,
  * config.clock_period <= 0 ns or config.clock_period_margin < 0 ns, or
  * a status word on an axis in use is not RAW.

.. code-block::

    xy2_scan_head_transmit_status(status, msg, xy2_if, terminate_loop, [scope, [msg_id_panel, [config]]])

+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| Object   | Name                 | Dir.   | Type                               | Description                                             |
+==========+======================+========+====================================+=========================================================+
| constant | status               | in     | :ref:`t_xy2_axis_words             | The status words: RAW words (built with xy2_raw()) on   |
|          |                      |        | <t_xy2_axis_words>`                | the axes in use, NO_WORD on the others                  |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | msg                  | in     | string                             | A custom message to be appended in the log/alert        |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| signal   | xy2_if               | inout  | :ref:`t_xy2_if <t_xy2_if>`         | The XY2 interface, see :ref:`t_xy2_if`                  |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| signal   | terminate_loop       | in     | std_logic                          | '1' ends the wait for a frame, and the procedure        |
|          |                      |        |                                    | returns without a frame. The VVC connects               |
|          |                      |        |                                    | terminate_current_command to it.                        |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | scope                | in     | string                             | Describes the scope from which the log/alert            |
|          |                      |        |                                    | originates. Default value is C_BFM_SCOPE ("XY2 BFM").   |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | msg_id_panel         | in     | t_msg_id_panel                     | Controls verbosity within a specified scope. Default    |
|          |                      |        |                                    | value is shared_msg_id_panel. For more information see  |
|          |                      |        |                                    | :ref:`vvc_framework_verbosity_ctrl`.                    |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | config               | in     | :ref:`t_xy2_bfm_config             | Configuration of BFM behavior and restrictions. Default |
|          |                      |        | <t_xy2_bfm_config>`                | value is C_XY2_BFM_CONFIG_DEFAULT.                      |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+

.. code-block::

    -- Examples:
    v_xy2_config.status_enabled := true;
    xy2_scan_head_transmit_status(xy2_axis_words(xy2_raw(x"0000A"), xy2_raw(x"0000B")), "Status", xy2_if, terminate_loop, C_SCOPE, shared_msg_id_panel, v_xy2_config);


.. _init_xy2_if_signals_bfm:

init_xy2_if_signals()
----------------------------------------------------------------------------------------------------------------------------------
Returns an XY2 interface with all signals set to 'Z'. Then only the drivers of the role in use count.

.. code-block::

    t_xy2_if := init_xy2_if_signals(dummy)

+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| Object   | Name                 | Dir.   | Type                               | Description                                             |
+==========+======================+========+====================================+=========================================================+
| constant | dummy                | in     | t_void                             | A dummy parameter: pass VOID                            |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+

.. code-block::

    -- Examples:
    xy2_if <= init_xy2_if_signals(VOID);


.. _xy2_word_functions:

Word functions
----------------------------------------------------------------------------------------------------------------------------------
Build words with these functions, not with record aggregates.

* The position and command functions take a std_ulogic_vector up to the width of their field. A shorter value is
  zero-extended. A longer value raises a TB_ERROR, even if its extra bits are '0'. The length of the vector counts,
  not its value: x"20000" has 20 bits, so use 18x"20000" for an 18-bit position.
* xy2_raw() takes exactly 20 bits. The bits of a RAW word are sent from bit 19 down, so zero-extending them would
  shift them.

.. _xy2_axis_words_func:

+--------------------------------------------------------------------+-------------------------------------------------------------+
| Function                                                           | Description                                                 |
+====================================================================+=============================================================+
| xy2_position_16(value : std_ulogic_vector) return t_xy2_word       | 16-bit position word, value 0 to 65535 (at most 16 bits)    |
+--------------------------------------------------------------------+-------------------------------------------------------------+
| xy2_position_18(value : std_ulogic_vector) return t_xy2_word       | 18-bit position word (XY2-100-E), value 0 to 262143 (at     |
|                                                                    | most 18 bits)                                               |
+--------------------------------------------------------------------+-------------------------------------------------------------+
| xy2_command(code : std_ulogic_vector; param : std_ulogic_vector)   | Command word (XY2-100-E): an 8-bit command code and an      |
| return t_xy2_word                                                  | 8-bit parameter (at most 8 bits each). Use named            |
|                                                                    | association (code =>, param =>) so the two bytes cannot be  |
|                                                                    | swapped.                                                    |
+--------------------------------------------------------------------+-------------------------------------------------------------+
| xy2_raw(bits : std_ulogic_vector) return t_xy2_word                | RAW word: the 20 line bits, bit 19 first, sent unchanged    |
|                                                                    | (no type bits, no parity bit added). Exactly 20 bits.       |
+--------------------------------------------------------------------+-------------------------------------------------------------+
| xy2_axis_words(x : t_xy2_word; y : t_xy2_word; [z : t_xy2_word])   | The words of one frame. z defaults to C_XY2_NO_WORD, for 2  |
| return t_xy2_axis_words                                            | axes.                                                       |
+--------------------------------------------------------------------+-------------------------------------------------------------+
| to_string(word : t_xy2_word) return string                         | A word in user terms, e.g. POSITION_16 x"8000"              |
+--------------------------------------------------------------------+-------------------------------------------------------------+
| to_string(words : t_xy2_axis_words) return string                  | The words of a frame; axes with NO_WORD are left out        |
+--------------------------------------------------------------------+-------------------------------------------------------------+
| to_string(words : t_xy2_received_axis_words) return string         | The received words of a frame; axes with NO_WORD are left   |
|                                                                    | out                                                         |
+--------------------------------------------------------------------+-------------------------------------------------------------+
| to_axis_words(received : t_xy2_received_axis_words) return         | The decoded word of each axis. This is what expect and the  |
| t_xy2_axis_words                                                   | scoreboard compare.                                         |
|                                                                    |                                                             |
+--------------------------------------------------------------------+-------------------------------------------------------------+

.. code-block::

    -- Examples:
    v_words_exp := xy2_axis_words(xy2_position_18(18x"3FFFF"), xy2_position_18(18x"00000"), xy2_position_18(18x"20000"));
    v_words_exp := xy2_axis_words(x => xy2_raw(x"2AAAA"), y => xy2_position_16(x"8000"));
    log(ID_SEQUENCER, "Sent: " & to_string(v_words_exp));


Local BFM overloads
==================================================================================================================================
A good approach for better readability and maintainability is to make simple, local overloads for the BFM procedures in the TB
process. This allows calling the BFM procedures with the key parameters only, e.g. ::

    xy2_controller_transmit(v_words, "Centre");

rather than ::

    xy2_controller_transmit(v_words, "Centre", xy2_if, C_SCOPE, shared_msg_id_panel, v_xy2_config);

By defining the local overload as e.g. ::

    variable v_xy2_config : t_xy2_bfm_config := C_XY2_BFM_CONFIG_DEFAULT;

    procedure xy2_controller_transmit(
      constant words : in t_xy2_axis_words;
      constant msg   : in string) is
    begin
      xy2_controller_transmit(words,                -- Keep as is
                              msg,                  -- Keep as is
                              xy2_if,               -- Signal must be visible in local process scope
                              C_SCOPE,              -- Use the default
                              shared_msg_id_panel,  -- Use global, shared msg_id_panel
                              v_xy2_config);        -- Use locally defined configuration
    end procedure;

Using a local overload like this also allows the following – if wanted:

* Set up defaults for constants. May be different for two overloads of the same BFM
* Apply dedicated message ID panel to allow dedicated verbosity control
* Change the configuration for all calls at one place, e.g. v_xy2_config.num_axes := 3;


Compilation
==================================================================================================================================
.. include:: rst_snippets/bfm_compilation.rst

Simulator compatibility and setup
----------------------------------------------------------------------------------------------------------------------------------
.. include:: rst_snippets/simulator_compatibility.rst


.. _xy2_additional_doc:

Additional Documentation
==================================================================================================================================
The XY2-100 protocol is not defined by a single standard. For more details, see the data sheets of the scan heads and
controller cards that use it. The summary below is what this VIP implements.

.. important::

    * This BFM implements both sides of XY2-100: the controller and the scan head. It supports 16-bit position words
      and these XY2-100-E extensions: 18-bit position and command words, a third axis (Z), and optional serial status
      channels.
    * The meaning of command codes and status words depends on the product. The BFM sends and returns them without
      interpreting them.
    * Not part of this VIP: the single STATUS level of some scan heads, and differential line drivers. For
      differential lines, use an adapter in the test harness.
    * The BFM is not a complete XY2-100 protocol checker. It makes only the listed checks.

.. _xy2_protocol:

Protocol summary
----------------------------------------------------------------------------------------------------------------------------------
* One **frame** carries one 20-bit word per axis. All axes share SENDCK and SYNC. Each axis has its own data channel
  and, with status channels, its own status line.
* The controller changes SYNC and the channels on the **rising** SENDCK edge. The scan head samples them on the
  **falling** edge.
* One bit period is one SENDCK period. XY2-100 runs at 2 MHz: 500 ns per bit, 10 µs per frame. Faster variants run at
  up to 10 MHz.
* SYNC is high for bits 19 to 1 and low for bit 0, the parity bit P. A rising SYNC marks bit 19 of the next word.
* **Frame start**: the falling SENDCK edge that samples bit 19 of a frame.
* Frames follow **back to back** (SYNC low for exactly one bit period) or with **gaps** (SYNC low for longer, while
  SENDCK keeps running).
* The words towards the scan head, bit 19 first:

  +--------------------------------+--------------------------------+------------------------------------+--------------------------------+
  | Word type                      | Bits 19..17                    | Bits 16..1                         | Bit 0 (P)                      |
  +================================+================================+====================================+================================+
  | POSITION_16                    | 0 0 1                          | D15..D0                            | even parity                    |
  +--------------------------------+--------------------------------+------------------------------------+--------------------------------+
  | POSITION_18 (XY2-100-E)        | 1, then D17 D16                | D15..D0                            | odd parity                     |
  +--------------------------------+--------------------------------+------------------------------------+--------------------------------+
  | COMMAND (XY2-100-E)            | 1 1 1                          | command code (8 bits), parameter   | even parity                    |
  |                                |                                | (8 bits)                           |                                |
  +--------------------------------+--------------------------------+------------------------------------+--------------------------------+

  P is computed over bits 19 to 1. Even parity makes the number of '1' bits in all 20 bits even. An 18-bit position
  with D17 = D16 = '1' starts like a command word. Only the parity tells the two apart.

* **Status channels**: in every frame, the scan head sends one 20-bit status word per axis, each on its own line.

  * Status bit n changes on the falling SENDCK edge that samples forward bit n.
  * The controller samples it on the next rising edge. So status bit 0 is sampled on the rising edge where the
    controller starts the next frame.
  * Status words have no parity bit and no type bits. Their format is product specific. The controller selects it
    with a command word.

.. _xy2_protocol_checks:

Protocol checks
----------------------------------------------------------------------------------------------------------------------------------
:ref:`xy2_scan_head_receive_bfm` and :ref:`xy2_scan_head_expect_bfm` check the lines while they run. So do the VVC's
receive and expect commands. Each check has its own severity in :ref:`t_xy2_bfm_config`. NO_ALERT switches a check
off.

.. note::

    The checks run **only while** a scan-head receive or expect runs. Between two calls, nothing is checked: a stopped
    clock, a gap or a wrong frame there raises no alert.

    To check a link for a whole test, keep a receive running all the time:

    * Queue the VVC's receive or expect commands back to back. The VVC runs queued commands without a pause, so the
      next command checks the lines from where the last one returned.
    * A receive with skip_unchanged_frames checks every repeat frame it skips. One such receive covers a DUT that
      repeats its positions until the next change.

+------------------------+----------------------------+-------------------------------------------------------------------------------+
| Check                  | Severity                   | Raises an alert when                                                          |
+========================+============================+===============================================================================+
| Word error             | word_error_severity        | A word has a parity error, an undefined type, or a bit other than '0'/'1'.    |
|                        |                            | One alert per axis.                                                           |
+------------------------+----------------------------+-------------------------------------------------------------------------------+
| Framing                | framing_error_severity     | SYNC is high for other than 19 bit periods, or SYNC is sampled as other than  |
|                        |                            | '0'/'1' in a frame.                                                           |
+------------------------+----------------------------+-------------------------------------------------------------------------------+
| Gap                    | gap_severity               | SYNC was high and then stays low for more than clock_period +                 |
|                        |                            | clock_period_margin before the next word. The low time counts from the        |
|                        |                            | falling SYNC edge, even if that edge came before the call.                    |
+------------------------+----------------------------+-------------------------------------------------------------------------------+
| Clock period           | clock_period_severity      | Two rising SENDCK edges are less than clock_period - clock_period_margin      |
|                        |                            | apart.                                                                        |
|                        |                            |                                                                               |
|                        |                            | Or no rising edge comes within clock_period + clock_period_margin after the   |
|                        |                            | previous one (or after the call). This covers a stopped clock and a too long  |
|                        |                            | period. It is reported once, when the limit has passed.                       |
|                        |                            |                                                                               |
|                        |                            | If SENDCK has not changed since time 0 (the clock has not started yet, e.g.   |
|                        |                            | the DUT is in reset), this check starts at the first rising edge. A clock     |
|                        |                            | that never starts is reported by the timeout.                                 |
+------------------------+----------------------------+-------------------------------------------------------------------------------+
| Setup and hold         | setup_hold_severity        | SYNC or a channel in use changes less than setup_time before a falling SENDCK |
|                        |                            | edge, or less than hold_time after it. The hold time after the last edge      |
|                        |                            | (where the procedure returns) is not checked.                                 |
+------------------------+----------------------------+-------------------------------------------------------------------------------+
| Timeout                | timeout_severity           | No frame (receive) or no matching frame (expect) comes within the timeout.    |
+------------------------+----------------------------+-------------------------------------------------------------------------------+

.. _xy2_error_injection:

Error injection
----------------------------------------------------------------------------------------------------------------------------------
config.error_injection (:ref:`t_xy2_error_injection <t_xy2_error_injection>`) injects errors into the frames sent by
xy2_controller_transmit() and xy2_controller_transmit_and_receive_status():

* word(axis).invert_parity: the parity bit of that axis is inverted.
* word(axis).replace_type_bits and type_bits: for POSITION_16 and COMMAND words, bits 19..17 are replaced by
  type_bits. For a POSITION_18 word, only bit 19 is replaced, by type_bits(2). The parity bit is computed over the
  bits actually sent, with the rule of the word's own type (odd for POSITION_18, even otherwise). If invert_parity is
  also set, it is then inverted.
* Word errors do not apply to a RAW word, because a RAW word already is the line pattern. Setting a word error for an
  axis with a RAW word raises a TB_ERROR. To send any other bit pattern, use a RAW word.
* sync_high_bit_periods = M (other than 19): SYNC is high for M bit periods and then low for one. The channels send
  the bits of each word from bit 19 down, for M + 1 bit periods. If M + 1 < 20, the word is cut off. If M + 1 > 20,
  '0' bits follow.

Inverting the parity bit of a command word gives a valid 18-bit position word. The same happens the other way round
for an 18-bit position with D17 = D16 = '1'. A receiver cannot detect this as an error (see :ref:`xy2_protocol`).

.. _xy2_abbreviations:

Terms
----------------------------------------------------------------------------------------------------------------------------------
+------------------------+---------------------------------------------------------------------------------------------------------+
| Term                   | Meaning                                                                                                 |
+========================+=========================================================================================================+
| Controller             | The side that drives SENDCK, SYNC and the data channels, e.g. a scanner controller card                 |
+------------------------+---------------------------------------------------------------------------------------------------------+
| Scan head              | The side that receives the positions and commands, and optionally sends status                          |
+------------------------+---------------------------------------------------------------------------------------------------------+
| SENDCK                 | The clock from the controller; one SENDCK period is one bit period                                      |
+------------------------+---------------------------------------------------------------------------------------------------------+
| SYNC                   | The frame signal: high for bits 19 to 1 of a word, low for bit 0                                        |
+------------------------+---------------------------------------------------------------------------------------------------------+
| Frame                  | The words of all axes that share one SYNC period, and the status words sent with them                   |
+------------------------+---------------------------------------------------------------------------------------------------------+
| Repeat frame           | A frame the VVC sends on its own when no transmit command is ready, see :ref:`xy2_vvc_stream`           |
+------------------------+---------------------------------------------------------------------------------------------------------+
| Gap                    | SYNC low for more than one bit period between two words, with SENDCK running                            |
+------------------------+---------------------------------------------------------------------------------------------------------+



**********************************************************************************************************************************
VVC
**********************************************************************************************************************************
* VVC functionality is implemented in xy2_vvc.vhd
* For general information see :ref:`vvc_framework_vvc_mechanisms_and_features`.
* One VVC entity handles both roles. GC_ROLE selects the role.
* A link is usually a controller instance and a scan-head instance on the same t_xy2_if signal. It can also be one
  VVC instance and the DUT.

Entity
==================================================================================================================================

Generics
----------------------------------------------------------------------------------------------------------------------------------

+--------------------------+--------------------------------+----------------------------+-----------------------------------------------+
| Name                     | Type                           | Default                    | Description                                   |
+==========================+================================+============================+===============================================+
| GC_ROLE                  | t_xy2_role                     | CONTROLLER                 | CONTROLLER: the VVC generates SENDCK and      |
|                          |                                |                            | sends frames continuously. SCAN_HEAD: the VVC |
|                          |                                |                            | receives frames and sends status. Methods of  |
|                          |                                |                            | the other role raise a TB_ERROR.              |
+--------------------------+--------------------------------+----------------------------+-----------------------------------------------+
| GC_NUM_AXES              | natural range 2 to 3           | 2                          | Number of axes. Sets bfm_config.num_axes.     |
+--------------------------+--------------------------------+----------------------------+-----------------------------------------------+
| GC_STATUS_ENABLED        | boolean                        | false                      | The status channels are in use. Sets          |
|                          |                                |                            | bfm_config.status_enabled. When false, the    |
|                          |                                |                            | VVC does not drive or sample the status       |
|                          |                                |                            | lines. A scan head with status disabled then  |
|                          |                                |                            | drives no line at all (passive observation).  |
+--------------------------+--------------------------------+----------------------------+-----------------------------------------------+
| GC_INSTANCE_IDX          | natural                        | 1                          | Instance number to assign the VVC. Maximum    |
|                          |                                |                            | value is defined by                           |
|                          |                                |                            | C_XY2_VVC_MAX_INSTANCE_NUM - 1 in             |
|                          |                                |                            | adaptations_pkg.                              |
+--------------------------+--------------------------------+----------------------------+-----------------------------------------------+
| GC_XY2_CONFIG            | :ref:`t_xy2_bfm_config         | C_XY2_BFM_CONFIG_DEFAULT   | Configuration for the XY2 BFM. Its num_axes   |
|                          | <t_xy2_bfm_config>`            |                            | and status_enabled are ignored: the generics  |
|                          |                                |                            | above set them.                               |
+--------------------------+--------------------------------+----------------------------+-----------------------------------------------+
| GC_CMD_QUEUE_COUNT_MAX   | natural                        | C_CMD_QUEUE_COUNT_MAX      | Absolute maximum number of commands in the    |
|                          |                                |                            | VVC command queue                             |
+--------------------------+--------------------------------+----------------------------+-----------------------------------------------+
| GC_CMD_QUEUE_COUNT_THRE\ | natural                        | C_CMD_QUEUE_COUNT_THRESHO\ | An alert will be generated when reaching this |
| SHOLD                    |                                | LD                         | threshold to indicate that the command queue  |
|                          |                                |                            | is almost full. The queue will still accept   |
|                          |                                |                            | new commands until it reaches                 |
|                          |                                |                            | GC_CMD_QUEUE_COUNT_MAX.                       |
+--------------------------+--------------------------------+----------------------------+-----------------------------------------------+
| GC_CMD_QUEUE_COUNT_THRE\ | :ref:`t_alert_level`           | C_CMD_QUEUE_COUNT_THRESHO\ | Alert severity which will be used when        |
| SHOLD_SEVERITY           |                                | LD_SEVERITY                | command queue reaches                         |
|                          |                                |                            | GC_CMD_QUEUE_COUNT_THRESHOLD                  |
+--------------------------+--------------------------------+----------------------------+-----------------------------------------------+
| GC_RESULT_QUEUE_COUNT_M\ | natural                        | C_RESULT_QUEUE_COUNT_MAX   | Maximum number of unfetched results before    |
| AX                       |                                |                            | result_queue is full                          |
+--------------------------+--------------------------------+----------------------------+-----------------------------------------------+
| GC_RESULT_QUEUE_COUNT_T\ | natural                        | C_RESULT_QUEUE_COUNT_THRE\ | An alert will be issued if result queue       |
| HRESHOLD                 |                                | SHOLD                      | exceeds this count. Used for early warning if |
|                          |                                |                            | result queue is almost full. Will be ignored  |
|                          |                                |                            | if set to 0.                                  |
+--------------------------+--------------------------------+----------------------------+-----------------------------------------------+
| GC_RESULT_QUEUE_COUNT_T\ | :ref:`t_alert_level`           | C_RESULT_QUEUE_COUNT_THRE\ | Severity of alert to be initiated if          |
| HRESHOLD_SEVERITY        |                                | SHOLD_SEVERITY             | exceeding GC_RESULT_QUEUE_COUNT_THRESHOLD     |
+--------------------------+--------------------------------+----------------------------+-----------------------------------------------+

.. note::

    Default values for the cmd/result queue generics are defined in adaptations_pkg.

Signals
----------------------------------------------------------------------------------------------------------------------------------

+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| Object   | Name                 | Dir.   | Type                               | Description                                             |
+==========+======================+========+====================================+=========================================================+
| signal   | xy2_vvc_if           | inout  | :ref:`t_xy2_if <t_xy2_if>`         | The XY2 interface. Default value is                     |
|          |                      |        |                                    | init_xy2_if_signals(VOID). The VVC drives only the      |
|          |                      |        |                                    | lines of its role and leaves the others 'Z':            |
|          |                      |        |                                    |                                                         |
|          |                      |        |                                    | - Controller: sendck, sync and the channels of the axes |
|          |                      |        |                                    |   in use.                                               |
|          |                      |        |                                    | - Scan head with status enabled: the status lines of    |
|          |                      |        |                                    |   the axes in use.                                      |
|          |                      |        |                                    |                                                         |
|          |                      |        |                                    | In the controller role SENDCK, SYNC and the channels    |
|          |                      |        |                                    | are '0' at time 0. A scan head with status enabled      |
|          |                      |        |                                    | drives its status lines '0' until the first status      |
|          |                      |        |                                    | frame.                                                  |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+

.. code-block::

    -- Examples:
    i_xy2_controller : entity p2l2_vip_xy2.xy2_vvc
      generic map(
        GC_ROLE           => CONTROLLER,
        GC_NUM_AXES       => 2,
        GC_STATUS_ENABLED => true,
        GC_INSTANCE_IDX   => 1
      )
      port map(
        xy2_vvc_if => xy2_if
      );

    i_xy2_scan_head : entity p2l2_vip_xy2.xy2_vvc
      generic map(
        GC_ROLE           => SCAN_HEAD,
        GC_NUM_AXES       => 2,
        GC_STATUS_ENABLED => true,
        GC_INSTANCE_IDX   => 2
      )
      port map(
        xy2_vvc_if => xy2_if
      );

Configuration Record
==================================================================================================================================
**vvc_config** accessible via **shared_xy2_vvc_config**

+----------------------------+--------------------------------+----------------------------+---------------------------------------------+
| Record element             | Type                           | Default                    | Description                                 |
+============================+================================+============================+=============================================+
| inter_bfm_delay            | :ref:`t_inter_bfm_delay`       | C_XY2_INTER_BFM_DELAY_DEF\ | Not used by this VVC. The stream sends      |
|                            |                                | AULT                       | frames back to back, see                    |
|                            |                                |                            | :ref:`xy2_vvc_stream`.                      |
+----------------------------+--------------------------------+----------------------------+---------------------------------------------+
| cmd_queue_count_max        | natural                        | C_CMD_QUEUE_COUNT_MAX      | Maximum pending number in command queue     |
|                            |                                |                            | before queue is full. Adding additional     |
|                            |                                |                            | commands will result in an ERROR.           |
+----------------------------+--------------------------------+----------------------------+---------------------------------------------+
| cmd_queue_count_threshold  | natural                        | C_CMD_QUEUE_COUNT_THRESHO\ | An alert will be issued if command queue    |
|                            |                                | LD                         | exceeds this count. Used for early warning  |
|                            |                                |                            | if command queue is almost full. Will be    |
|                            |                                |                            | ignored if set to 0.                        |
+----------------------------+--------------------------------+----------------------------+---------------------------------------------+
| cmd_queue_count_threshol\  | :ref:`t_alert_level`           | C_CMD_QUEUE_COUNT_THRESHO\ | Severity of alert to be initiated if        |
| d_severity                 |                                | LD_SEVERITY                | exceeding cmd_queue_count_threshold         |
+----------------------------+--------------------------------+----------------------------+---------------------------------------------+
| result_queue_count_max     | natural                        | C_RESULT_QUEUE_COUNT_MAX   | Maximum number of unfetched results before  |
|                            |                                |                            | result_queue is full                        |
+----------------------------+--------------------------------+----------------------------+---------------------------------------------+
| result_queue_count_thresh\ | natural                        | C_RESULT_QUEUE_COUNT_THRE\ | An alert will be issued if result queue     |
| old                        |                                | SHOLD                      | exceeds this count. Used for early warning  |
|                            |                                |                            | if result queue is almost full. Will be     |
|                            |                                |                            | ignored if set to 0.                        |
+----------------------------+--------------------------------+----------------------------+---------------------------------------------+
| result_queue_count_thresh\ | :ref:`t_alert_level`           | C_RESULT_QUEUE_COUNT_THRE\ | Severity of alert to be initiated if        |
| old_severity               |                                | SHOLD_SEVERITY             | exceeding result_queue_count_threshold      |
+----------------------------+--------------------------------+----------------------------+---------------------------------------------+
| bfm_config                 | :ref:`t_xy2_bfm_config         | C_XY2_BFM_CONFIG_DEFAULT   | Configuration for the XY2 BFM, initialized  |
|                            | <t_xy2_bfm_config>`            |                            | from GC_XY2_CONFIG. The VVC reads it when a |
|                            |                                |                            | command executes.                           |
|                            |                                |                            |                                             |
|                            |                                |                            | Exceptions: error_injection is copied when  |
|                            |                                |                            | the method is called (see                   |
|                            |                                |                            | :ref:`xy2_vvc_error_injection`). The SENDCK |
|                            |                                |                            | timing is read at every rising edge.        |
|                            |                                |                            |                                             |
|                            |                                |                            | num_axes and status_enabled are set by the  |
|                            |                                |                            | generics. Changing them raises a TB_ERROR   |
|                            |                                |                            | at the next command, and the VVC sets them  |
|                            |                                |                            | back.                                       |
+----------------------------+--------------------------------+----------------------------+---------------------------------------------+
| msg_id_panel               | t_msg_id_panel                 | C_VVC_MSG_ID_PANEL_DEFAULT | VVC dedicated message ID panel. See         |
|                            |                                |                            | :ref:`vvc_framework_verbosity_ctrl` for how |
|                            |                                |                            | to use verbosity control.                   |
+----------------------------+--------------------------------+----------------------------+---------------------------------------------+
| skip_unchanged_frames      | boolean                        | false                      | Scan head: a receive skips frames that are  |
|                            |                                |                            | equal to the frame returned by the previous |
|                            |                                |                            | receive, see                                |
|                            |                                |                            | :ref:`xy2_scan_head_receive_vvc`            |
+----------------------------+--------------------------------+----------------------------+---------------------------------------------+

.. note::

    cmd/result queue parameters in the configuration record are unused and will be removed in v3.0, use instead the entity generic constants.

The configuration record can be accessed from the Central Testbench Sequencer through the shared variable array, e.g. ::

    shared_xy2_vvc_config(C_XY2_CONTROLLER_IDX).bfm_config.clock_period    := 250 ns;
    shared_xy2_vvc_config(C_XY2_CONTROLLER_IDX).bfm_config.clock_high_time := 125 ns;

Status Record
==================================================================================================================================
**vvc_status** accessible via **shared_xy2_vvc_status**

.. include:: rst_snippets/vip_vvc_status.rst

Methods
==================================================================================================================================
* All VVC procedures are defined in vvc_methods_pkg.vhd (dedicated to this VVC).
* See :ref:`vvc_framework_methods` for procedures which are common to all VVCs.
* It is also possible to send a multicast to all instances of a VVC with ALL_INSTANCES as parameter for vvc_instance_idx.
* All parameters in brackets are optional.
* The xy2_controller_* procedures are for an instance with GC_ROLE = CONTROLLER. The xy2_scan_head_* procedures are
  for GC_ROLE = SCAN_HEAD. A procedure of the other role raises a TB_ERROR, and the command does nothing.
* In the receiving procedures, data_routing comes after msg, with the default NA. The official UVVM VIPs put it
  before msg.

.. note::

    Some parameters in the VVC procedures are unconstrained for flexibility. However, the maximum sizes of such parameters need to
    be defined for the VVC framework. For this VVC, the following maximum values can be configured from adaptations_pkg:

      +--------------------------------------------+--------------------------------------+
      | C_XY2_VVC_CMD_STRING_MAX_LENGTH            | Maximum **msg** length               |
      +--------------------------------------------+--------------------------------------+


.. _xy2_controller_transmit_vvc:

xy2_controller_transmit()
----------------------------------------------------------------------------------------------------------------------------------
Adds a transmit command to the XY2 VVC executor queue, which will run as soon as all preceding commands have completed.
When the command runs, the VVC sends the frame at the next frame boundary (see :ref:`xy2_vvc_stream`), with the BFM
:ref:`xy2_controller_transmit_bfm` procedure.

* Queued transmits are sent back to back.
* The command completes at the falling SENDCK edge where the scan head samples the last bit.
* For what the VVC sends between transmit commands, see :ref:`xy2_vvc_stream`.
* bfm_config.error_injection is copied when this procedure is called, see :ref:`xy2_vvc_error_injection`.
* Raises a TB_ERROR and sends nothing if an axis in use has NO_WORD, or an axis beyond GC_NUM_AXES has a word.

.. code-block::

    xy2_controller_transmit(VVCT, vvc_instance_idx, words, msg, [scope])

+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| Object   | Name                 | Dir.   | Type                               | Description                                             |
+==========+======================+========+====================================+=========================================================+
| signal   | VVCT                 | inout  | t_vvc_target_record                | VVC target type compiled into each VVC in order to      |
|          |                      |        |                                    | differentiate between VVCs                              |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | vvc_instance_idx     | in     | integer                            | Instance number of the VVC                              |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | words                | in     | :ref:`t_xy2_axis_words             | The words of the frame, one per axis: a word for each   |
|          |                      |        | <t_xy2_axis_words>`                | axis in use (GC_NUM_AXES), NO_WORD for the others. A    |
|          |                      |        |                                    | RAW word is sent unchanged.                             |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | msg                  | in     | string                             | A custom message to be appended in the log/alert        |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | scope                | in     | string                             | Describes the scope from which the log/alert            |
|          |                      |        |                                    | originates. Default value is C_VVC_CMD_SCOPE_DEFAULT    |
|          |                      |        |                                    | defined in adaptations_pkg.                             |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+

.. code-block::

    -- Examples:
    xy2_controller_transmit(XY2_VVCT, 1, xy2_axis_words(xy2_position_16(x"8000"), xy2_position_16(x"8000")), "Centre", C_SCOPE);
    xy2_controller_transmit(XY2_VVCT, 1, xy2_axis_words(xy2_position_16(x"FFFF"), xy2_position_16(x"0000")), "Corner");


.. _xy2_controller_transmit_and_receive_status_vvc:

xy2_controller_transmit_and_receive_status()
----------------------------------------------------------------------------------------------------------------------------------
Adds a transmit-and-receive-status command to the XY2 VVC executor queue, which will run as soon as all preceding
commands have completed. When the command runs, the VVC sends the frame as :ref:`xy2_controller_transmit_vvc` does,
with the BFM :ref:`xy2_controller_transmit_and_receive_status_bfm` procedure. It also receives the status that the scan
head sends in the same frame.

* The status is one RAW word per status line in use, with its 20 bits.
* The command completes at the rising SENDCK edge that samples status bit 0. Queued frames stay back to back.

The status will not be returned in this procedure call since it is non-blocking for the sequencer/caller, but it will
be stored in the VVC for a potential future fetch (see example with fetch_result below). If data_routing is set to
TO_SB, the status will be sent to the XY2 VVC dedicated scoreboard where it will be checked against the expected value
(provided by the testbench).

* Raises a TB_ERROR and sends nothing if GC_STATUS_ENABLED = false.
* Also raises a TB_ERROR and sends nothing with an injected SYNC length, because such a frame has no 20-bit status.
* bfm_config.error_injection is copied when this procedure is called, see :ref:`xy2_vvc_error_injection`.

.. code-block::

    xy2_controller_transmit_and_receive_status(VVCT, vvc_instance_idx, words, msg, [data_routing, [scope]])

+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| Object   | Name                 | Dir.   | Type                               | Description                                             |
+==========+======================+========+====================================+=========================================================+
| signal   | VVCT                 | inout  | t_vvc_target_record                | VVC target type compiled into each VVC in order to      |
|          |                      |        |                                    | differentiate between VVCs                              |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | vvc_instance_idx     | in     | integer                            | Instance number of the VVC                              |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | words                | in     | :ref:`t_xy2_axis_words             | The words of the frame, one per axis: a word for each   |
|          |                      |        | <t_xy2_axis_words>`                | axis in use (GC_NUM_AXES), NO_WORD for the others. A    |
|          |                      |        |                                    | RAW word is sent unchanged.                             |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | msg                  | in     | string                             | A custom message to be appended in the log/alert        |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | data_routing         | in     | :ref:`t_data_routing`              | Where the received words go. NA (default): stored in    |
|          |                      |        |                                    | the VVC for fetch_result(). TO_SB: sent to the XY2 VVC  |
|          |                      |        |                                    | scoreboard, see `Scoreboard`_.                          |
|          |                      |        |                                    |                                                         |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | scope                | in     | string                             | Describes the scope from which the log/alert            |
|          |                      |        |                                    | originates. Default value is C_VVC_CMD_SCOPE_DEFAULT    |
|          |                      |        |                                    | defined in adaptations_pkg.                             |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+

.. code-block::

    -- Examples:
    xy2_controller_transmit_and_receive_status(XY2_VVCT, 1, xy2_axis_words(xy2_position_16(x"8000"), xy2_position_16(x"8000")), "Centre, read status", NA, C_SCOPE);
    xy2_controller_transmit_and_receive_status(XY2_VVCT, 1, xy2_axis_words(xy2_position_16(x"8000"), xy2_position_16(x"8000")), "Status to scoreboard", TO_SB);

    -- Example with fetch_result() call: Result is placed in v_result
    variable v_cmd_idx : natural;                   -- Command index for the last command
    variable v_result  : t_xy2_received_axis_words; -- Result of the command
    xy2_controller_transmit_and_receive_status(XY2_VVCT, 1, xy2_axis_words(xy2_position_16(x"8000"), xy2_position_16(x"8000")), "Centre, read status");
    v_cmd_idx := get_last_received_cmd_idx(XY2_VVCT, 1);
    await_completion(XY2_VVCT, 1, v_cmd_idx, 100 us, "Wait for the frame");
    fetch_result(XY2_VVCT, 1, v_cmd_idx, v_result, "Fetching the status");

.. hint::

    :ref:`t_vvc_result` is defined in vvc_cmd_pkg.vhd as a subtype of t_xy2_received_axis_words. It is not visible
    through vvc_context, so declare the result variable as t_xy2_received_axis_words.


.. _xy2_controller_receive_status_vvc:

xy2_controller_receive_status()
----------------------------------------------------------------------------------------------------------------------------------
Adds a receive-status command to the XY2 VVC executor queue, which will run as soon as all preceding commands have
completed. When the command runs, the VVC sends one repeat frame: the last position word of each axis (see
:ref:`xy2_vvc_stream`). It receives the status of that frame as :ref:`xy2_controller_transmit_and_receive_status_vvc`
does. Use it to read status without sending new words.

* Raises a TB_ERROR if GC_STATUS_ENABLED = false.
* Also raises a TB_ERROR before every axis in use has sent a position word, because there is no frame to repeat yet.

.. code-block::

    xy2_controller_receive_status(VVCT, vvc_instance_idx, msg, [data_routing, [scope]])

+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| Object   | Name                 | Dir.   | Type                               | Description                                             |
+==========+======================+========+====================================+=========================================================+
| signal   | VVCT                 | inout  | t_vvc_target_record                | VVC target type compiled into each VVC in order to      |
|          |                      |        |                                    | differentiate between VVCs                              |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | vvc_instance_idx     | in     | integer                            | Instance number of the VVC                              |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | msg                  | in     | string                             | A custom message to be appended in the log/alert        |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | data_routing         | in     | :ref:`t_data_routing`              | Where the received words go. NA (default): stored in    |
|          |                      |        |                                    | the VVC for fetch_result(). TO_SB: sent to the XY2 VVC  |
|          |                      |        |                                    | scoreboard, see `Scoreboard`_.                          |
|          |                      |        |                                    |                                                         |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | scope                | in     | string                             | Describes the scope from which the log/alert            |
|          |                      |        |                                    | originates. Default value is C_VVC_CMD_SCOPE_DEFAULT    |
|          |                      |        |                                    | defined in adaptations_pkg.                             |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+

.. code-block::

    -- Examples:
    xy2_controller_receive_status(XY2_VVCT, 1, "Status of the next frame", NA, C_SCOPE);
    xy2_controller_receive_status(XY2_VVCT, 1, "Status to scoreboard", TO_SB);


.. _xy2_controller_insert_gap_vvc:

xy2_controller_insert_gap()
----------------------------------------------------------------------------------------------------------------------------------
Adds an insert-gap command to the XY2 VVC executor queue, which will run as soon as all preceding commands have
completed. When the command runs, the VVC holds SYNC low for num_bit_periods bit periods after the current frame.

* SENDCK keeps running, and the channels are '0'.
* With the parity bit of the frame before, SYNC is low for num_bit_periods + 1 bit periods in total.
* After the gap, the next transmit follows, or repeat frames if there is none.
* The command completes at the falling SENDCK edge of the last gap bit.
* terminate_current_command ends the gap at the next bit boundary.

.. code-block::

    xy2_controller_insert_gap(VVCT, vvc_instance_idx, num_bit_periods, msg, [scope])

+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| Object   | Name                 | Dir.   | Type                               | Description                                             |
+==========+======================+========+====================================+=========================================================+
| signal   | VVCT                 | inout  | t_vvc_target_record                | VVC target type compiled into each VVC in order to      |
|          |                      |        |                                    | differentiate between VVCs                              |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | vvc_instance_idx     | in     | integer                            | Instance number of the VVC                              |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | num_bit_periods      | in     | positive                           | Length of the gap in bit periods                        |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | msg                  | in     | string                             | A custom message to be appended in the log/alert        |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | scope                | in     | string                             | Describes the scope from which the log/alert            |
|          |                      |        |                                    | originates. Default value is C_VVC_CMD_SCOPE_DEFAULT    |
|          |                      |        |                                    | defined in adaptations_pkg.                             |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+

.. code-block::

    -- Examples:
    xy2_controller_insert_gap(XY2_VVCT, 1, 5, "Gap of 5 bit periods", C_SCOPE);


.. _xy2_scan_head_receive_vvc:

xy2_scan_head_receive()
----------------------------------------------------------------------------------------------------------------------------------
Adds a receive command to the XY2 VVC executor queue, which will run as soon as all preceding commands have completed.
When the command runs, the executor calls the BFM :ref:`xy2_scan_head_receive_bfm` procedure. It returns the first
frame that starts after the command starts. The :ref:`xy2_protocol_checks` run while the command executes.

The received words will not be returned in this procedure call since it is non-blocking for the sequencer/caller, but
they will be stored in the VVC for a potential future fetch (see example with fetch_result below). If data_routing is
set to TO_SB, the type and value of the words will be sent to the XY2 VVC dedicated scoreboard where they will be
checked against the expected value (provided by the testbench). A receive that gets no frame (timeout or terminate)
sends nothing to the scoreboard. Its own alert reports it. A word with a parity error keeps its type and value, so it
matches the expected word in the scoreboard. Only the word-error alert reports the parity error.

**skip_unchanged_frames**: while a controller has nothing new to send, it repeats the last positions. So many frames on
the line are equal. With shared_xy2_vvc_config(idx).skip_unchanged_frames = true, a receive skips every frame that is
equal to the frame the previous receive returned (same line bits on every axis). A position held by repeat frames is
then returned once.

* The comparison is by content. A frame that the controller sends again with the same words is skipped too.
* An expect does not change the reference.
* The first receive has no reference and returns the next frame. The same applies to the first receive after the
  option was off for a command.
* The skipped frames count against bfm_config.timeout. Set the timeout above the longest time the controller holds one
  position.
* One log message (id_for_bfm) names the returned frame and the number of skipped frames.

.. code-block::

    xy2_scan_head_receive(VVCT, vvc_instance_idx, msg, [data_routing, [scope]])

+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| Object   | Name                 | Dir.   | Type                               | Description                                             |
+==========+======================+========+====================================+=========================================================+
| signal   | VVCT                 | inout  | t_vvc_target_record                | VVC target type compiled into each VVC in order to      |
|          |                      |        |                                    | differentiate between VVCs                              |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | vvc_instance_idx     | in     | integer                            | Instance number of the VVC                              |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | msg                  | in     | string                             | A custom message to be appended in the log/alert        |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | data_routing         | in     | :ref:`t_data_routing`              | Where the received words go. NA (default): stored in    |
|          |                      |        |                                    | the VVC for fetch_result(). TO_SB: sent to the XY2 VVC  |
|          |                      |        |                                    | scoreboard, see `Scoreboard`_.                          |
|          |                      |        |                                    |                                                         |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | scope                | in     | string                             | Describes the scope from which the log/alert            |
|          |                      |        |                                    | originates. Default value is C_VVC_CMD_SCOPE_DEFAULT    |
|          |                      |        |                                    | defined in adaptations_pkg.                             |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+

.. code-block::

    -- Examples:
    xy2_scan_head_receive(XY2_VVCT, 2, "Next frame", NA, C_SCOPE);
    xy2_scan_head_receive(XY2_VVCT, 2, "Next frame to scoreboard", TO_SB);

    -- Example with fetch_result() call: Result is placed in v_result
    variable v_cmd_idx : natural;                   -- Command index for the last command
    variable v_result  : t_xy2_received_axis_words; -- Result of the command
    xy2_scan_head_receive(XY2_VVCT, 2, "Next frame");
    v_cmd_idx := get_last_received_cmd_idx(XY2_VVCT, 2);
    await_completion(XY2_VVCT, 2, v_cmd_idx, 100 us, "Wait for the frame");
    fetch_result(XY2_VVCT, 2, v_cmd_idx, v_result, "Fetching the received frame");

    -- Example with skip_unchanged_frames: returns the next new position
    shared_xy2_vvc_config(2).skip_unchanged_frames := true;
    xy2_scan_head_receive(XY2_VVCT, 2, "Next new position", TO_SB);


.. _xy2_scan_head_expect_vvc:

xy2_scan_head_expect()
----------------------------------------------------------------------------------------------------------------------------------
Adds an expect command to the XY2 VVC executor queue, which will run as soon as all preceding commands have completed.
When the command runs, the executor calls the BFM :ref:`xy2_scan_head_expect_bfm` procedure. It receives frames until
one matches words_exp (type and value on the GC_NUM_AXES axes in use), or until max_receptions frames have been
received. The :ref:`xy2_protocol_checks` run while the command executes.

.. code-block::

    xy2_scan_head_expect(VVCT, vvc_instance_idx, words_exp, msg, [max_receptions, [timeout, [alert_level, [scope]]]])

+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| Object   | Name                 | Dir.   | Type                               | Description                                             |
+==========+======================+========+====================================+=========================================================+
| signal   | VVCT                 | inout  | t_vvc_target_record                | VVC target type compiled into each VVC in order to      |
|          |                      |        |                                    | differentiate between VVCs                              |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | vvc_instance_idx     | in     | integer                            | Instance number of the VVC                              |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | words_exp            | in     | :ref:`t_xy2_axis_words             | The expected words. Use the same word types as the      |
|          |                      |        | <t_xy2_axis_words>`                | controller sends.                                       |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | msg                  | in     | string                             | A custom message to be appended in the log/alert        |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | max_receptions       | in     | natural                            | Maximum number of frames to receive, the matching one   |
|          |                      |        |                                    | included. 0 means no limit: only the timeout ends the   |
|          |                      |        |                                    | wait. Default value is 1.                               |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | timeout              | in     | time                               | Maximum time to wait for a matching frame.              |
|          |                      |        |                                    | C_UNDEFINED_TIME (default) uses bfm_config.timeout. 0   |
|          |                      |        |                                    | ns means no timeout. max_receptions = 0 with no timeout |
|          |                      |        |                                    | raises a TB_ERROR, because the expect could wait        |
|          |                      |        |                                    | forever.                                                |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | alert_level          | in     | :ref:`t_alert_level`               | Severity of the alert when max_receptions frames have   |
|          |                      |        |                                    | been received and none matched. Default value is ERROR. |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | scope                | in     | string                             | Describes the scope from which the log/alert            |
|          |                      |        |                                    | originates. Default value is C_VVC_CMD_SCOPE_DEFAULT    |
|          |                      |        |                                    | defined in adaptations_pkg.                             |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+

.. code-block::

    -- Examples:
    xy2_scan_head_expect(XY2_VVCT, 2, xy2_axis_words(xy2_position_16(x"8000"), xy2_position_16(x"8000")), "Centre", 1, C_UNDEFINED_TIME, ERROR, C_SCOPE);
    xy2_scan_head_expect(XY2_VVCT, 2, xy2_axis_words(xy2_position_16(x"FFFF"), xy2_position_16(x"0000")), "Corner within 10 frames", 10);


.. _xy2_scan_head_transmit_status_vvc:

xy2_scan_head_transmit_status()
----------------------------------------------------------------------------------------------------------------------------------
Adds a transmit-status command to the XY2 VVC executor queue, which will run as soon as all preceding commands have
completed. The status is sent in the next status frame only. After that, bfm_config.default_status is sent again
(see :ref:`xy2_vvc_status`).

* The command completes at once. So a receive or expect queued right after it receives the frame that carries this
  status.
* The status of an earlier call may not have gone out yet. Then the command first waits until the frame of that
  status has started. This way, consecutive calls go out in consecutive frames.
* This wait ends at bfm_config.timeout (0 ns: no timeout), with an alert with timeout_severity.
  terminate_current_command also ends it. In both cases the status is not sent.
* Raises a TB_ERROR if GC_STATUS_ENABLED = false, or if a status word on an axis in use is not RAW.

.. code-block::

    xy2_scan_head_transmit_status(VVCT, vvc_instance_idx, status, msg, [scope])

+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| Object   | Name                 | Dir.   | Type                               | Description                                             |
+==========+======================+========+====================================+=========================================================+
| signal   | VVCT                 | inout  | t_vvc_target_record                | VVC target type compiled into each VVC in order to      |
|          |                      |        |                                    | differentiate between VVCs                              |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | vvc_instance_idx     | in     | integer                            | Instance number of the VVC                              |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | status               | in     | :ref:`t_xy2_axis_words             | The status words: RAW words (built with xy2_raw()) on   |
|          |                      |        | <t_xy2_axis_words>`                | the axes in use, NO_WORD on the others                  |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | msg                  | in     | string                             | A custom message to be appended in the log/alert        |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+
| constant | scope                | in     | string                             | Describes the scope from which the log/alert            |
|          |                      |        |                                    | originates. Default value is C_VVC_CMD_SCOPE_DEFAULT    |
|          |                      |        |                                    | defined in adaptations_pkg.                             |
+----------+----------------------+--------+------------------------------------+---------------------------------------------------------+

.. code-block::

    -- Examples:
    xy2_scan_head_transmit_status(XY2_VVCT, 2, xy2_axis_words(xy2_raw(x"0000A"), xy2_raw(x"0000B")), "Status of the next frame", C_SCOPE);

    -- Default status of every frame without a transmit-status command:
    shared_xy2_vvc_config(2).bfm_config.default_status := xy2_axis_words(xy2_raw(x"00001"), xy2_raw(x"00001"));


Activity Watchdog
==================================================================================================================================
.. include:: rst_snippets/vip_activity_watchdog.rst


Transaction Info
==================================================================================================================================
.. include:: rst_snippets/vip_transaction_info.rst

.. table:: XY2 transaction info record fields. Transaction Type: t_base_transaction (BT) - accessible via **shared_xy2_vvc_transaction_info.bt**

    +----------------------------+--------------------------------+--------------------------------+-----------------------------------------+
    | Info field                 | Type                           | Default                        | Description                             |
    +============================+================================+================================+=========================================+
    | operation                  | t_operation                    | NO_OPERATION                   | Current VVC operation, e.g.             |
    |                            |                                |                                | INSERT_DELAY, CONTROLLER_TRANSMIT,      |
    |                            |                                |                                | SCAN_HEAD_RECEIVE                       |
    +----------------------------+--------------------------------+--------------------------------+-----------------------------------------+
    | words                      | :ref:`t_xy2_axis_words         | all C_XY2_NO_WORD              | Controller transmit commands: the words |
    |                            | <t_xy2_axis_words>`            |                                | sent. Receive-status: the words of its  |
    |                            |                                |                                | repeat frame. Scan-head receive: the    |
    |                            |                                |                                | words received, set when the command    |
    |                            |                                |                                | completes.                              |
    +----------------------------+--------------------------------+--------------------------------+-----------------------------------------+
    | words_exp                  | :ref:`t_xy2_axis_words         | all C_XY2_NO_WORD              | Scan-head expect: the expected words    |
    |                            | <t_xy2_axis_words>`            |                                |                                         |
    +----------------------------+--------------------------------+--------------------------------+-----------------------------------------+
    | status                     | :ref:`t_xy2_axis_words         | all C_XY2_NO_WORD              | Controller status commands: the status  |
    |                            | <t_xy2_axis_words>`            |                                | received, set when the command          |
    |                            |                                |                                | completes. Scan-head transmit-status:   |
    |                            |                                |                                | the status sent.                        |
    +----------------------------+--------------------------------+--------------------------------+-----------------------------------------+
    | error_injection            | :ref:`t_xy2_error_injection    | C_XY2_NO_ERROR_INJECTION       | Controller transmit commands: the error |
    |                            | <t_xy2_error_injection>`       |                                | injection, as copied when the method    |
    |                            |                                |                                | was called                              |
    +----------------------------+--------------------------------+--------------------------------+-----------------------------------------+
    | num_bit_periods            | natural                        | 0                              | Controller insert-gap: the length of    |
    |                            |                                |                                | the gap                                 |
    +----------------------------+--------------------------------+--------------------------------+-----------------------------------------+
    | vvc_meta                   | t_vvc_meta                     | C_VVC_META_DEFAULT             | VVC meta data of the executing VVC      |
    |                            |                                |                                | command                                 |
    +----------------------------+--------------------------------+--------------------------------+-----------------------------------------+
    | -> msg                     | string                         | ""                             | Message of executing VVC command        |
    +----------------------------+--------------------------------+--------------------------------+-----------------------------------------+
    | -> cmd_idx                 | integer                        | -1                             | Command index of executing VVC command  |
    +----------------------------+--------------------------------+--------------------------------+-----------------------------------------+
    | transaction_status         | :ref:`t_transaction_status`    | INACTIVE                       | Set to IN_PROGRESS and COMPLETED during |
    |                            |                                |                                | a transaction                           |
    +----------------------------+--------------------------------+--------------------------------+-----------------------------------------+

A field that the command does not use keeps its default. transaction_status is IN_PROGRESS while the command executes,
and COMPLETED when it has completed. The received words and the received status are set at completion.

More information can be found in :ref:`Essential Mechanisms - Distribution of Transaction Info <vvc_framework_transaction_info>`.


Scoreboard
==================================================================================================================================
This VVC has built in Scoreboard functionality where data can be routed by setting the TO_SB parameter in supported method
calls, i.e. xy2_scan_head_receive(), xy2_controller_transmit_and_receive_status() and xy2_controller_receive_status().
Note that the data is only stored in the scoreboard and not accessible with the fetch_result() method when the TO_SB
parameter is applied. The XY2 scoreboard is accessible from the testbench as a shared variable ``xy2_vvc_sb``, located
in the vvc_methods_pkg.vhd, e.g. ::

    xy2_vvc_sb.add_expected(2, xy2_axis_words(xy2_position_16(x"8000"), xy2_position_16(x"8000")), "Centre");

The scoreboard element is t_xy2_axis_words: the words of one frame. The type and value of each axis are compared.

* A scan head sends the received frames: the decoded words, see :ref:`t_xy2_received_word <t_xy2_received_word>`.
* A parity error is reported by the receive's own alert, not by the scoreboard.
* A frame with a framing error is RAW on every axis. So it does not match an expected frame of position words.
* A controller sends the received status frames, as RAW words. Add them as expected with xy2_raw(), e.g. ::

    xy2_vvc_sb.add_expected(1, xy2_axis_words(xy2_raw(x"0000A"), xy2_raw(x"0000B")), "Status");

See the :ref:`vip_scoreboard` for a complete list of available commands and additional information. All of the listed Generic
Scoreboard commands are available for the XY2 VVC scoreboard using the ``xy2_vvc_sb``.


Compilation
==================================================================================================================================
The XY2 VVC must be compiled with VHDL-2008 or newer. It is dependent on the following libraries:

    * UVVM Utility Library (UVVM-Util)
    * UVVM VVC Framework
    * Bitvis VIP Scoreboard
    * XY2 BFM

Before compiling the XY2 VVC, assure that uvvm_util, uvvm_vvc_framework and bitvis_vip_scoreboard have been compiled.

See :ref:`Essential Mechanisms - Compile Scripts <vvc_framework_compile_scripts>` for information about compile scripts.

.. table:: Compile order for the XY2 VVC

    +------------------------------+------------------------------------------------+-------------------------------------------------+
    | Compile to library           | File                                           | Comment                                         |
    +==============================+================================================+=================================================+
    | p2l2_vip_xy2                 | xy2_bfm_pkg.vhd                                | XY2 BFM                                         |
    +------------------------------+------------------------------------------------+-------------------------------------------------+
    | p2l2_vip_xy2                 | transaction_pkg.vhd                            | XY2 transaction package with DTT types,         |
    |                              |                                                | constants, etc.                                 |
    +------------------------------+------------------------------------------------+-------------------------------------------------+
    | p2l2_vip_xy2                 | vvc_cmd_pkg.vhd                                | XY2 VVC command types and operations            |
    +------------------------------+------------------------------------------------+-------------------------------------------------+
    | p2l2_vip_xy2                 | ../uvvm_vvc_framework/src_target_dependent/t\  | UVVM VVC target support package, compiled into  |
    |                              | d_target_support_pkg.vhd                       | this VVC library                                |
    +------------------------------+------------------------------------------------+-------------------------------------------------+
    | p2l2_vip_xy2                 | ../uvvm_vvc_framework/src_target_dependent/t\  | Common UVVM framework methods compiled into the |
    |                              | d_vvc_framework_common_methods_pkg.vhd         | this VVC library                                |
    +------------------------------+------------------------------------------------+-------------------------------------------------+
    | p2l2_vip_xy2                 | vvc_sb_pkg.vhd                                 | XY2 VVC scoreboard                              |
    +------------------------------+------------------------------------------------+-------------------------------------------------+
    | p2l2_vip_xy2                 | vvc_methods_pkg.vhd                            | XY2 VVC methods                                 |
    +------------------------------+------------------------------------------------+-------------------------------------------------+
    | p2l2_vip_xy2                 | ../uvvm_vvc_framework/src_target_dependent/t\  | UVVM queue package for this VVC                 |
    |                              | d_queue_pkg.vhd                                |                                                 |
    +------------------------------+------------------------------------------------+-------------------------------------------------+
    | p2l2_vip_xy2                 | ../uvvm_vvc_framework/src_target_dependent/t\  | UVVM VVC entity support compiled into this VVC  |
    |                              | d_vvc_entity_support_pkg.vhd                   | library                                         |
    +------------------------------+------------------------------------------------+-------------------------------------------------+
    | p2l2_vip_xy2                 | xy2_vvc.vhd                                    | XY2 VVC                                         |
    +------------------------------+------------------------------------------------+-------------------------------------------------+
    | p2l2_vip_xy2                 | vvc_context.vhd                                | XY2 VVC context file                            |
    +------------------------------+------------------------------------------------+-------------------------------------------------+

Simulator compatibility and setup
----------------------------------------------------------------------------------------------------------------------------------
.. include:: rst_snippets/simulator_compatibility.rst


Additional Documentation
==================================================================================================================================
For additional documentation on the XY2-100 protocol, please see :ref:`xy2_additional_doc`.

.. important::

    * This VIP implements the XY2-100 interface for the controller and the scan head, see :ref:`xy2_additional_doc`.
    * This VIP is not a complete XY2-100 protocol checker, only the listed checks are made.
    * Unwanted Transaction Detection is not supported. The controller streams frames and the scan head sends status
      all the time, so there is no idle time in which activity would be unwanted.

.. _xy2_vvc_sendck:

SENDCK generation
----------------------------------------------------------------------------------------------------------------------------------
A controller instance generates SENDCK from time 0 until the end of the simulation, also when no commands are queued.

* SENDCK is '0' at time 0. The first low phase uses the values of GC_XY2_CONFIG.
* At every rising edge, the VVC reads bfm_config.clock_period and clock_high_time from shared_xy2_vvc_config. A change
  takes effect at the next clock period.
* Change both values together, and before the first frame. The protocol requires a constant clock during operation,
  and the VVC does not wait for the end of a frame to apply a change.
* A pair is valid when 0 ns < clock_high_time < clock_period. An invalid pair raises a TB_ERROR, and SENDCK keeps the
  last valid values. The TB_ERROR is raised once, until the configuration changes again.
* If GC_XY2_CONFIG is invalid, SENDCK uses the values of C_XY2_BFM_CONFIG_DEFAULT, and a TB_ERROR is raised.
* insert_delay() with a number of cycles waits that many times bfm_config.clock_period.

.. _xy2_vvc_stream:

Continuous stream
----------------------------------------------------------------------------------------------------------------------------------
A controller instance sends frames all the time, as real controllers do:

* A **frame boundary** is the rising SENDCK edge after the parity bit of a frame, or after a gap bit.
* At every frame boundary, the VVC sends the frame of the next queued transmit command. A transmit command waits at
  most one frame for the next frame boundary.
* When no transmit command is ready, the VVC sends a **repeat frame**: each axis sends the last position word it
  sent. Command words, RAW words and injected errors are never repeated.
* The stream starts once every axis in use has sent at least one position word. Until then, a frame boundary without a
  transmit command gives a gap of one bit period (SYNC and the channels '0').
* insert_delay() lets the stream run. Repeat frames hold the positions, and the next frame is sent at the first frame
  boundary after the delay.
* await_completion() returns when the last command has completed. The stream keeps running.
* Repeat frames are not logged one by one. Instead, there is one log message (id_for_bfm) each time the VVC starts
  repeating, after a transmitted frame or after a gap.

.. _xy2_vvc_status:

Status channels
----------------------------------------------------------------------------------------------------------------------------------
With GC_STATUS_ENABLED = true, a scan-head instance sends a status word on each status line in use, in every frame:

* the status of a :ref:`xy2_scan_head_transmit_status_vvc` command, for one frame;
* otherwise bfm_config.default_status.

The status is sent whether or not a receive or expect command is running. A default status with a word other than RAW
on an axis in use raises a TB_ERROR, once until it changes. No status is sent while it is invalid.

A controller instance with GC_STATUS_ENABLED = true samples the status lines in the frames of
:ref:`xy2_controller_transmit_and_receive_status_vvc` and :ref:`xy2_controller_receive_status_vvc`.

.. _xy2_vvc_error_injection:

Error injection
----------------------------------------------------------------------------------------------------------------------------------
The VVC injects errors into the frame of one transmit command, with bfm_config.error_injection, as the BFM does (see
:ref:`xy2_error_injection`):

* xy2_controller_transmit() and xy2_controller_transmit_and_receive_status() copy error_injection from
  shared_xy2_vvc_config(vvc_instance_idx) **when they are called**. The other configuration elements are read when the
  command executes.
* So: set error_injection, call transmit, and set it back. The error goes into exactly this frame.
* Repeat frames never carry injected errors.
* A transmit to ALL_INSTANCES is sent without error injection. It raises a TB_ERROR if error injection is set in any
  instance.

.. code-block::

    -- Examples:
    shared_xy2_vvc_config(1).bfm_config.error_injection.word(AXIS_Y).invert_parity := true;
    xy2_controller_transmit(XY2_VVCT, 1, xy2_axis_words(xy2_position_16(x"8000"), xy2_position_16(x"8000")), "Parity error on Y");
    shared_xy2_vvc_config(1).bfm_config.error_injection := C_XY2_NO_ERROR_INJECTION;

.. include:: rst_snippets/ip_disclaimer.rst
