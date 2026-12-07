/*
 * Copyright (c) 2026 Hackin7
 * SPDX-License-Identifier: Apache-2.0
 *
 * Fractional-N PLL 500 MHz - 1.5 GHz : Tiny Tapeout top level (slow digital, clk domain).
 *
 *   - pin mode / I2C register mode configuration (cfg_toggle -> atomic load in pll_dig)
 *   - I2C slave (address 0x30 | {A1, A0}, A1/A0 = ui[7:6])
 *   - 4 clock channels (in hackin7_pll_dig): per channel EN / K / PHASE / HALF, SYNC
 *   - frequency counter on ck_mon (f_vco/1024), lock detect, monitor enable (MON_EN)
 *   - VCO band search (AUTOBAND), runaway recovery (AUTO_RECOVER), open-loop force
 *   - two hard macros: hackin7_pll_dig (fast digital, 3.3 V cells) and
 *     hackin7_pll_analog (full custom)
 *     (black boxes here: src/pll_dig_bb.v, src/pll_analog_bb.v; simulation uses
 *      src/pll_dig.v and test/pll_analog_model.v)
 *
 * No range clamps: every configuration field goes to the hardware raw. The hardware
 * limits are documented in docs/info.md (out-of-range values give wrong or wrapped
 * counts, nothing locks up permanently).
 */

