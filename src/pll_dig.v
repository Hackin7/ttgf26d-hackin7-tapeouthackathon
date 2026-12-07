/*
 * Copyright (c) 2026 Hackin7
 * SPDX-License-Identifier: Apache-2.0
 *
 * pll_dig : fast digital part of the fractional-N PLL hard macro (pll_core).
 *
 * Hardened separately with the 3.3 V cells (gf180mcu_as_sc_mcu7t3v3), CKV up to 1.2 GHz.
 * See pll_dig.sdc for the matching timing constraints.
 *
 * Clock domains
 *   ckv    : VCO clock (<= 1.2 GHz). Prescaler, FB retiming, output divider.
 *   pre    : prescaler output = ckv/4 or ckv/5 (<= 300 MHz). Pulse-swallow counters.
 *   fbclk  : frame clock, one rising edge per feedback period (= f_ref when locked,
 *            >= 12 ckv cycles). Sigma-delta modulator + config register.
 *   ref_clk: reference, only used by the PFD.
 *
 * Feedback division per frame k: N_k = n_int + y_k (y_k = MASH output), clamped to >= 12.
 *   N_k = 4*P + S,  P = N_k >> 2, S = N_k[1:0]; the prescaler runs /5 for the first S
 *   PRE cycles of the frame and /4 for the remaining P-S cycles.
 */

`default_nettype none
`ifdef SIM
`timescale 1ns / 1ps
`endif

module pll_dig (
    input  wire        ckv,         // VCO clock
    input  wire        ref_clk,     // reference clock (PFD only)
    input  wire        rst_n,       // async active-low reset (de-assert synchronized per domain)
    input  wire [7:0]  n_int,       // integer part of N          (quasi-static, loaded on cfg_toggle)
    input  wire [23:0] n_frac,      // fractional part of N / 2^24 (quasi-static, loaded on cfg_toggle)
    input  wire [1:0]  sdm_order,   // 0 int-N, 1..3 MASH order    (quasi-static, loaded on cfg_toggle)
    input  wire        sdm_dither,  // LSB dither                  (quasi-static, loaded on cfg_toggle)
    input  wire        cfg_toggle,  // toggles on every config change (resynchronized into fbclk domain)
    input  wire [3:0]  div_sel,     // output divider select, f(ck_out) = f_vco / 2^(div_sel+1) (quasi-static)
    output wire        up,          // PFD up   (to charge pump)
    output wire        dn,          // PFD down (to charge pump)
    output wire        ck_out,      // divided output clock, retimed by ckv
    output wire        ck_mon,      // f_vco / 1024, retimed by ckv
    output wire        fb_mon       // feedback clock / 2
);

  // ---------------------------------------------------------------------------
  // Clocks / resets
  // ---------------------------------------------------------------------------
  // (* keep *): stable net names for the generated clocks in pll_dig.sdc
  (* keep *) wire pre;     // prescaler output clock (DMP flop "p", copy of "a")
  (* keep *) wire fbclk;   // frame clock (PRE-domain flop "first")
  wire       rst_v_n;      // reset, ckv domain
  wire       rst_p_n;      // reset, PRE domain
  wire       rst_f_n;      // reset, fbclk domain

  pll_rst_sync u_rs_v (.clk(ckv),   .arst_n(rst_n), .rst_n_o(rst_v_n));
  pll_rst_sync u_rs_p (.clk(pre),   .arst_n(rst_n), .rst_n_o(rst_p_n));
  pll_rst_sync u_rs_f (.clk(fbclk), .arst_n(rst_n), .rst_n_o(rst_f_n));

  // ---------------------------------------------------------------------------
  // Dual-modulus prescaler /4 /5 (ckv domain) + FB retiming
  // ---------------------------------------------------------------------------
  wire mc;                 // modulus control from PRE domain (1 = /5)
  wire smp;                // DMP phase flag: 1 during the 4th ckv cycle of every PRE cycle
  wire fb_pre;             // frame flag in the PRE domain (data copy "first_d")
  reg  fb_rt;              // FB retimed to ckv -> PFD

  pll_dmp45 u_dmp (
      .ckv  (ckv),
      .rst_n(rst_v_n),
      .mc   (mc),
      .pre  (pre),
      .smp  (smp)
  );

  // FB retiming: sample the PRE-domain frame flag (rising edge = frame start) on
  // the same ckv edge on which the DMP samples MC, i.e. 3 ckv cycles after the PRE
  // rising edge -> FB edge = VCO edge with a fixed latency of 3 ckv cycles.
  // D input is a single MUX2 (select = DMP state flop e).
  always @(posedge ckv or negedge rst_v_n)
    if (!rst_v_n)  fb_rt <= 1'b0;
    else if (smp)  fb_rt <= fb_pre;

  // ---------------------------------------------------------------------------
  // Pulse-swallow counters (PRE domain)
  // ---------------------------------------------------------------------------
  wire [6:0] p_load;       // P-1 for the next frame (fbclk domain register)
  wire [1:0] s_load;       // S   for the next frame (fbclk domain register)

  pll_swallow u_swc (
      .pre    (pre),
      .rst_n  (rst_p_n),
      .p_load (p_load),
      .s_load (s_load),
      .mc     (mc),
      .first  (fbclk),
      .first_d(fb_pre),
      .fb_mon (fb_mon)
  );

  // ---------------------------------------------------------------------------
  // Sigma-delta modulator + config (fbclk domain)
  // ---------------------------------------------------------------------------
  pll_sdm u_sdm (
      .clk        (fbclk),
      .rst_n      (rst_f_n),
      .n_int      (n_int),
      .n_frac     (n_frac),
      .sdm_order  (sdm_order),
      .sdm_dither (sdm_dither),
      .cfg_toggle (cfg_toggle),
      .p_load     (p_load),
      .s_load     (s_load)
  );

  // ---------------------------------------------------------------------------
  // PFD
  // ---------------------------------------------------------------------------
  pll_pfd u_pfd (
      .ref_in(ref_clk),
      .fb_in (fb_rt),
      .up    (up),
      .dn    (dn)
  );

  // ---------------------------------------------------------------------------
  // Output divider (ckv domain)
  // ---------------------------------------------------------------------------
  pll_outdiv u_odiv (
      .ckv    (ckv),
      .rst_n  (rst_v_n),
      .div_sel(div_sel),
      .ck_out (ck_out),
      .ck_mon (ck_mon)
  );

