<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

This is a fractional-N phase-locked loop that synthesizes 500 MHz to 1.5 GHz from the Tiny Tapeout clock `clk`,
which serves as the PLL reference. The VCO output is divided by 2 inside the analog macro (`ckv` = f_vco / 2).
Up to four clock outputs are derived from `ckv`, each with its own divider and phase offset.

```
f_vco = 2 * f_ref * (N_INT + N_FRAC / 2^16)        f_CHn = f_ckv / 2^K = f_vco / 2^(K+1)
```

The tile holds three blocks:

```
 clk (f_ref) ─┬──────────────────────────────────────────────────────────────────┐ ref_clk
              │ TT top (5 V cells, clk domain)                                   │
 ui/uio pins ─┤ I2C slave + registers ── config, cfg_toggle, SYNC ──► hackin7_pll_dig ◄─┘
              │ pin-mode logic                                       (hard macro, 3.3 V cells)
              │ frequency counter ◄─ ck_mon (f_vco/1024)                │ up/dn  ▲ ckv
              │ lock detect, AUTOBAND, AUTO_RECOVER ── icp, band, en ─► hackin7_pll_analog
              └── uo[0] CH0, uo[2..4] CH1..CH3 or FB_MON / CK_MON / REF_MON   (CP, loop filter, VCO, /2)

 hackin7_pll_dig:
   ref_clk ─► PFD ─up/dn─► (analog) ─ckv─┬─► /2/3 prescaler ─PRE─► pulse-swallow counter ─FB─┐
               ▲                         │        ▲ MC                    ▲ P, S             │
               └──── FB retimed by ckv ◄─┤        └──── MASH-1-1-1 SDM ◄──┴── fbclk ◄────────┘
                                         └─► ckv/2 timebase + 4 clock channels ─► CH0..CH3, ck_mon
```

### Fast digital (hackin7_pll_dig hard macro)

* **Dual-modulus prescaler /2 /3**, clocked by `ckv` (up to 750 MHz). It uses three flip-flops with at most one
  gate between them and starts itself from any state.
* **Pulse-swallow counter**, clocked by the prescaler output PRE (up to 375 MHz). Each frame divides by
  N_k = 2P + S ckv cycles: P prescaler cycles, one of which is a /3 cycle when S = 1.
* **Sigma-delta modulator**: a pipelined 16-bit MASH-1-1-1 with selectable order (0 = integer-N, 1, 2 or 3) and an
  optional LSB dither (input N_FRAC | 1). The frame clock updates it once per feedback period, and
  N_k = N_INT + y_k with y_k in 0..1 (order 1), -1..+2 (order 2) or -3..+4 (order 3). The configuration is
  loaded atomically: the TT top flips `cfg_toggle`, which is synchronized into the frame-clock domain before
  N_INT, N_FRAC, the order and the dither are copied.
* **Feedback retiming**: a `ckv` flip-flop re-samples the frame flag, so the FB edge at the PFD is aligned to a `ckv`
  edge and the frames are exactly N_k ckv cycles long.
* **PFD**: a tri-state phase-frequency detector made of two set/reset flip-flops with D = 1 and a NAND reset path
  with a short delay against the dead zone. `up` and `dn` are taken directly from the flip-flop outputs, with no
  gate in between. FORCE_UP and FORCE_DN act on the asynchronous set/clear pins of these flip-flops.
* **Clock channels** (CH0..CH3, see below): a shared ckv/2 timebase and, per channel, a phase compare plus a short
  `ckv` output pipeline with one negative-edge flip-flop for the half-cycle step.
* **Monitors**: `ck_mon` = f_ckv / 512 = f_vco / 1024 and `fb_mon` = FB / 2. Both run only while MON_EN = 1.
* **Reset**: asserted asynchronously and released synchronously in each clock domain. The dividers start as soon
  as the VCO runs.

### Clock channels

Each channel has EN, K (3 bits), PHASE (7 bits) and HALF:

* **Frequency**: f_CHn = f_ckv / 2^K with 50 % duty. K = 0 gives `ckv` itself (f_vco / 2), and K = 7 gives
  f_vco / 256.
