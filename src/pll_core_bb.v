/*
 * Copyright (c) 2026 Hackin7
 * SPDX-License-Identifier: Apache-2.0
 *
 * Black-box declaration of the pll_core hard macro (port list only).
 * For synthesis/lint of the TT top level (e.g. as a blackbox/extra Verilog model in
 * the hardening config). NOT listed in info.yaml source_files and not used in
 * simulation (simulation uses src/pll_core_model.v).
 */

`default_nettype none

/* verilator lint_off UNUSEDSIGNAL */
/* verilator lint_off UNDRIVEN */
(* blackbox *)
module pll_core (
`ifdef USE_POWER_PINS
    inout  wire        VPWR,
    inout  wire        VGND,
`endif
    input  wire        ref_clk,
    input  wire        rst_n,
    input  wire        pll_en,
    input  wire [7:0]  n_int,
    input  wire [23:0] n_frac,
    input  wire [1:0]  sdm_order,
    input  wire        sdm_dither,
    input  wire        cfg_toggle,
    input  wire [2:0]  icp,
    input  wire        cp_offset,
    input  wire [1:0]  vco_band,
    input  wire [3:0]  div_sel,
    output wire        ck_out,
    output wire        ck_mon,
    output wire        fb_mon
);
endmodule
/* verilator lint_on UNDRIVEN */
/* verilator lint_on UNUSEDSIGNAL */