endmodule


// =============================================================================
// Reset synchronizer: asynchronous assert, synchronous de-assert (2 flops)
// =============================================================================
module pll_rst_sync (
    input  wire clk,
    input  wire arst_n,
    output wire rst_n_o
);
  reg [1:0] s;
  always @(posedge clk or negedge arst_n)
    if (!arst_n) s <= 2'b00;
    else         s <= {s[0], 1'b1};
  assign rst_n_o = s[1];
endmodule


// =============================================================================
// Dual-modulus prescaler /4 (mc=0) or /5 (mc=1), fully synchronous to ckv.
//
//   a <= ~(b | c)      NOR2
//   b <= a             wire
//   e <= a & b         AND2  (e = 1 during state "010", the 4th cycle)
//   c <= e & mc        AND2  (mc sampled only when e = 1)
//
//   state (a b c) sequence:  /4: 000 100 110 010 | 000 ...
//                            /5: 000 100 110 010 001 | 000 ...
//   PRE = a rises on the ckv edge entering 100.  MC (launched by that PRE edge) is
//   sampled 3 ckv edges later (edge leaving 010) -> 3 ckv cycles (2.5 ns @1.2 GHz) for
//   PRE clock-tree insertion + clk->q of the MC flop.  Every one of the 32 states of
//   (a,b,c,e,p) converges into the main cycle within a few ckv cycles (self-starting,
//   no reset needed in HW; checked by test_pll_dig.test_dmp_self_start).
//   Max logic depth between ckv flops: 1 gate.
//   PRE is taken from "p", a copy of "a" that drives only the PRE clock tree (keeps
//   clock and data nets separate for STA and unloads the critical flop "a").
//   p <= ~(b | c | e) equals a <= ~(b | c) in every state of the cycle (e = 1 only in
//   state 010 where b = 1); the different gate keeps synthesis from merging the flops.
// =============================================================================
module pll_dmp45 (
    input  wire ckv,
    input  wire rst_n,
    input  wire mc,
    output wire pre,
    output wire smp
);
  reg a, b, c, e;
  reg p;
  always @(posedge ckv or negedge rst_n)
    if (!rst_n) begin
      a <= 1'b0;
      p <= 1'b0;
      b <= 1'b0;
      c <= 1'b0;
      e <= 1'b0;
    end else begin
      a <= ~(b | c);
      p <= ~(b | c | e);
      b <= a;
      e <= a & b;
      c <= e & mc;
    end
  assign pre = p;
  assign smp = e;
endmodule


// =============================================================================
// Pulse-swallow counters, PRE domain (<= 300 MHz).
//   pc : down counter P-1 .. 0 (PRE cycles left in the frame)
//   pz : registered (pc == 0)  -> last PRE cycle of the frame
//   sc : swallow counter, mc = registered (cycle index < S)
//   first : 1 during the first PRE cycle of a frame. Its rising edge is the frame
//           boundary (exactly N_k ckv cycles apart) and is used as fbclk.
//   first_d: data copy for the FB retiming flop (clock and data nets kept separate):
//           first_d = ~pz, i.e. low only in the last PRE cycle of the frame -> same
//           rising edge as first (the PFD only uses rising edges).
// Requires P >= 3 (N >= 12), guaranteed by the clamp in pll_sdm.
// =============================================================================
module pll_swallow (
    input  wire       pre,
    input  wire       rst_n,
    input  wire [6:0] p_load,   // P - 1 (>= 2)
    input  wire [1:0] s_load,   // S
    output reg        mc,
    output reg        first,
    output reg        first_d,
    output reg        fb_mon
);
  reg [6:0] pc;
  reg       pz;
  reg [1:0] sc;

  always @(posedge pre or negedge rst_n)
    if (!rst_n) begin
      pc      <= 7'd0;
      pz      <= 1'b1;         // first PRE edge after reset starts a frame
      sc      <= 2'd0;
      mc      <= 1'b0;
      first   <= 1'b0;
      first_d <= 1'b0;
      fb_mon  <= 1'b0;
    end else begin
      first   <= pz;
      first_d <= pz | (pc != 7'd1);   // = ~(next pz)
      pz      <= ~pz & (pc == 7'd1);
      if (pz) begin            // frame start: load next N
        pc     <= p_load;
        sc     <= s_load;
        mc     <= (s_load != 2'd0);
        fb_mon <= ~fb_mon;
      end else begin
        pc <= pc - 7'd1;
        sc <= (sc == 2'd0) ? 2'd0 : sc - 2'd1;
        mc <= sc[1];           // (sc - 1) != 0
      end
    end
endmodule


// =============================================================================
// MASH-1-1-1 sigma-delta modulator, 24-bit, pipelined, clocked by fbclk.
//
//   Stage i adds the *registered* residue of stage i-1 (no cascaded 24-bit adders):
//     C1 = X - (1-z^-1)E1, C2 = z^-1 E1 - (1-z^-1)E2, C3 = z^-1 E2 - (1-z^-1)E3
//   Noise cancellation with matched delays:
//     Y = z^-2 C1 + z^-1 (1-z^-1) C2 + (1-z^-1)^2 C3 = z^-2 X - (1-z^-1)^3 E3
//   Output ranges: order1 0..1, order2 -1..+2, order3 -3..+4.
//   N_k = n_int + y_k, clamped to >= 12, registered as (P-1, S) for the counters.
//   The config is loaded only when the resynchronized cfg_toggle changes (or once
//   after reset).
// =============================================================================
module pll_sdm (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [7:0]  n_int,
    input  wire [23:0] n_frac,
    input  wire [1:0]  sdm_order,
    input  wire        sdm_dither,
    input  wire        cfg_toggle,
    output reg  [6:0]  p_load,
    output reg  [1:0]  s_load
);
  // config resync / atomic load
  reg        tg1, tg2, tg3, init;
  reg [7:0]  nint_r;
  reg [23:0] frac_r;
  reg [1:0]  ord_r;
  reg        dith_r;
  // accumulators / carries
  reg [23:0] acc1, acc2, acc3;
  reg        c1, c1d1, c1d2;
  reg        c2, c2d1, c2d2;
  reg        c3, c3d1, c3d2;
  reg [14:0] lfsr;

  wire        dbit = dith_r & lfsr[0];
  wire [24:0] s1   = {1'b0, acc1} + {1'b0, frac_r} + {24'd0, dbit};
  wire [24:0] s2   = {1'b0, acc2} + {1'b0, acc1};
  wire [24:0] s3   = {1'b0, acc3} + {1'b0, acc2};

  // noise cancellation network (4-bit two's complement)
  wire [3:0] t1 = {3'd0, c1d2};
  wire [3:0] t2 = {3'd0, c2d1} - {3'd0, c2d2};
  wire [3:0] t3 = {3'd0, c3} - {2'd0, c3d1, 1'b0} + {3'd0, c3d2};
  reg  [3:0] y;
  always @* begin
    case (ord_r)
      2'd0:    y = 4'd0;
      2'd1:    y = t1;
      2'd2:    y = t1 + t2;
      default: y = t1 + t2 + t3;
    endcase
  end
  wire [9:0] nk  = {2'b00, nint_r} + {{6{y[3]}}, y};               // 10-bit signed
  wire       nlo = nk[9] | (nk[8:0] < 9'd12);
  wire [8:0] nc  = nlo ? 9'd12 : nk[8:0];

  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      tg1    <= 1'b0;
      tg2    <= 1'b0;
      tg3    <= 1'b0;
      init   <= 1'b1;
      nint_r <= 8'd16;
      frac_r <= 24'd0;
      ord_r  <= 2'd0;
      dith_r <= 1'b0;
      acc1   <= 24'd0;
      acc2   <= 24'd0;
      acc3   <= 24'd0;
      {c1, c1d1, c1d2} <= 3'b000;
      {c2, c2d1, c2d2} <= 3'b000;
      {c3, c3d1, c3d2} <= 3'b000;
      lfsr   <= 15'h4A5D;
      p_load <= 7'd3;          // N = 16 until the config is loaded
      s_load <= 2'd0;
    end else begin
      tg1 <= cfg_toggle;
      tg2 <= tg1;
      tg3 <= tg2;
      if (init || (tg2 ^ tg3)) begin
        init   <= 1'b0;
        nint_r <= n_int;
        frac_r <= n_frac;
        ord_r  <= sdm_order;
        dith_r <= sdm_dither;
      end
      {c1, acc1} <= s1;
      {c2, acc2} <= s2;
      {c3, acc3} <= s3;
      c1d1 <= c1;  c1d2 <= c1d1;
      c2d1 <= c2;  c2d2 <= c2d1;
      c3d1 <= c3;  c3d2 <= c3d1;
      lfsr <= {lfsr[13:0], lfsr[14] ^ lfsr[13]};
      p_load <= nc[8:2] - 7'd1;
      s_load <= nc[1:0];
    end
endmodule


// =============================================================================
// Tri-state phase-frequency detector.
// Behavioral: replaced by explicit cell instances for hardening.
// (ports are ref_in / fb_in because "ref" is a SystemVerilog keyword)
// =============================================================================
module pll_pfd (
    input  wire ref_in,
    input  wire fb_in,
    output reg  up,
    output reg  dn
);
  wire rst;
`ifdef SIM
  // reset delay (anti dead-zone): both outputs high for ~250 ps at lock
  assign #(0.25) rst = up & dn;
  initial begin
    up = 1'b0;
    dn = 1'b0;
  end
`else
  assign rst = up & dn;
`endif
  always @(posedge ref_in or posedge rst)
    if (rst) up <= 1'b0;
    else     up <= 1'b1;
  always @(posedge fb_in or posedge rst)
    if (rst) dn <= 1'b0;
    else     dn <= 1'b1;
endmodule


// =============================================================================
// Output divider: 16-bit synchronous counter on ckv + 2-stage registered 16:1 mux.
//   bits 0..3  : fully synchronous, toggle enables precomputed one cycle ahead
//                (each flop D = 1 gate: INV / XOR2 / AND2..AND4)
//   e4         : registered carry (= 1 when bits 3..0 == 15), one cycle in 16
//   bits 4..15 : incremented when e4 = 1. The incrementer path hi -> hi is a
//                16-cycle multicycle path (see SDC); only the e4 -> MUX2 select
//                path is single-cycle.
//   ck_out     : cnt[div_sel] through two MUX4 stages, each registered on ckv
//                (constant 2-cycle latency for every div_sel), so every output
//                transition is a ckv edge.
//   ck_mon     : cnt[9] retimed (f_vco / 1024).
// =============================================================================
module pll_outdiv (
    input  wire       ckv,
    input  wire       rst_n,
    input  wire [3:0] div_sel,
    output reg        ck_out,
    output reg        ck_mon
);
  reg  [3:0]  lo;
  reg         e2, e3, e4;
  (* keep *) reg [11:0] hi;  // name referenced by the multicycle constraint in pll_dig.sdc
  reg  [3:0]  m;
  wire [15:0] cnt = {hi, lo};

  always @(posedge ckv or negedge rst_n)
    if (!rst_n) begin
      lo     <= 4'd0;
      e2     <= 1'b0;
      e3     <= 1'b0;
      e4     <= 1'b0;
      hi     <= 12'd0;
      m      <= 4'd0;
      ck_out <= 1'b0;
      ck_mon <= 1'b0;
    end else begin
      lo[0] <= ~lo[0];
      lo[1] <= lo[1] ^ lo[0];
      lo[2] <= lo[2] ^ e2;
      lo[3] <= lo[3] ^ e3;
      e2    <= lo[1] & ~lo[0];                    // next (lo[1:0] == 3)
      e3    <= lo[2] & lo[1] & ~lo[0];            // next (lo[2:0] == 7)
      e4    <= lo[3] & lo[2] & lo[1] & ~lo[0];    // next (lo == 15)
      if (e4) hi <= hi + 12'd1;
      m[0]   <= cnt[{2'd0, div_sel[1:0]}];
      m[1]   <= cnt[{2'd1, div_sel[1:0]}];
      m[2]   <= cnt[{2'd2, div_sel[1:0]}];
      m[3]   <= cnt[{2'd3, div_sel[1:0]}];
      ck_out <= m[div_sel[3:2]];
      ck_mon <= cnt[9];
    end
endmodule