* **Phase**: every output edge is retimed to a `ckv` edge. PHASE delays the channel by PHASE mod 2^K ckv cycles,
  so only the low K bits are used. HALF adds half a ckv cycle (1 / f_vco) through a negative-edge flip-flop.
  For K = 0, HALF inverts `ckv`.
* **SYNC** (write CLKCTRL bit 0 = 1) restarts every channel at the same `ckv` edge. Measured from a common
  reference edge, the rising edges of channel n are then at

  `t = t0 + (PHASE_n mod 2^K_n) + HALF_n / 2 + m * 2^K_n` (in ckv cycles, for all channels and all K),

  so the relative phases are deterministic and the same after every SYNC. For example, four channels with K = 3
  and PHASE = 0, 2, 4, 6 give quadrature clocks at f_vco / 16. Reset also acts as a SYNC.
* **EN**: setting EN (0 to 1) starts the channel in phase at the next SYNC. Clearing EN (1 to 0) stops the
  channel at once: its counter state is held, its output stays low and nothing in it toggles.
* K, HALF and PHASE take effect as soon as they are written. The phase relationship is defined again only after
  the next SYNC, and a SYNC can shorten one pulse of a running channel while it jumps to the new phase. Write
  CHn_CFG and CHn_PHASE first, then SYNC.
* When no channel is enabled and MON_EN = 0, the ckv/2 timebase stops as well. Only the feedback divider then
  switches in the `ckv` domain.

### Slow digital (TT top, clk domain)

* **Pin mode** (the default after reset): the PLL is enabled in integer-N mode with N_INT = ui[5:0],
  Icp code = {uio[3:2], 1}, and only CH0 running with K = uio[6:4] and no HALF. MON_EN = 1 and MULTI_OUT = 0.
  VCO band search and runaway recovery are enabled. The N_INT pins are compared with their last sample every 256
  clk cycles, and a change is applied with a `cfg_toggle`.
* **I2C mode** (CTRL.I2C_MODE = 1): the configuration comes from the registers, which drive the macros directly.
  N_INT, N_FRAC, the SDM order and the dither reach the modulator only on a commit, which is a write to CTRL (0x00)
  or FRAC1 (0x03). A host can therefore write 0x01..0x03 in one burst. Commits are paced to one every 256 clk
  cycles, so the frame-clock domain cannot miss a `cfg_toggle`. All other fields act immediately.
* **Frequency counter**: `ck_mon` is synchronized (2 flip-flops plus an edge detect) and counted over a gate window
  of 2^G clk cycles, scaled so that FCNT = 256 * f_ckv / f_clk = 128 * f_vco / f_clk regardless of G. This is
  256 * (N_INT + N_FRAC/2^16) when locked, as an 8.8 fixed-point number. One `ck_mon` edge is worth 2^(17-G) FCNT
  units, and the useful range is G = 9..17.
  * A window during which the configuration changed (commit or pin change), or GATE or CONFIG2 was written, is
    discarded.
  * FCNT is not updated while an I2C read is in progress, so a 2-byte read of 0x08/0x09 is always consistent. The
    lock detector skips such a window.
  * The counter stops while MON_EN = 0. FCNT_VALID and LOCK are then 0, and AUTOBAND and AUTO_RECOVER are frozen.
* **Lock detect**: LOCK = 1 after two consecutive windows with |FCNT - 256 * N| <= 4 * TOL, where N_FRAC is
  truncated to 8 bits for the comparison. The first window outside the tolerance clears LOCK, and every
  configuration change restarts the detector.
* **AUTOBAND**: if there is no lock after 4 windows in the current VCO band, the search moves to the next band in
  the order 1, 2, 0, 3, 1, ... and stops when lock is achieved.
* **AUTO_RECOVER**: if the PLL is not locked and FCNT exceeds 1.25 * expected (integer resolution) for 2
  consecutive windows, the PLL is disabled for one full window and then re-enabled. Disabling the PLL also resets
  the dividers. This catches a VCO that runs faster than the dividers can follow.
