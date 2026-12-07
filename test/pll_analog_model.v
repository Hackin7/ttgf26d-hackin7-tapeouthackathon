/*
 * Copyright (c) 2026 Hackin7
 * SPDX-License-Identifier: Apache-2.0
 *
 * SIMULATION ONLY - real-number behavioral model of the full-custom hackin7_pll_analog macro
 * (iverilog). NOT part of the Tiny Tapeout source_files (src/pll_analog_bb.v is the
 * black box used for synthesis).
 *
 * Charge pump : I = Icp * (up - dn), Icp = (icp + 1) * 2.5 uA  [2.5 uA .. 20 uA],
 *               minus IOFF_FRAC*Icp (constant sink) when cp_offset = 1.
 *               UP raises the VCO frequency.
 * Loop filter : 3rd-order type-II, R1 = 24 kOhm in series with C1 = 10 pF, C2 = 0.75 pF
 *               in parallel. zero 663 kHz, pole 9.5 MHz.
 *               Solved exactly (closed form) between events, events = every up/dn/
 *               config change and every VCO period -> no time-step error, the CP charge
 *               of short PFD pulses is integrated exactly.
 * Vc range    : VC_MIN..VC_MAX = 0..1.5 V (control range; the CP output is clamped to
 *               it, i.e. the CP compliance ends at the control range limits).
 * VCO         : f_vco = FMIN_band + (FMAX_band - FMIN_band) * (Vc - VC_MIN)/(VC_MAX - VC_MIN)
 *                 band 0 : 650 MHz .. 1.8  GHz  (fastest)
 *                 band 1 : 430 MHz .. 1.25 GHz
 *                 band 2 : 300 MHz .. 900  MHz
 *                 band 3 : 230 MHz .. 700  MHz  (slowest)
 * ckv         : f_vco / 2 (TSPC divide-by-2 inside the macro). ckv edges are scheduled
 *               from an ideal (real-valued) phase, so the 1 ps simulator resolution does
 *               not accumulate frequency error.
 * pll_en = 0  : ckv held low, CP off, loop filter discharged to Vc = VC_MIN (slowest
 *               frequency of the band) - assumption about the analog enable behavior.
 *
 * Loop @ band 1, f_vco = 800 MHz (N_dig = 16 at 25 MHz, f_vco/f_ref = 32), Icp = 10 uA:
 * crossover ~0.8 MHz, phase margin ~45 deg; locks within ~10 us at f_ref = 25 MHz.
 */

`timescale 1ns / 1ps
`default_nettype none

module hackin7_pll_analog #(
    parameter real ICP_UNIT  = 2.5e-6,
    parameter real IOFF_FRAC = 0.05,
    parameter real R1        = 24.0e3,
    parameter real C1        = 10.0e-12,
    parameter real C2        = 0.75e-12,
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
    output reg  ckv
);
  localparam real CT  = C1 + C2;                  // total capacitance
  localparam real TAU = R1 * C1 * C2 / (C1 + C2); // R1 * (C1 series C2)

  wire [2:0] icp      = {icp2, icp1, icp0};
  wire [1:0] vco_band = {band1, band0};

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
        // rail: the CP output saturates (compliance) and C1 relaxes to the rail through
        // R1 (R1*C1 = 240 ns, approximated as instantaneous) -> no I*R1 step when the
        // pump stops at a rail
        if (vc > VC_MAX) begin
          vc = VC_MAX;
          d  = 0.0;
          q  = CT * VC_MAX;
        end else if (vc < VC_MIN) begin
          vc = VC_MIN;
          d  = 0.0;
          q  = CT * VC_MIN;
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

  // VCO + divide-by-2: ckv toggles once per VCO period
  always begin
    if (pll_en !== 1'b1) begin
      ckv   = 1'b0;
      f_vco = 0.0;
      wait (pll_en === 1'b1);
      t_ideal = $realtime;
    end else begin
      advance;
      f_vco   = band_freq(vco_band, vc);
      t_ideal = t_ideal + 1.0e9 / f_vco;
      #(t_ideal - $realtime);
      if (pll_en === 1'b1) ckv = ~ckv;
    end
  end
endmodule
