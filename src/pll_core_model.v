/*
 * Copyright (c) 2026 Hackin7
 * SPDX-License-Identifier: Apache-2.0
 *
 * SIMULATION ONLY - behavioral model of the pll_core hard macro.
 * NOT part of the Tiny Tapeout source_files (pll_core is a black box there).
 *
 *   pll_core = pll_dig (synthesizable RTL, src/pll_dig.v) + pll_analog (model below)
 */

`timescale 1ns / 1ps
`default_nettype none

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
  wire ckv, up, dn;

  pll_analog ana (
      .up       (up),
      .dn       (dn),
      .pll_en   (pll_en),
      .icp      (icp),
      .cp_offset(cp_offset),
      .vco_band (vco_band),
      .ckv      (ckv)
  );

  pll_dig dig (
      .ckv       (ckv),
      .ref_clk   (ref_clk),
      .rst_n     (rst_n),
      .n_int     (n_int),
      .n_frac    (n_frac),
      .sdm_order (sdm_order),
      .sdm_dither(sdm_dither),
      .cfg_toggle(cfg_toggle),
      .div_sel   (div_sel),
      .up        (up),
      .dn        (dn),
      .ck_out    (ck_out),
      .ck_mon    (ck_mon),
      .fb_mon    (fb_mon)
  );
endmodule