* **FORCE_UP / FORCE_DN** (CONFIG2, I2C mode) run the loop open: up = 1 or dn = 1 continuously, or with both bits
  set up = dn = 0 so that Vc holds. Lock detect, AUTOBAND and AUTO_RECOVER are off while forcing, and the VCO_BAND
  field selects the band. Use this only to measure the VCO tuning range with FCNT. In the fast bands FORCE_UP can
  push f_vco above 1.5 GHz (ckv above 750 MHz), where the dividers and FCNT are no longer guaranteed to count
  correctly. Nothing stops this runaway except clearing the force bit (and AUTO_RECOVER afterwards).

### Frequency plan and limits

| quantity | value |
|---|---|
| reference f_ref (`clk`) | 10-50 MHz, 25 MHz typical |
| N = N_INT + N_FRAC/2^16 | N_k = N_INT + y_k must stay in 4..511: N_INT >= 4 for integer-N, N_INT >= 7 for MASH-3. Not clamped: out-of-range values give wrong or wrapped divisions, but nothing locks up |
| f_vco | 500 MHz-1.5 GHz (ckv <= 750 MHz). Model bands: 0: 650-1800, 1: 430-1250, 2: 300-900, 3: 230-700 MHz |
| frequency resolution | 2 * f_ref / 2^16 (763 Hz at 25 MHz) |
| clock channels | f_vco / 2^(K+1), K = 0..7, phase step 1 / f_vco (PHASE in 2/f_vco steps plus HALF) |
| FCNT | 16 bit, 8.8 fixed point, N <= 255.99 |

The registers apply no range clamps: every field goes to the hardware as written.

### Output pins and noise

The TT output pads and the output mux are slow, and fast edges on them inject supply noise that couples into the
VCO and the charge pump. **Keep every clock that leaves the chip at or below about 50 MHz.** For example, use
K >= 3 on CH0..CH3 for f_vco up to 800 MHz, and K >= 4 above that. Higher channel frequencies (K = 0..2) are meant
for on-chip use and characterization only. Enable only the outputs you need. MULTI_OUT = 0 together with MON_EN = 0
leaves uo[2..4] static, and disabled channels are completely static.

### Pin map

| pin | function |
|---|---|
| ui[5:0] | N_INT in pin mode (N = 4..63) |
| ui[6] | I2C address bit A0 |
| ui[7] | I2C address bit A1 (I2C address = 0x30 \| {A1, A0}) |
| uio[0] | SDA (open drain; needs an external pull-up) |
| uio[1] | SCL (input) |
| uio[3:2] | Icp code bits [2:1] in pin mode (bit 0 = 1): 5 / 10 / 15 / 20 uA |
| uio[6:4] | CH0 K in pin mode (CH0 = f_vco / 2^(K+1)) |
| uio[7] | unused |
| uo[0] | CH0 |
| uo[1] | LOCK |
| uo[2] | FB_MON (feedback / 2 = f_ref / 2 when locked), or CH1 when MULTI_OUT = 1 |
| uo[3] | CK_MON (f_vco / 1024), or CH2 when MULTI_OUT = 1 |
| uo[4] | REF_MON (f_ref / 2), or CH3 when MULTI_OUT = 1 |
| uo[5] | I2C_MODE (register configuration active) |
| uo[6] | FCNT_VALID |
| uo[7] | FCNT_TICK (toggles at the end of every gate window) |

FB_MON, CK_MON and REF_MON are static while MON_EN = 0.

### Register map (I2C address 0x30 to 0x33)

The register pointer is 5 bits wide and auto-increments on every byte written or read, wrapping from 0x1F to
0x00. Reserved addresses (0x04, 0x0A, 0x0B, 0x0E, 0x19-0x1F) read 0.

