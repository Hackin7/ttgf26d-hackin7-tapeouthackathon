/*
 * Copyright (c) 2026 Hackin7
 * SPDX-License-Identifier: Apache-2.0
 *
 * Fractional-N PLL 500 MHz - 1 GHz : Tiny Tapeout top level (slow digital, clk domain only).
 *
 *   - pin mode / I2C register mode configuration (atomic apply + cfg_toggle)
 *   - I2C slave (address 0x52)
 *   - frequency counter on ck_mon (f_vco/1024), lock detect
 *   - VCO band search (AUTOBAND) and runaway recovery (AUTO_RECOVER)
 *   - pll_core hard macro (black box here; behavioral model in src/pll_core_model.v)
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

  localparam [7:0] CHIP_ID  = 8'hA7;
  localparam [8:0] HOLDOFF  = 9'd511;  // min. clk cycles between two cfg_toggle flips
  localparam [2:0] AB_K     = 3'd4;    // AUTOBAND: windows without lock before next band

  // ---------------------------------------------------------------------------
  // Reset: asynchronous assert, synchronous de-assert
  // ---------------------------------------------------------------------------
  reg [1:0] rst_s;
  always @(posedge clk or negedge rst_n)
    if (!rst_n) rst_s <= 2'b00;
    else        rst_s <= {rst_s[0], 1'b1};
  wire rstn = rst_s[1];

  // ---------------------------------------------------------------------------
  // Pin synchronizers: {uio_in[7:2], ui_in}
  // ---------------------------------------------------------------------------
  reg [13:0] pin_s1, pin_s2;
  always @(posedge clk or negedge rstn)
    if (!rstn) begin
      pin_s1 <= 14'd0;
      pin_s2 <= 14'd0;
    end else begin
      pin_s1 <= {uio_in[7:2], ui_in};
      pin_s2 <= pin_s1;
    end

  // ---------------------------------------------------------------------------
  // I2C slave
  // ---------------------------------------------------------------------------
  wire       sda_oe;
  wire [3:0] i2c_ptr;
  wire       wr_stb;
  wire [3:0] wr_addr;
  wire [7:0] wr_data;
  wire       rd_stb;
  wire [3:0] rd_addr;
  reg  [7:0] rd_data;

  hk7_i2c_slave #(.ADDR(7'h52)) u_i2c (
      .clk    (clk),
      .rst_n  (rstn),
      .scl_i  (uio_in[1]),
      .sda_i  (uio_in[0]),
      .sda_oe (sda_oe),
      .ptr    (i2c_ptr),
      .wr_stb (wr_stb),
      .wr_addr(wr_addr),
      .wr_data(wr_data),
      .rd_stb (rd_stb),
      .rd_addr(rd_addr),
      .rd_data(rd_data)
  );

  // ---------------------------------------------------------------------------
  // Register file
  // ---------------------------------------------------------------------------
  // staged (shadow) registers, applied on commit (write to 0x00 or 0x04)
  reg  [5:0]  ctrl_s;   // {cp_offset, dither, sdm_order[1:0], i2c_mode, pll_en}
  reg  [7:0]  nint_s;
  reg  [23:0] frac_s;
  reg  [6:0]  r5_s;     // {icp[2:0], div_sel[3:0]}
  // immediate registers
  reg  [4:0]  gexp;     // FCNT gate exponent, 10..24
  reg  [7:0]  tol;      // lock tolerance
  reg  [3:0]  cfg2;     // {autoband, auto_recover, vco_band[1:0]}
  reg         i2c_act;  // committed I2C_MODE
  reg  [15:0] fsnap;    // FCNT[23:8] snapshot taken when FCNT[7:0] (0x08) is read

  wire commit = wr_stb & ((wr_addr == 4'h0) | (wr_addr == 4'h4));

  always @(posedge clk or negedge rstn)
    if (!rstn) begin
      ctrl_s  <= 6'h01;
      nint_s  <= 8'd32;
      frac_s  <= 24'd0;
      r5_s    <= 7'h34;          // icp = 3 (40 uA), div_sel = 4
      gexp    <= 5'd16;
      tol     <= 8'd4;
      cfg2    <= 4'hD;           // autoband = 1, auto_recover = 1, vco_band = 1
      i2c_act <= 1'b0;
    end else if (wr_stb) begin
      case (wr_addr)
        4'h0: begin
          ctrl_s  <= wr_data[5:0];
          i2c_act <= wr_data[1];
        end
        4'h1: nint_s        <= wr_data;
        4'h2: frac_s[7:0]   <= wr_data;
        4'h3: frac_s[15:8]  <= wr_data;
        4'h4: begin
          frac_s[23:16] <= wr_data;
          i2c_act       <= ctrl_s[1];
        end
        4'h5: r5_s <= wr_data[6:0];
        4'h6: gexp <= (wr_data < 8'd10) ? 5'd10 : (wr_data > 8'd24) ? 5'd24 : wr_data[4:0];
        4'h7: tol  <= wr_data;
        4'hD: cfg2 <= wr_data[3:0];
        default: ;
      endcase
    end

  // ---------------------------------------------------------------------------
  // Applied configuration -> pll_core (changes only together with a cfg_toggle flip)
  // ---------------------------------------------------------------------------
  // vector: {pll_en, order[1:0], dither, cp_offset, n_int[7:0], n_frac[23:0], icp[2:0], div[3:0]}
  localparam CW = 44;
  wire [CW-1:0] des_pin = {1'b1, 2'd0, 1'b0, 1'b0, pin_s2[7:0], 24'd0,
                           pin_s2[9:8], 1'b1, pin_s2[13:10]};
  wire [CW-1:0] des_i2c = {ctrl_s[0], ctrl_s[3:2], ctrl_s[4], ctrl_s[5], nint_s, frac_s,
                           r5_s[6:4], r5_s[3:0]};
  reg  [CW-1:0] cfg;      // applied configuration
  reg           cfg_toggle;
  reg  [8:0]    hold;     // hold-off counter
  reg           pend;     // I2C commit pending
  reg  [2:0]    dcnt;     // pin-change persistence counter
  reg           apply;    // one-cycle pulse after a new config has been applied

  wire pin_diff = ~i2c_act & (des_pin != cfg);

  always @(posedge clk or negedge rstn)
    if (!rstn) begin
      cfg        <= {1'b0, 2'd0, 1'b0, 1'b0, 8'd32, 24'd0, 3'd3, 4'd4};  // PLL off until 1st apply
      cfg_toggle <= 1'b0;
      hold       <= 9'd0;
      pend       <= 1'b0;
      dcnt       <= 3'd0;
      apply      <= 1'b0;
    end else begin
      apply <= 1'b0;
      if (pin_diff) begin
        if (dcnt != 3'd7) dcnt <= dcnt + 3'd1;
      end else begin
        dcnt <= 3'd0;
      end
      if (hold != 9'd0) begin
        hold <= hold - 9'd1;
      end else if (pend || (dcnt == 3'd7)) begin
        cfg        <= i2c_act ? des_i2c : des_pin;
        cfg_toggle <= ~cfg_toggle;
        hold       <= HOLDOFF;
        pend       <= 1'b0;
        dcnt       <= 3'd0;
        apply      <= 1'b1;
      end
      if (commit) pend <= 1'b1;
    end

  wire        a_pll_en = cfg[43];
  wire [1:0]  a_order  = cfg[42:41];
  wire        a_dither = cfg[40];
  wire        a_cpoff  = cfg[39];
  wire [7:0]  a_nint   = cfg[38:31];
  wire [23:0] a_frac   = cfg[30:7];
  wire [2:0]  a_icp    = cfg[6:4];
  wire [3:0]  a_div    = cfg[3:0];

  // ---------------------------------------------------------------------------
  // Frequency counter on ck_mon (asynchronous, <= ~1.8 MHz)
  // ---------------------------------------------------------------------------
  wire        ck_mon;
  reg  [2:0]  mon_s;
  reg  [23:0] wcnt;       // gate window counter
  reg  [23:0] ecnt;       // edge counter
  reg  [23:0] fcnt;       // latched result
  reg         fvalid;
  reg         win_done;   // one-cycle pulse after fcnt has been updated
  reg         win_tgl;    // toggles at the end of every window (uo_out[7])
  wire        restart;    // restart the window (config / band change)

  wire        mon_edge = mon_s[1] & ~mon_s[2];
  wire [24:0] wnext    = {1'b0, wcnt} + 25'd1;
  wire        win_end  = wnext[gexp];            // window = 2^G clk cycles

  always @(posedge clk or negedge rstn)
    if (!rstn) begin
      mon_s    <= 3'b000;
      wcnt     <= 24'd0;
      ecnt     <= 24'd0;
      fcnt     <= 24'd0;
      fvalid   <= 1'b0;
      win_done <= 1'b0;
      win_tgl  <= 1'b0;
    end else begin
      mon_s    <= {mon_s[1:0], ck_mon};
      win_done <= 1'b0;
      if (restart) begin
        wcnt <= 24'd0;
        ecnt <= 24'd0;
      end else if (win_end) begin
        wcnt     <= 24'd0;
        ecnt     <= 24'd0;
        fcnt     <= ecnt + {23'd0, mon_edge};
        fvalid   <= 1'b1;
        win_done <= 1'b1;
        win_tgl  <= ~win_tgl;
      end else begin
        wcnt <= wnext[23:0];
        ecnt <= ecnt + {23'd0, mon_edge};
      end
      if (apply) fvalid <= 1'b0;
    end

  // expected count = N * 2^G / 1024 = ({n_int, n_frac} << G) >> 34
  // (N fixed point 8.24, pre-shifted by 10, then shifted right by 24 - G)
  wire [21:0] nfix = {a_nint, (a_order == 2'd0) ? 14'd0 : a_frac[23:10]};
  wire [3:0]  shr  = 4'd8 - gexp[3:0];           // = 24 - G for G in 10..24 (mod 16)
  wire [21:0] expv = nfix >> shr;

  // |FCNT - exp| <= tol   <=>   0 <= FCNT - exp + tol <= 2*tol
  wire [25:0] dtol     = {2'b00, fcnt} - {4'b0000, expv} + {18'd0, tol};
  wire        in_tol   = ~dtol[25] & (dtol[24:0] <= {16'd0, tol, 1'b0});
  // FCNT > exp * 5/4
  wire [24:0] dfast    = {1'b0, fcnt} - {3'b000, expv} - {5'b00000, expv[21:2]};
  wire        too_fast = ~dfast[24] & (dfast != 25'd0);

  // ---------------------------------------------------------------------------
  // Lock detect, AUTOBAND, AUTO_RECOVER (evaluated once per window)
  // ---------------------------------------------------------------------------
  reg       lock, good1;
  reg [1:0] ab_band;      // band chosen by the search
  reg [2:0] ab_cnt;       // windows without lock in the current band
  reg       rc_cnt;       // one "too fast" window seen
  reg       rec_active;   // recovery: PLL disabled for one window
  reg [1:0] band_q;

  wire       ab_en  = i2c_act ? cfg2[3] : 1'b1;
  wire       ar_en  = i2c_act ? cfg2[2] : 1'b1;
  wire [1:0] band   = ab_en ? ab_band : cfg2[1:0];
  wire       pll_on = a_pll_en & ~rec_active;
  wire       lock_n = in_tol & good1 & pll_on;   // lock value after this window

  // restart the gate window (and lock evaluation) on config / band / gate changes
  assign restart = apply | (band != band_q) | (wr_stb & (wr_addr == 4'h6));

  // band search order 1 -> 2 -> 0 -> 3 -> 1
  wire [1:0] ab_next = (ab_band == 2'd1) ? 2'd2 :
                       (ab_band == 2'd2) ? 2'd0 :
                       (ab_band == 2'd0) ? 2'd3 : 2'd1;

  always @(posedge clk or negedge rstn)
    if (!rstn) begin
      lock       <= 1'b0;
      good1      <= 1'b0;
      ab_band    <= 2'd1;
      ab_cnt     <= 3'd0;
      rc_cnt     <= 1'b0;
      rec_active <= 1'b0;
      band_q     <= 2'd1;
    end else begin
      band_q <= band;
      // lock detect: 2 consecutive windows within tolerance
      if (restart) begin
        lock  <= 1'b0;
        good1 <= 1'b0;
      end else if (win_done) begin
        lock  <= lock_n;
        good1 <= in_tol & pll_on;
      end
      // AUTOBAND
      if (!ab_en) begin
        ab_band <= cfg2[1:0];
        ab_cnt  <= 3'd0;
      end else if (apply) begin
        ab_cnt <= 3'd0;                       // restart search in the current band
      end else if (win_done && pll_on) begin
        if (lock_n) begin
          ab_cnt <= 3'd0;
        end else if (ab_cnt == AB_K - 3'd1) begin
          ab_cnt  <= 3'd0;
          ab_band <= ab_next;
        end else begin
          ab_cnt <= ab_cnt + 3'd1;
        end
      end
      // AUTO_RECOVER
      if (apply || !ar_en) begin
        rc_cnt     <= 1'b0;
        rec_active <= 1'b0;
      end else if (win_done) begin
        if (rec_active) begin
          rec_active <= 1'b0;                 // PLL was off for one full window
          rc_cnt     <= 1'b0;
        end else if (a_pll_en && !lock_n && too_fast) begin
          rc_cnt     <= 1'b1;
          rec_active <= rc_cnt;               // 2nd consecutive too-fast window
        end else begin
          rc_cnt <= 1'b0;
        end
      end
    end

  // ---------------------------------------------------------------------------
  // pll_core hard macro
  // ---------------------------------------------------------------------------
  reg pll_rstn;       // divider reset: released while the PLL is enabled
  reg ref_div2;
  always @(posedge clk or negedge rstn)
    if (!rstn) begin
      pll_rstn <= 1'b0;
      ref_div2 <= 1'b0;
    end else begin
      pll_rstn <= pll_on;
      ref_div2 <= ~ref_div2;
    end

  wire ck_out, fb_mon;

  pll_core pll (
      .ref_clk   (clk),
      .rst_n     (pll_rstn),
      .pll_en    (pll_on),
      .n_int     (a_nint),
      .n_frac    (a_frac),
      .sdm_order (a_order),
      .sdm_dither(a_dither),
      .cfg_toggle(cfg_toggle),
      .icp       (a_icp),
      .cp_offset (a_cpoff),
      .vco_band  (band),
      .div_sel   (a_div),
      .ck_out    (ck_out),
      .ck_mon    (ck_mon),
      .fb_mon    (fb_mon)
  );

  // ---------------------------------------------------------------------------
  // Register read mux
  // ---------------------------------------------------------------------------
  wire [7:0] status = {2'b00, band, rec_active, i2c_act, fvalid, lock};

  always @* begin
    case (i2c_ptr)
      4'h0:    rd_data = {2'b00, ctrl_s};
      4'h1:    rd_data = nint_s;
      4'h2:    rd_data = frac_s[7:0];
      4'h3:    rd_data = frac_s[15:8];
      4'h4:    rd_data = frac_s[23:16];
      4'h5:    rd_data = {1'b0, r5_s};
      4'h6:    rd_data = {3'b000, gexp};
      4'h7:    rd_data = tol;
      4'h8:    rd_data = fcnt[7:0];
      4'h9:    rd_data = fsnap[7:0];
      4'hA:    rd_data = fsnap[15:8];
      4'hC:    rd_data = status;
      4'hD:    rd_data = {4'h0, cfg2};
      4'hF:    rd_data = CHIP_ID;
      default: rd_data = 8'h00;                  // 0x0B (FCNT[31:24]) and 0x0E
    endcase
  end

  always @(posedge clk or negedge rstn)
    if (!rstn)                              fsnap <= 16'd0;
    else if (rd_stb && (rd_addr == 4'h8))   fsnap <= fcnt[23:8];

  // ---------------------------------------------------------------------------
  // Outputs
  // ---------------------------------------------------------------------------
  assign uo_out  = {win_tgl, fvalid, i2c_act, ref_div2, ck_mon, fb_mon, lock, ck_out};
  assign uio_out = 8'h00;
  assign uio_oe  = {7'b0000000, sda_oe};   // SDA open drain: drive low when sda_oe = 1

  wire _unused = &{ena, 1'b0};

endmodule


// =============================================================================
// I2C slave (7-bit address, 100 kHz .. 1 MHz with clk >= 10 MHz), clk domain.
//   - 2-FF synchronizers + 2-sample glitch filter on SCL and SDA
//   - write: [addr+W] [ptr] [data] [data] ...   (pointer auto-increment, 4 bit)
//   - read : [addr+R] [data] [data] ... NACK    (from the current pointer)
//   - repeated START supported
// =============================================================================
module hk7_i2c_slave #(
    parameter [6:0] ADDR = 7'h52
) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       scl_i,
    input  wire       sda_i,
    output reg        sda_oe,     // 1 = pull SDA low
    output reg  [3:0] ptr,        // register pointer (read mux select)
    output wire       wr_stb,     // one-cycle write strobe (wr_addr/wr_data valid with it)
    output wire [3:0] wr_addr,
    output wire [7:0] wr_data,
    output wire       rd_stb,     // one-cycle strobe: register rd_addr loaded for transmit
    output wire [3:0] rd_addr,
    input  wire [7:0] rd_data     // register[ptr]
);
  localparam [2:0] S_IDLE = 3'd0, S_ADDR = 3'd1, S_WR = 3'd2, S_ACK = 3'd3,
                   S_RD = 3'd4, S_RACK = 3'd5;

  reg [2:0] scl_sh, sda_sh;
  reg       scl_f, sda_f, scl_p, sda_p;

  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      scl_sh <= 3'b111;
      sda_sh <= 3'b111;
      scl_f  <= 1'b1;
      sda_f  <= 1'b1;
      scl_p  <= 1'b1;
      sda_p  <= 1'b1;
    end else begin
      scl_sh <= {scl_sh[1:0], scl_i};
      sda_sh <= {sda_sh[1:0], sda_i};
      if (scl_sh[2] == scl_sh[1]) scl_f <= scl_sh[1];
      if (sda_sh[2] == sda_sh[1]) sda_f <= sda_sh[1];
      scl_p <= scl_f;
      sda_p <= sda_f;
    end

  wire start_c  = scl_f & scl_p & sda_p & ~sda_f;
  wire stop_c   = scl_f & scl_p & ~sda_p & sda_f;
  wire scl_rise = scl_f & ~scl_p;
  wire scl_fall = ~scl_f & scl_p;

  reg [2:0] state;
  reg [3:0] bitcnt;
  reg [7:0] sh;
  reg       rw;
  reg       ptr_ph;   // next received byte is the register pointer

  // strobes are decoded combinationally from the slave state (no extra registers);
  // the register file samples them on the same clock edge on which ptr increments
  wire byte_done = scl_fall & (bitcnt == 4'd8);
  wire rd_load   = scl_fall & (((state == S_ACK) & rw) | (state == S_RACK));
  assign wr_stb  = (state == S_WR) & byte_done & ~ptr_ph;
  assign wr_addr = ptr;
  assign wr_data = sh;
  assign rd_stb  = rd_load;
  assign rd_addr = ptr;

  always @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      state   <= S_IDLE;
      bitcnt  <= 4'd0;
      sh      <= 8'd0;
      rw      <= 1'b0;
      ptr_ph  <= 1'b0;
      ptr     <= 4'd0;
      sda_oe  <= 1'b0;
    end else begin
      if (start_c) begin
        state  <= S_ADDR;
        bitcnt <= 4'd0;
        sda_oe <= 1'b0;
      end else if (stop_c) begin
        state  <= S_IDLE;
        sda_oe <= 1'b0;
      end else begin
        case (state)
          S_ADDR, S_WR: begin
            if (scl_rise && (bitcnt != 4'd8)) begin
              sh     <= {sh[6:0], sda_f};
              bitcnt <= bitcnt + 4'd1;
            end else if (byte_done) begin
              if (state == S_ADDR) begin
                if (sh[7:1] == ADDR) begin
                  sda_oe <= 1'b1;               // ACK
                  rw     <= sh[0];
                  ptr_ph <= ~sh[0];
                  state  <= S_ACK;
                end else begin
                  state <= S_IDLE;              // not for us
                end
              end else begin
                sda_oe <= 1'b1;                 // ACK
                state  <= S_ACK;
                if (ptr_ph) begin
                  ptr    <= sh[3:0];
                  ptr_ph <= 1'b0;
                end else begin
                  ptr <= ptr + 4'd1;          // write strobe (wr_stb) is issued now
                end
              end
            end
          end
          S_ACK: begin
            if (scl_fall) begin                 // end of the ACK clock
              bitcnt <= 4'd0;
              if (rw) begin                     // rd_stb is issued now
                sh     <= rd_data;
                ptr    <= ptr + 4'd1;
                sda_oe <= ~rd_data[7];
                state  <= S_RD;
              end else begin
                sda_oe <= 1'b0;
                state  <= S_WR;
              end
            end
          end
          S_RD: begin
            if (scl_fall) begin
              if (bitcnt == 4'd7) begin
                sda_oe <= 1'b0;                 // release for master ACK/NACK
                state  <= S_RACK;
              end else begin
                sda_oe <= ~sh[6];
                sh     <= {sh[6:0], 1'b1};
                bitcnt <= bitcnt + 4'd1;
              end
            end
          end
          S_RACK: begin
            if (scl_rise && sda_f) begin
              state <= S_IDLE;                  // NACK: end of read
            end else if (scl_fall) begin        // ACK: send next byte (rd_stb)
              bitcnt <= 4'd0;
              sh     <= rd_data;
              ptr    <= ptr + 4'd1;
              sda_oe <= ~rd_data[7];
              state  <= S_RD;
            end
          end
          default: ;
        endcase
      end
    end
endmodule