`default_nettype none

module tt_um_hackin7_tapeouthackathon (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when the design is powered, so you can ignore it
    input  wire       clk,      // clock = PLL reference
    input  wire       rst_n     // reset_n - low to reset
);

  localparam [7:0] CHIP_ID = 8'hA7;
  localparam [1:0] AB_K    = 2'd3;     // AUTOBAND: AB_K+1 = 4 windows without lock per band
  // implemented clock channels (4 = CH0..CH3; 3 drops CH3, saves ~1.5k um2 here).
  // Must match NCH in src/pll_dig.v.
  localparam       NCH     = 4;

  // ---------------------------------------------------------------------------
  // Reset: asynchronous assert, synchronous de-assert
  // ---------------------------------------------------------------------------
  reg [1:0] rst_s;
  always @(posedge clk or negedge rst_n)
    if (!rst_n) rst_s <= 2'b00;
    else        rst_s <= {rst_s[0], 1'b1};
  wire rstn = rst_s[1];

  // ---------------------------------------------------------------------------
  // Free-running clk-domain timer: FCNT gate windows (2^G clk cycles) and the
  // cfg_toggle pacing (one slot every 256 clk cycles).
  // ---------------------------------------------------------------------------
  reg  [16:0] wcnt;
  wire [17:0] wnext   = {1'b0, wcnt} + 18'd1;
  wire        slot    = &wcnt[7:0];               // every 256 clk cycles

  always @(posedge clk or negedge rstn)
    if (!rstn) wcnt <= 17'd0;
    else       wcnt <= wnext[16:0];

  // ---------------------------------------------------------------------------
  // Pin-mode N_INT (ui[5:0]): sampled continuously while pll_dig is in reset (so it
  // loads the pin value at start-up) and then once per 256 clk cycles (slot). A difference
  // between the pins and the sample at a slot re-samples and flips cfg_toggle
  // (see below). ICP / K pins (uio[6:2]) and the I2C address pins (ui[7:6]) are
  // static and used directly.
  // ---------------------------------------------------------------------------
  reg       pll_rstn;   // pll_dig reset: released while the PLL is enabled (see below)
  reg [5:0] pin_s;
  always @(posedge clk)
    if (!pll_rstn || slot) pin_s <= ui_in[5:0];

  // ---------------------------------------------------------------------------
  // I2C slave
  // ---------------------------------------------------------------------------
  wire       sda_oe;
  wire [4:0] i2c_ptr;
  wire       wr_stb;
  wire [4:0] wr_addr;
  wire [7:0] wr_data;
  wire       rd_busy;
  reg  [7:0] rd_data;

  hackin7_i2c_slave u_i2c (
      .clk    (clk),
      .rst_n  (rstn),
      .addr   ({5'b01100, ui_in[7:6]}),   // 0x30 | {A1, A0}
      .scl_i  (uio_in[1]),
      .sda_i  (uio_in[0]),
      .sda_oe (sda_oe),
      .ptr    (i2c_ptr),
      .wr_stb (wr_stb),
      .wr_addr(wr_addr),
      .wr_data(wr_data),
      .rd_busy(rd_busy),
      .rd_data(rd_data)
  );

  // ---------------------------------------------------------------------------
  // Register file (drives the macros directly, no staging copy)
  // ---------------------------------------------------------------------------
  reg  [5:0]  ctrl;     // {cp_offset, dither, sdm_order[1:0], i2c_mode, pll_en}
  reg  [7:0]  nint;
  reg  [15:0] frac;
  reg  [2:0]  icp;      // charge pump current code
  reg  [4:0]  gexp;     // FCNT gate exponent G (window 2^G clk cycles)
  reg  [7:0]  tol;      // lock tolerance (units of 4/256)
  reg  [5:0]  cfg2;     // {force_dn, force_up, autoband, auto_recover, vco_band[1:0]}
  reg  [4:0]  chcfg [0:3];  // per channel {EN, HALF, K[2:0]}
  reg  [6:0]  chph  [0:3];  // per channel PHASE[6:0] (ckv cycles)
  reg  [1:0]  clkctl;   // {MON_EN, MULTI_OUT}
  reg         sync_tg;  // toggles on every SYNC request (resynchronized in pll_dig)

  // a write to CTRL (0x00) or FRAC[15:8] (0x03) flips cfg_toggle -> pll_dig loads
  // N_INT / N_FRAC / order / dither atomically at its next frame boundary
  wire commit = wr_stb & ((wr_addr == 5'h00) | (wr_addr == 5'h03));

  integer n;
  always @(posedge clk or negedge rstn)
    if (!rstn) begin
      ctrl    <= 6'h01;
      nint    <= 8'd16;
      frac    <= 16'd0;
      icp     <= 3'd3;            // 10 uA
      gexp    <= 5'd16;
      tol     <= 8'd4;
      cfg2    <= 6'h0D;           // autoband = 1, auto_recover = 1, vco_band = 1
      for (n = 0; n < 4; n = n + 1) begin
        chcfg[n] <= (n == 0) ? 5'h14 : 5'h00;   // CH0: EN = 1, K = 4
        chph[n]  <= 7'd0;
      end
      clkctl  <= 2'b10;           // MON_EN = 1, MULTI_OUT = 0
      sync_tg <= 1'b0;
    end else if (wr_stb) begin
      case (wr_addr)
        5'h00: ctrl       <= wr_data[5:0];
        5'h01: nint       <= wr_data;
        5'h02: frac[7:0]  <= wr_data;
        5'h03: frac[15:8] <= wr_data;
        5'h05: icp        <= wr_data[2:0];
        5'h06: gexp       <= wr_data[4:0];
        5'h07: tol        <= wr_data;
        5'h0D: cfg2       <= wr_data[5:0];
        5'h10: chcfg[0]   <= wr_data[4:0];
        5'h11: chph[0]    <= wr_data[6:0];
        5'h12: chcfg[1]   <= wr_data[4:0];
        5'h13: chph[1]    <= wr_data[6:0];
        5'h14: chcfg[2]   <= wr_data[4:0];
        5'h15: chph[2]    <= wr_data[6:0];
        5'h16: if (NCH > 3) chcfg[3] <= wr_data[4:0];
        5'h17: if (NCH > 3) chph[3]  <= wr_data[6:0];
        5'h18: begin
          clkctl  <= wr_data[2:1];
          sync_tg <= sync_tg ^ wr_data[0];    // SYNC (self-clearing, reads 0)
        end
        default: ;
      endcase
    end

  wire i2c_act = ctrl[1];

  // ---------------------------------------------------------------------------
  // Configuration to the macros (pin mode or registers)
  // ---------------------------------------------------------------------------
  wire [7:0]  m_nint  = i2c_act ? nint : {2'b00, pin_s};
  wire [15:0] m_frac  = i2c_act ? frac : 16'd0;
  wire [1:0]  m_order = i2c_act ? ctrl[3:2] : 2'd0;
  wire        m_dith  = i2c_act & ctrl[4];
  wire        m_cpoff = i2c_act & ctrl[5];
  wire        m_en    = i2c_act ? ctrl[0] : 1'b1;
  wire [2:0]  m_icp   = i2c_act ? icp : {uio_in[3:2], 1'b1};
  wire        m_fup   = i2c_act & cfg2[4];
  wire        m_fdn   = i2c_act & cfg2[5];
  wire        m_force = m_fup | m_fdn;
  // clock channels: pin mode = CH0 only, K = uio[6:4], no HALF; monitors on
  wire [3:0]  m_ch_en   = i2c_act ? {chcfg[3][4], chcfg[2][4], chcfg[1][4], chcfg[0][4]}
                                  : 4'b0001;
  wire [3:0]  m_ch_half = {chcfg[3][3], chcfg[2][3], chcfg[1][3], chcfg[0][3] & i2c_act};
  wire [11:0] m_ch_k    = {chcfg[3][2:0], chcfg[2][2:0], chcfg[1][2:0],
                           i2c_act ? chcfg[0][2:0] : uio_in[6:4]};
  wire [27:0] m_ch_ph   = {chph[3], chph[2], chph[1], chph[0]};
  wire        m_mon     = ~i2c_act | clkctl[1];
  wire        m_multi   = i2c_act & clkctl[0];

  // cfg_toggle: I2C commit (pending until the next slot), or (pin mode) N_INT pins
  // different from the sample at a slot. At most one flip per 256 clk cycles, so the
  // 2-flop resync in the pll_dig frame-clock domain sees every flip (frame clock
  // >= ~1 MHz). The pin compare is asynchronous; a pin changing at the slot edge is
  // picked up (again) at the next slot.
  reg cfg_toggle;
  reg pend;       // I2C commit pending
  reg apply;      // one-cycle pulse after a flip

  wire pin_chg = ~i2c_act & (ui_in[5:0] != pin_s);

  always @(posedge clk or negedge rstn)
    if (!rstn) begin
      cfg_toggle <= 1'b0;
      pend       <= 1'b0;
      apply      <= 1'b0;
    end else begin
      apply <= 1'b0;
      if (slot && (pend || pin_chg)) begin
        cfg_toggle <= ~cfg_toggle;
        pend       <= 1'b0;
        apply      <= 1'b1;
      end
      if (commit) pend <= 1'b1;
    end

  // ---------------------------------------------------------------------------
  // Frequency counter on ck_mon = f_vco/1024 (asynchronous, <= ~1.5 MHz)
  //   window = 2^G clk cycles of the free-running timer; every ck_mon edge adds
  //   2^(17-G), so FCNT = 256 * f_ckv / f_clk = 128 * f_vco / f_clk  (= 256 * N, 8.8
  //   fixed point) independent of G. Useful G = 9..17 (G > 17: no window end;
  //   G < 9: FCNT wraps).
  //   A window during which the configuration / band / gate changed is discarded.
  //   Edge counting runs only while MON_EN = 1 (otherwise FCNT_VALID = LOCK = 0).
  //   fcnt (the readable result) is not updated while an I2C read is in progress, so
  //   a 2-byte read of 0x08/0x09 is always consistent; such a window is skipped by
  //   the lock detector too.
  // ---------------------------------------------------------------------------
  wire        ck_mon;
  reg  [2:0]  mon_s;
  reg  [15:0] ecnt;       // scaled edge counter
  reg  [15:0] fcnt;       // latched result (I2C, lock detector)
  reg         fvalid;
  reg         win_tgl;    // toggles at the end of every window (uo_out[7])
  reg         discard;    // current window contains a restart
  reg         upd;        // one-cycle pulse: fcnt has been updated
  wire        restart;    // config / band / gate change, MON_EN = 0

  wire        mon_edge = mon_s[1] & ~mon_s[2];
  // window end: bit G of the free-running timer toggles (low G bits all 1), i.e. the
  // incrementer carry into bit G (wcnt ^ wnext = carry vector); G > 17: never
  wire [31:0] wtog_x   = {14'd0, {1'b0, wcnt} ^ wnext};
  wire        win_end  = wtog_x[gexp];           // window = 2^G clk cycles

  // ecnt + mon_edge * 2^(17-G): carry chain of a one-hot increment
  wire [4:0]  shamt = 5'd17 - gexp;
  wire [15:0] oh    = (mon_edge & ~shamt[4]) ? (16'd1 << shamt[3:0]) : 16'd0;
  reg  [15:0] cy;
  integer k;
  always @* begin
    cy[0] = oh[0];
    for (k = 1; k < 16; k = k + 1) cy[k] = oh[k] | (cy[k-1] & ecnt[k-1]);
  end
  wire [15:0] esum = ecnt ^ cy;   // count including this cycle = result at win_end
  wire        take = win_end & ~discard & ~restart & ~rd_busy;

  // data path without reset: ecnt is cleared at the first window end, fcnt is only
  // used once FCNT_VALID / upd are set (the first window after reset is discarded)
  always @(posedge clk) begin
    mon_s <= {mon_s[1:0], ck_mon & m_mon};
    if (win_end || !m_mon) ecnt <= 16'd0;
    else                   ecnt <= esum;
    if (take) fcnt <= esum;
  end

  always @(posedge clk or negedge rstn)
    if (!rstn) begin
      fvalid  <= 1'b0;
      win_tgl <= 1'b0;
      discard <= 1'b1;
      upd     <= 1'b0;
    end else begin
      upd <= take;
      if (win_end) begin
        win_tgl <= ~win_tgl;
        discard <= restart;
      end else if (restart) begin
        discard <= 1'b1;
      end
      if (take) fvalid <= 1'b1;
      if (apply || !m_mon) fvalid <= 1'b0;
    end

  // expected FCNT = 256 * (N_INT + N_FRAC/2^16), truncated to 8.8
  wire [15:0] expv = {m_nint, (m_order == 2'd0) ? 8'd0 : m_frac[15:8]};
  wire [16:0] diff = {1'b0, fcnt} - {1'b0, expv};

  // |FCNT - exp| <= 4*TOL (on the low side 1/256 more: |diff| approximated by ~diff)
  wire [15:0] mag      = diff[15:0] ^ {16{diff[16]}};
  wire        in_tol   = (mag[15:10] == 6'd0) & (mag[9:0] <= {tol, 2'b00});
  // FCNT > exp * 5/4 (integer parts compared: resolution 1 in N)
  wire        too_fast = ~diff[16] & (diff[15:8] > {2'b00, expv[15:10]});

  // ---------------------------------------------------------------------------
  // Lock detect, AUTOBAND, AUTO_RECOVER (evaluated after every used window, upd)
  // ---------------------------------------------------------------------------
  reg       lock, good1;
  reg [1:0] ab_band;      // band chosen by the search
  reg [1:0] ab_cnt;       // windows without lock in the current band
  reg       rc_cnt;       // one "too fast" window seen
  reg       rec_active;   // recovery: PLL disabled for one window

  // in pin mode AUTOBAND / AUTO_RECOVER are always on; both are off while forcing
  wire       ab_en   = i2c_act ? (cfg2[3] & ~m_force) : 1'b1;
  wire       ar_en   = i2c_act ? (cfg2[2] & ~m_force) : 1'b1;
  wire [1:0] band    = ab_en ? ab_band : cfg2[1:0];
  wire       pll_on  = m_en & ~rec_active;
  wire       good_n  = in_tol & pll_on & ~m_force;
  wire       lock_n  = good_n & good1;               // lock value after this window
  wire       ab_step = upd & ab_en & pll_on & ~lock_n & (ab_cnt == AB_K);

  // discard the current window (and reset the lock evaluation) on config / band / gate
  // changes and while the monitor is off
  assign restart = apply | ~m_mon | (wr_stb & ((wr_addr == 5'h06) | (wr_addr == 5'h0D)));

  // band search order 1 -> 2 -> 0 -> 3 -> 1
  wire [1:0] ab_next = (ab_band == 2'd1) ? 2'd2 :
                       (ab_band == 2'd2) ? 2'd0 :
                       (ab_band == 2'd0) ? 2'd3 : 2'd1;

  always @(posedge clk or negedge rstn)
    if (!rstn) begin
      lock       <= 1'b0;
      good1      <= 1'b0;
      ab_band    <= 2'd1;
      ab_cnt     <= 2'd0;
      rc_cnt     <= 1'b0;
      rec_active <= 1'b0;
    end else begin
      // lock detect: 2 consecutive windows within tolerance (same band)
      if (restart) begin
        lock  <= 1'b0;
        good1 <= 1'b0;
      end else if (upd) begin
        lock  <= lock_n;
        good1 <= good_n & ~ab_step;
      end
      // AUTOBAND
      if (!ab_en) begin
        ab_band <= cfg2[1:0];
        ab_cnt  <= 2'd0;
      end else if (apply) begin
        ab_cnt <= 2'd0;                       // restart search in the current band
      end else if (upd && pll_on) begin
        if (lock_n) begin
          ab_cnt <= 2'd0;
        end else if (ab_step) begin
          ab_cnt  <= 2'd0;
          ab_band <= ab_next;
        end else begin
          ab_cnt <= ab_cnt + 2'd1;
        end
      end
      // AUTO_RECOVER
      if (apply || !ar_en) begin
        rc_cnt     <= 1'b0;
        rec_active <= 1'b0;
      end else if (upd) begin
        if (rec_active) begin
          rec_active <= 1'b0;                 // PLL was off for one full window
          rc_cnt     <= 1'b0;
        end else if (m_en && !lock_n && too_fast) begin
          rc_cnt     <= 1'b1;
          rec_active <= rc_cnt;               // 2nd consecutive too-fast window
        end else begin
          rc_cnt <= 1'b0;
        end
      end
    end

  // ---------------------------------------------------------------------------
  // Hard macros
  // ---------------------------------------------------------------------------
  reg ref_div2;       // REF_MON (runs while MON_EN = 1)
  always @(posedge clk or negedge rstn)
    if (!rstn) begin
      pll_rstn <= 1'b0;
      ref_div2 <= 1'b0;
    end else begin
      pll_rstn <= pll_on;
      ref_div2 <= ref_div2 ^ m_mon;
    end

  wire       ckv, up, dn, fb_mon;
  wire [3:0] ch_out;

  hackin7_pll_analog u_pll_analog (
      .up       (up),
      .dn       (dn),
      .pll_en   (pll_on),
      .icp0     (m_icp[0]),
      .icp1     (m_icp[1]),
      .icp2     (m_icp[2]),
      .cp_offset(m_cpoff),
      .band0    (band[0]),
      .band1    (band[1]),
      .ckv      (ckv)
  );

  hackin7_pll_dig u_pll_dig (
      .ckv       (ckv),
      .ref_clk   (clk),
      .rst_n     (pll_rstn),
      .n_int     (m_nint),
      .n_frac    (m_frac),
      .sdm_order (m_order),
      .sdm_dither(m_dith),
      .cfg_toggle(cfg_toggle),
      .force_up  (m_fup),
      .force_dn  (m_fdn),
      .ch_en     (m_ch_en),
      .ch_half   (m_ch_half),
      .ch_k      (m_ch_k),
      .ch_phase  (m_ch_ph),
      .ch_sync   (sync_tg),
      .mon_en    (m_mon),
      .up        (up),
      .dn        (dn),
      .ch_out    (ch_out),
      .ck_mon    (ck_mon),
      .fb_mon    (fb_mon)
  );

  // ---------------------------------------------------------------------------
  // Register read mux
  // ---------------------------------------------------------------------------
  wire [7:0] status = {2'b00, band, rec_active, i2c_act, fvalid, lock};

  always @* begin
    case (i2c_ptr)
      5'h00:   rd_data = {2'b00, ctrl};
      5'h01:   rd_data = nint;
      5'h02:   rd_data = frac[7:0];
      5'h03:   rd_data = frac[15:8];
      5'h05:   rd_data = {5'd0, icp};
      5'h06:   rd_data = {3'b000, gexp};
      5'h07:   rd_data = tol;
      5'h08:   rd_data = fcnt[7:0];
      5'h09:   rd_data = fcnt[15:8];
      5'h0C:   rd_data = status;
      5'h0D:   rd_data = {2'b00, cfg2};
      5'h0F:   rd_data = CHIP_ID;
      5'h10:   rd_data = {3'b000, chcfg[0]};
      5'h11:   rd_data = {1'b0, chph[0]};
      5'h12:   rd_data = {3'b000, chcfg[1]};
      5'h13:   rd_data = {1'b0, chph[1]};
      5'h14:   rd_data = {3'b000, chcfg[2]};
      5'h15:   rd_data = {1'b0, chph[2]};
      5'h16:   rd_data = {3'b000, chcfg[3]};
      5'h17:   rd_data = {1'b0, chph[3]};
      5'h18:   rd_data = {5'd0, clkctl, 1'b0};
      default: rd_data = 8'h00;                  // 0x04, 0x0A, 0x0B, 0x0E, 0x19..0x1F
    endcase
  end

  // ---------------------------------------------------------------------------
  // Outputs
  //   uo[0] CH0, uo[2..4] FB_MON / CK_MON / REF_MON or CH1..CH3 (MULTI_OUT = 1)
  // ---------------------------------------------------------------------------
  // (NCH = 3: uo[4] stays REF_MON)
  assign uo_out  = {win_tgl, fvalid, i2c_act,
                    (m_multi && NCH > 3) ? ch_out[3] : ref_div2,
                    m_multi ? ch_out[2] : ck_mon,
                    m_multi ? ch_out[1] : fb_mon,
                    lock, ch_out[0]};
  assign uio_out = 8'h00;
  assign uio_oe  = {7'b0000000, sda_oe};   // SDA open drain: drive low when sda_oe = 1

  wire _unused = &{ena, uio_in[7], 1'b0};

endmodule


// =============================================================================
// I2C slave (7-bit address, 100 kHz .. 1 MHz with clk >= 10 MHz), clk domain.
//   - 2-FF synchronizers + 2-sample glitch filter on SCL and SDA; edges / START /
//     STOP are decoded from the next filtered value (no extra "previous" flops)
//   - write: [addr+W] [ptr] [data] [data] ...   (pointer auto-increment, 5 bit)
//   - read : [addr+R] [data] [data] ... NACK    (from the current pointer)
//   - repeated START supported
//   - addr is compared at the end of the address byte (static strap pins)
// One byte engine for all phases: bitcnt counts SCL rising edges in a 9-clock frame
// (8 data bits + ACK), sh shifts SDA in on every data-bit rising edge (also while
// transmitting, where only its MSB is used to drive SDA on the falling edges).
// =============================================================================
module hackin7_i2c_slave (
    input  wire       clk,
    input  wire       rst_n,
    input  wire [6:0] addr,       // own 7-bit address
    input  wire       scl_i,
    input  wire       sda_i,
    output reg        sda_oe,     // 1 = pull SDA low
    output reg  [4:0] ptr,        // register pointer (read mux select)
    output wire       wr_stb,     // one-cycle write strobe (wr_addr/wr_data valid with it)
    output wire [4:0] wr_addr,
    output wire [7:0] wr_data,
    output wire       rd_busy,    // a read transfer is in progress
    input  wire [7:0] rd_data     // register[ptr]
);
  localparam [1:0] M_IDLE = 2'd0, M_ADDR = 2'd1, M_WR = 2'd2, M_RD = 2'd3;

  reg [2:0] scl_sh, sda_sh;
  reg       scl_f, sda_f;

  // next filtered value: follows the synchronized input once it is stable for 2 samples
  wire scl_n = (scl_sh[2] == scl_sh[1]) ? scl_sh[1] : scl_f;
  wire sda_n = (sda_sh[2] == sda_sh[1]) ? sda_sh[1] : sda_f;

  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      scl_sh <= 3'b111;
      sda_sh <= 3'b111;
      scl_f  <= 1'b1;
      sda_f  <= 1'b1;
    end else begin
      scl_sh <= {scl_sh[1:0], scl_i};
      sda_sh <= {sda_sh[1:0], sda_i};
      scl_f  <= scl_n;
      sda_f  <= sda_n;
    end

  wire start_c  = scl_f & scl_n & sda_f & ~sda_n;
  wire stop_c   = scl_f & scl_n & ~sda_f & sda_n;
  wire scl_rise = scl_n & ~scl_f;
  wire scl_fall = ~scl_n & scl_f;

  reg [1:0] mode;
  reg       ptr_ph;   // next received byte is the register pointer
  reg [3:0] bitcnt;   // SCL rising edges in the current frame (no reset: START clears it)
  reg [7:0] sh;       // shift register (no reset)

  wire b8 = (bitcnt == 4'd8);   // after the 8th data bit
  wire b9 = (bitcnt == 4'd9);   // after the ACK bit

  // the write strobe is decoded combinationally; the register file samples it on the
  // same clock edge on which ptr increments
  assign wr_stb  = (mode == M_WR) & scl_fall & b8 & ~ptr_ph;
  assign wr_addr = ptr;
  assign wr_data = sh;
  assign rd_busy = (mode == M_RD);

  always @(posedge clk) begin
    if (start_c) begin
      bitcnt <= 4'd0;
    end else if (mode != M_IDLE) begin
      if (scl_rise) begin
        if (!bitcnt[3]) sh <= {sh[6:0], sda_f};
        if (!b9)        bitcnt <= bitcnt + 4'd1;
      end
      if (scl_fall && b9) begin
        bitcnt <= 4'd0;
        if (mode == M_RD) sh <= rd_data;          // load register[ptr] for transmit
      end
    end
  end

  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      mode   <= M_IDLE;
      ptr_ph <= 1'b0;
      ptr    <= 5'd0;
      sda_oe <= 1'b0;
    end else if (start_c) begin
      mode   <= M_ADDR;
      sda_oe <= 1'b0;
    end else if (stop_c) begin
      mode   <= M_IDLE;
      sda_oe <= 1'b0;
    end else if (mode != M_IDLE) begin
      if (scl_rise && b8 && (mode == M_RD) && sda_f)
        mode <= M_IDLE;                           // master NACK: end of read
      if (scl_fall) begin
        if (b9) begin                             // end of the ACK clock
          if (mode == M_RD) begin
            ptr    <= ptr + 5'd1;
            sda_oe <= ~rd_data[7];
          end else begin
            sda_oe <= 1'b0;
          end
        end else if (b8) begin                    // end of a byte
          case (mode)
            M_ADDR:
              if (sh[7:1] == addr) begin
                sda_oe <= 1'b1;                   // ACK
                mode   <= sh[0] ? M_RD : M_WR;
                ptr_ph <= ~sh[0];
              end else begin
                mode <= M_IDLE;                   // not for us
              end
            M_WR: begin
              sda_oe <= 1'b1;                     // ACK
              ptr_ph <= 1'b0;
              ptr    <= ptr_ph ? sh[4:0] : ptr + 5'd1;   // wr_stb is issued now
            end
            default: sda_oe <= 1'b0;              // M_RD: release for master ACK/NACK
          endcase
        end else if (mode == M_RD) begin
          sda_oe <= ~sh[7];                       // next data bit
        end
      end
    end
endmodule