| addr | name | access | reset | description |
|---|---|---|---|---|
| 0x00 | CTRL | R/W, commits | 0x01 | bit0 PLL_EN, bit1 I2C_MODE, bits3:2 SDM_ORDER (0 int-N, 1..3 MASH order), bit4 DITHER, bit5 CP_OFFSET |
| 0x01 | N_INT | R/W | 0x10 | integer part of N |
| 0x02 | FRAC0 | R/W | 0x00 | N_FRAC[7:0] |
| 0x03 | FRAC1 | R/W, commits | 0x00 | N_FRAC[15:8] |
| 0x05 | ICP | R/W | 0x03 | bits2:0 ICP, Icp = 2.5 uA * (ICP+1) |
| 0x06 | GATE | R/W | 0x10 | bits4:0 gate exponent G, window = 2^G clk cycles (useful 9..17; G > 17: no window ends) |
| 0x07 | TOL | R/W | 0x04 | lock tolerance: \|FCNT - 256 N\| <= 4 * TOL |
| 0x08 | FCNT0 | R | - | FCNT[7:0] (8.8 fixed point, = 256 * f_ckv / f_clk) |
| 0x09 | FCNT1 | R | - | FCNT[15:8] |
| 0x0C | STATUS | R | - | bit0 LOCK, bit1 FCNT_VALID, bit2 I2C_MODE, bit3 RECOVER_ACTIVE, bits5:4 active VCO band |
| 0x0D | CONFIG2 | R/W | 0x0D | bits1:0 VCO_BAND, bit2 AUTO_RECOVER, bit3 AUTOBAND, bit4 FORCE_UP, bit5 FORCE_DN (I2C mode only) |
| 0x0F | ID | R | 0xA7 | chip ID |
| 0x10, 0x12, 0x14, 0x16 | CH0_CFG .. CH3_CFG | R/W | 0x14, 0, 0, 0 | bit4 EN, bit3 HALF, bits2:0 K |
| 0x11, 0x13, 0x15, 0x17 | CH0_PHASE .. CH3_PHASE | R/W | 0x00 | bits6:0 PHASE (delay in ckv cycles, mod 2^K) |
| 0x18 | CLKCTRL | R/W | 0x04 | bit0 SYNC (write 1, reads 0), bit1 MULTI_OUT, bit2 MON_EN |

GATE and TOL also apply in pin mode. In pin mode the channel registers are ignored: CH0 runs with K = uio[6:4],
MON_EN = 1 and MULTI_OUT = 0.

## Analog design

> **PLACEHOLDER - to be written by the analog designer** (VCO and bands, divide-by-2, charge pump and offset
> current, loop filter, bias, macro layout and pins, measured or simulated performance).
>
> For reference, the behavioral model used in the digital simulations (`test/pll_analog_model.v`) assumes:
> Icp = 2.5 uA * (ICP+1), an optional 5 % offset sink current, R1 = 24 kOhm in series with C1 = 10 pF and
> C2 = 0.75 pF in parallel, a Vc control range of 0-1.5 V, VCO bands as listed in the frequency plan, UP raising
> the frequency, and `ckv` = f_vco / 2.

## How to test

### Pin mode (no software needed)

1. Feed a 25 MHz clock into `clk`. Hold `rst_n` low for a few cycles, then release it.
2. Set ui[5:0] = N_INT, for example 16 for f_vco = 2 * 25 MHz * 16 = 800 MHz. Set uio[3:2] = 01
   (Icp = 10 uA) and uio[6:4] = K, for example 4 for CH0 = 800 MHz / 32 = 25 MHz.
3. When locked, CK_MON (uo[3]) is f_vco / 1024 = 781.25 kHz and FB_MON (uo[2]) is 12.5 MHz.
4. LOCK (uo[1]) uses the default 2^16-cycle gate window (2.6 ms), so it rises about 8 ms after power-up.

### I2C (register mode)

The bus is standard I2C at 100 kHz, 400 kHz, or up to 1 MHz with clk >= 25 MHz. SDA is open drain, so uio[0] and
uio[1] need pull-ups. With ui[7:6] = 00 the address is 0x30 (write byte 0x60, read byte 0x61).

Example: f_ref = 25 MHz and f_vco = 756.25 MHz, so N = 15.125, N_INT = 15 and N_FRAC = 0.125 * 2^16 = 0x2000.
Use MASH-3 with Icp = 10 uA, and four quadrature clocks at f_vco / 16 = 47.27 MHz:

