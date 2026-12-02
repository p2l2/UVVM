-----------------------------------------------------------
-- Directory structure                                   --
-----------------------------------------------------------

- p2l2_vip_xy2      : A VIP that uses UVVM
  - doc             : Quick Reference for BFM and VVC
  - script          : Compile scripts
  - src             : XY2 VIP BFM and VVC source code
  - tb              : XY2 VIP testbenches

This VIP supports the XY2-100 serial interface for galvanometer scan heads and
can be used as controller and scan head.

IMPORTANT
The VIP models the interface single-ended and active high. Differential lines
(RS-422) need an adapter in the testbench. Device-specific meanings of command
and status words are not interpreted.