// =============================================================================
// pll_analog : real-number behavioral model (iverilog), simulation only.
//
// Charge pump : I = ICP_UNIT*(icp+1)*(up - dn)  [10 uA .. 80 uA],
//               minus IOFF_FRAC*Icp (constant sink) when cp_offset = 1.
//               UP raises the VCO frequency in this model (the real circuit has the
//               opposite Vc polarity, which does not matter here).
// Loop filter : 3rd-order type-II, R1 = 6 kOhm in series with C1 = 40 pF, C2 = 3 pF
//               in parallel. zero 663 kHz, pole 9.5 MHz.
//               Solved exactly (closed form) between events, events = every up/dn/
//               config change and every VCO half period -> no time-step error, the
//               CP charge of short PFD pulses is integrated exactly.
// Vc range    : VC_MIN..VC_MAX = 0..1.5 V (control range; the CP output is clamped to
//               it, i.e. the CP compliance ends at the control range limits).
// VCO         : f = FMIN_band + (FMAX_band - FMIN_band) * (Vc - VC_MIN)/(VC_MAX - VC_MIN)
//                 band 0 : 650 MHz .. 1.8  GHz  (Kv 767 MHz/V)
//                 band 1 : 430 MHz .. 1.25 GHz  (Kv 547 MHz/V)
//                 band 2 : 300 MHz .. 900  MHz  (Kv 400 MHz/V)
//                 band 3 : 230 MHz .. 700  MHz  (Kv 313 MHz/V)
//               ckv edges are scheduled from an ideal (real-valued) phase, so the 1 ps
//               simulator resolution does not accumulate frequency error.
// pll_en = 0  : ckv held low, CP off, loop filter discharged to Vc = VC_MIN (slowest
//               frequency of the band) - assumption about the analog enable behavior.
//
// Loop @ band 1, N = 32, Icp = 40 uA: crossover ~0.8 MHz, phase margin ~45 deg;
// @ Icp = 80 uA: ~1.3 MHz, ~55 deg. Locks within ~10 us at f_ref = 25 MHz.
// =============================================================================
module pll_analog #(
    parameter real ICP_UNIT  = 10.0e-6,
    parameter real IOFF_FRAC = 0.05,
    parameter real R1        = 6.0e3,
    parameter real C1        = 40.0e-12,
    parameter real C2        = 3.0e-12,
    parameter real VC_MIN    = 0.0,
    parameter real VC_MAX    = 1.5,
    parameter real B0_FMIN   = 650.0e6,
    parameter real B0_FMAX   = 1800.0e6,
    parameter real B1_FMIN   = 430.0e6,
    parameter real B1_FMAX   = 1250.0e6,
    parameter real B2_FMIN   = 300.0e6,
    parameter real B2_FMAX   = 900.0e6,
    parameter real B3_FMIN   = 230.0e6,
    parameter real B3_FMAX   = 700.0e6
) (
    input  wire       up,
    input  wire       dn,
    input  wire       pll_en,
    input  wire [2:0] icp,
    input  wire       cp_offset,
    input  wire [1:0] vco_band,
    output reg        ckv
);
  localparam real CT  = C1 + C2;                 // total capacitance
  localparam real TAU = R1 * C1 * C2 / (C1 + C2); // R1 * (C1 series C2)

  real q;       // total charge on C1 + C2 [C]
  real d;       // voltage across R1 (Vc - V_C1) [V]
  real vc;      // control voltage [V]
  real i_cp;    // charge pump current applied since t_last [A]
  real t_last;  // time of last state update [s]
  real f_vco;   // current VCO frequency [Hz]
  real t_ideal; // ideal time of the next ckv edge [ns]

  // advance the loop filter state to the current simulation time
  task advance;
    real t, dt, ex, dinf;
    begin
      t  = $realtime * 1.0e-9;
      dt = t - t_last;
      if (dt > 0.0) begin
        ex   = $exp(-dt / TAU);
        dinf = i_cp * R1 * C1 / CT;
        d    = dinf + (d - dinf) * ex;
        q    = q + i_cp * dt;
        vc   = (q + C1 * d) / CT;
        if (vc > VC_MAX) begin
          vc = VC_MAX;
          q  = CT * VC_MAX - C1 * d;
        end else if (vc < VC_MIN) begin
          vc = VC_MIN;
          q  = CT * VC_MIN - C1 * d;
        end
      end
      t_last = t;
    end
  endtask

  function real band_freq(input [1:0] band, input real v);
    real x;
    begin
      x = (v - VC_MIN) / (VC_MAX - VC_MIN);
      case (band)
        2'd0:    band_freq = B0_FMIN + (B0_FMAX - B0_FMIN) * x;
        2'd2:    band_freq = B2_FMIN + (B2_FMAX - B2_FMIN) * x;
        2'd3:    band_freq = B3_FMIN + (B3_FMAX - B3_FMIN) * x;
        default: band_freq = B1_FMIN + (B1_FMAX - B1_FMIN) * x;  // band 1 (also for X)
      endcase
    end
  endfunction

  initial begin
    q       = CT * VC_MIN;
    d       = 0.0;
    vc      = VC_MIN;
    i_cp    = 0.0;
    t_last  = 0.0;
    f_vco   = 0.0;
    t_ideal = 0.0;
    ckv     = 1'b0;
  end

  // charge pump: update the current at every input change
  always @(up or dn or pll_en or icp or cp_offset) begin
    advance;
    if (pll_en !== 1'b1) begin
      i_cp = 0.0;
      d    = 0.0;
      vc   = VC_MIN;
      q    = CT * VC_MIN;
    end else begin
      i_cp = ICP_UNIT * (icp + 1) * (((up === 1'b1) ? 1.0 : 0.0) - ((dn === 1'b1) ? 1.0 : 0.0));
      if (cp_offset === 1'b1) i_cp = i_cp - IOFF_FRAC * ICP_UNIT * (icp + 1);
    end
  end

  // VCO
  always begin
    if (pll_en !== 1'b1) begin
      ckv   = 1'b0;
      f_vco = 0.0;
      wait (pll_en === 1'b1);
      t_ideal = $realtime;
    end else begin
      advance;
      f_vco   = band_freq(vco_band, vc);
      t_ideal = t_ideal + 0.5e9 / f_vco;
      #(t_ideal - $realtime);
      if (pll_en === 1'b1) ckv = ~ckv;
    end
  end
endmodule
