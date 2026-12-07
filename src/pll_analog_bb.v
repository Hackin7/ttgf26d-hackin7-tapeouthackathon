/*
 * Copyright (c) 2026 Hackin7
 * SPDX-License-Identifier: Apache-2.0
 *
 * Black-box declaration of the full-custom hackin7_pll_analog macro (port list only).
 *   up/dn     : charge pump (up raises f_vco, dn lowers it)
 *   pll_en    : enable (0: VCO stopped, ckv low)
 *   icp2..0   : charge-pump current, Icp = (icp + 1) * 2.5 uA
 *   cp_offset : small constant charge-pump offset current
 *   band1..0  : VCO band, 0 = fastest .. 3 = slowest
 *   ckv       : f_vco / 2 (TSPC divide-by-2 after the VCO)
 * NOT listed in info.yaml source_files; simulation uses test/pll_analog_model.v.
 */

`default_nettype none

/* verilator lint_off UNUSEDSIGNAL */
/* verilator lint_off UNDRIVEN */
(* blackbox *)
module hackin7_pll_analog (
`ifdef USE_POWER_PINS
    inout  wire vdd,
    inout  wire vss,
`endif
    input  wire up,
    input  wire dn,
    input  wire pll_en,
    input  wire icp0,
    input  wire icp1,
    input  wire icp2,
    input  wire cp_offset,
    input  wire band0,
    input  wire band1,
    output wire ckv
);
endmodule
/* verilator lint_on UNDRIVEN */
/* verilator lint_on UNUSEDSIGNAL */