```
S 0x60 0x06 0x0C P                               GATE = 12 (164 us window at 25 MHz)
S 0x60 0x01 0x0F 0x00 0x20 P                     N_INT = 15, N_FRAC = 0x2000 (FRAC1 commits)
S 0x60 0x05 0x03 P                               ICP = 3 (10 uA)
S 0x60 0x00 0x0F P                               CTRL: PLL_EN | I2C_MODE | SDM_ORDER = 3 (commits)
S 0x60 0x10 0x13 0x00 0x13 0x02 0x13 0x04 0x13 0x06 P
                                                 CH0..CH3: EN, K = 3, PHASE = 0 / 2 / 4 / 6
S 0x60 0x18 0x07 P                               CLKCTRL: MON_EN | MULTI_OUT | SYNC
S 0x60 0x0C Sr 0x61 [STATUS] P                   wait for bit0 (LOCK)
S 0x60 0x08 Sr 0x61 [F0] [F1] P                  FCNT = 256 * 15.125 = 3872
```

MicroPython (for example on the demo-board RP2040, with SDA/SCL wired to uio[0]/uio[1]):

```python
from machine import I2C
A = 0x30
i2c = I2C(0, freq=400_000)                       # use the pins connected to uio[1:0]
assert i2c.readfrom_mem(A, 0x0F, 1)[0] == 0xA7   # ID
f_ref, f_vco = 25e6, 756.25e6
n = f_vco / (2 * f_ref)
frac = round((n % 1) * (1 << 16))
i2c.writeto_mem(A, 0x06, bytes([12]))            # gate 2^12
i2c.writeto_mem(A, 0x01, bytes([int(n), frac & 0xFF, frac >> 8]))
i2c.writeto_mem(A, 0x00, bytes([0x0F]))          # PLL_EN | I2C_MODE | MASH-3, commit
# CH0 = f_vco/16, CH1 = CH0 delayed by 1/f_vco (HALF), CH2 = f_vco/32 delayed 3 ckv cycles
i2c.writeto_mem(A, 0x10, bytes([0x13, 0, 0x1B, 0, 0x14, 3, 0x00, 0]))
i2c.writeto_mem(A, 0x18, bytes([0x07]))          # MON_EN | MULTI_OUT | SYNC
status = i2c.readfrom_mem(A, 0x0C, 1)[0]         # bit0 lock, bits5:4 band
fcnt = int.from_bytes(i2c.readfrom_mem(A, 0x08, 2), "little")
print("f_vco ~", 2 * f_ref * fcnt / 256 / 1e6, "MHz")
```

To go back to pin mode, write CTRL with I2C_MODE = 0, for example `S 0x60 0x00 0x01 P`.

### Simulation

`cd test && make` runs the system tests: the TT top with the `hackin7_pll_dig` RTL and a real-number model of
`hackin7_pll_analog`. They cover:

* pin-mode integer-N and I2C registers, including the address pins
* fractional N = 15.25 and the CH0 divider
* the four clock channels: MULTI_OUT, PHASE/HALF offsets after SYNC measured in ckv cycles, EN, and MON_EN
* AUTOBAND, AUTO_RECOVER and FORCE_UP/DN

`make -f Makefile.pll_dig` runs the macro unit tests with an ideal `ckv`:

* every N from 4 to 255, fractional averages, the PFD, prescaler self-start, and force
* channel division for every K on every channel
* PHASE/HALF edge timing after SYNC, checked to the exact edge and repeatable
* EN = 0 and all-off staying fully static

`make DUMP_ALL=1` also dumps the macro internals to `tb.fst`.

## External hardware

* A reference clock on `clk` (the TT clock, 25 MHz typical).
* An I2C host with pull-ups on uio[0] (SDA) and uio[1] (SCL), for example the demo-board RP2040. In pin mode only
  the DIP switches are needed.
* An oscilloscope or frequency counter on CH0..CH3, CK_MON and FB_MON. Keep the observed outputs at or below
  ~50 MHz (see "Output pins and noise").
