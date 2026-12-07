<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

A fractional-N phase-locked loop that synthesizes 500 MHz to 1 GHz (the full VCO range is wider, see the bands
below) from the Tiny Tapeout clock `clk`, which is the PLL reference:

```
f_vco = f_ref * (N_INT + N_FRAC / 2^24)          f(CK_OUT) = f_vco / 2^(DIV_SEL+1)
```

The design has two parts:

```
 clk (f_ref) ──┬────────────────────────────────────────────────────────────┐
               │  TT top (5 V cells, clk domain)                             │ ref_clk
               │  I2C slave + registers ── applied config ──► pll_core ◄─────┘
 ui/uio pins ──┤  pin-mode logic         cfg_toggle            (hard macro)
               │  frequency counter ◄── ck_mon (f_vco/1024)        │
               │  lock detect, AUTOBAND, AUTO_RECOVER               ├─► ck_out ─► uo[0]
               └────────────────────────────────────────────────────┴─► fb_mon ─► uo[2]

 pll_core = pll_analog (charge pump, loop filter, VCO)  +  pll_dig (fast digital, 3.3 V cells)

     ref_clk ─► PFD ─up/dn─► CP ─► loop filter ─Vc─► VCO ─ckv─┬─► /4/5 prescaler ─PRE─► P/S counters ─FB─┐
                 ▲                                            │        ▲ MC                 ▲ N_k      │
                 └──────── FB retimed by ckv ◄────────────────┤        └──── MASH-1-1-1 SDM ◄── fbclk ◄┘
                                                              └─► 16-bit output divider ─► ck_out, ck_mon
```

### Fast digital (pll_dig, inside the pll_core macro)

* **Dual-modulus prescaler /4 /5** clocked by the VCO clock `ckv` (up to 1.2 GHz): four flip-flops, at most one
  gate between flip-flops, self-starting from any state. The modulus control MC (a register in the prescaler
  output domain PRE) is sampled 3 ckv cycles after the PRE edge that produced it.
* **Pulse-swallow counters** clocked by PRE (<= 300 MHz): N_k = 4P + S. The prescaler divides by 5 for the first S
  of the P prescaler cycles of each frame and by 4 for the rest. N_k must be >= 12; smaller values are clamped to 12.
* **Sigma-delta modulator**: pipelined 24-bit MASH-1-1-1 with selectable order (0 = integer-N, 1, 2, 3) and an
  optional 1-LSB LFSR dither. It is clocked once per feedback period by the frame clock, so the 24-bit adders get a
  whole reference period. The output is y_k in 0..1 (order 1), -1..+2 (order 2) or -3..+4 (order 3), and
  N_k = N_INT + y_k. The configuration is loaded atomically: the TT top flips `cfg_toggle`, which is synchronized
  into the frame-clock domain before N_INT/N_FRAC/order/dither are copied.
* **Feedback retiming**: the frame flag is re-sampled by a ckv flip-flop, so the PFD sees an FB edge aligned to a
  VCO edge with a fixed latency of 3 VCO cycles.
* **PFD**: tri-state phase-frequency detector (two flip-flops with D = 1 and an AND reset with a short delay
  against the dead zone).
* **Output divider**: a 16-bit synchronous counter on ckv. The low 4 bits use one-cycle look-ahead toggle enables,
  and the upper 12 bits advance on a registered carry, so there is no long single-cycle carry chain. A 16:1 select
  in two registered 4:1 stages drives `ck_out` = f_vco / 2^(DIV_SEL+1). Every output edge is a ckv edge.
  `ck_mon` = f_vco / 1024 and `fb_mon` = FB / 2.
* **Reset**: asserted asynchronously and released synchronously in each of the ckv, PRE and frame-clock domains.
  The dividers start as soon as the VCO runs.

### Slow digital (TT top, clk domain)

* **Pin mode** (default after reset): PLL enabled, integer-N, N = `ui_in`, Icp code = {uio[3:2], 1},
  DIV_SEL = uio[7:4], VCO band search and runaway recovery enabled. A pin change that persists for 8 clk cycles is
  applied, with a `cfg_toggle`.
* **I2C mode** (CTRL.I2C_MODE = 1): the configuration comes from the registers. Writes to CTRL, N_INT, FRAC and
  0x05 go to shadow registers. Writing FRAC[23:16] (0x04) or CTRL (0x00) commits all of them at once, so a host can
  write 0x01..0x04 in one burst. Successive configuration updates are at least 512 clk cycles apart, so the slow
  frame-clock domain cannot miss a `cfg_toggle`.
* **Frequency counter**: `ck_mon` is synchronized (2 flip-flops plus edge detect) and counted over a gate window of
  2^G clk cycles (G = 10..24). Expected count = N * 2^G / 1024, i.e. ((N_INT<<24 | N_FRAC) << G) >> 34.
* **Lock detect**: LOCK = 1 after two consecutive windows with |FCNT - expected| <= tolerance. It is cleared by
  the first window outside the tolerance and restarts after every configuration change.
* **AUTOBAND**: if there is no lock after 4 windows in the current VCO band, the search moves to the next band in
  the order 1, 2, 0, 3, 1, ... and stops when lock is achieved. After a configuration change the search restarts in
  the current band, and losing lock for 4 windows moves it on. Windows spent in recovery are not counted.
* **AUTO_RECOVER**: if not locked and FCNT > 1.25 * expected for 2 consecutive windows (the VCO may be faster than
  the dividers can follow), the PLL is disabled for one full window, which also resets the dividers, and then
  re-enabled.

### Frequency plan

| quantity | value |
|---|---|
| reference f_ref (`clk`) | 5-50 MHz supported, 10-33 MHz recommended, 25 MHz typical |
| N = N_INT + N_FRAC/2^24 | N >= 12 (integer-N); N >= 16 recommended in fractional mode (MASH-3 swings N_k by -3..+4) |
| f_vco | 500 MHz-1 GHz (band 1); bands: 0: 650-1800, 1: 430-1250, 2: 300-900, 3: 230-700 MHz (model values) |
| CK_OUT | f_vco / 2^(DIV_SEL+1). The TT output pads are slow: use DIV_SEL >= 3 (<= ~60 MHz) on uo[0] |
| frequency resolution | f_ref / 2^24 (1.5 Hz at 25 MHz) |

### Pin map

| pin | function |
|---|---|
| ui[7:0] | N_INT in pin mode |
| uio[0] | SDA (open drain; needs an external or MCU pull-up) |
| uio[1] | SCL (input) |
| uio[3:2] | Icp code bits [2:1] in pin mode (bit 0 = 1): 20/40/60/80 uA |
| uio[7:4] | DIV_SEL in pin mode |
| uo[0] | CK_OUT |
| uo[1] | LOCK |
| uo[2] | FB_MON (feedback / 2, f_ref/2 when locked) |
| uo[3] | CK_MON (f_vco / 1024) |
| uo[4] | REF_MON (f_ref / 2) |
| uo[5] | I2C_MODE (register configuration active) |
| uo[6] | FCNT_VALID (a gate window completed since the last configuration change) |
| uo[7] | FCNT_TICK (toggles at the end of every gate window) |

### Register map (I2C address 0x52)

The register pointer is 4 bits and auto-increments (wrapping 0x0F to 0x00) on every byte written or read.

| addr | name | access | reset | description |
|---|---|---|---|---|
| 0x00 | CTRL | R/W, staged, commits | 0x01 | bit0 PLL_EN, bit1 I2C_MODE, bits3:2 SDM_ORDER (0 int-N, 1..3 MASH order), bit4 DITHER, bit5 CP_OFFSET |
| 0x01 | N_INT | R/W, staged | 0x20 | integer part of N |
| 0x02 | FRAC0 | R/W, staged | 0x00 | N_FRAC[7:0] |
| 0x03 | FRAC1 | R/W, staged | 0x00 | N_FRAC[15:8] |
| 0x04 | FRAC2 | R/W, staged, commits | 0x00 | N_FRAC[23:16] |
| 0x05 | ICP_DIV | R/W, staged | 0x34 | bits6:4 ICP (Icp = 10 uA * (ICP+1)), bits3:0 DIV_SEL |
| 0x06 | GATE | R/W | 0x10 | gate exponent G, window = 2^G clk cycles, clamped to 10..24 |
| 0x07 | TOL | R/W | 0x04 | lock tolerance (counts) |
| 0x08-0x0B | FCNT | R | 0 | last count, little endian (reading 0x08 latches bytes 1-3: read as a burst) |
| 0x0C | STATUS | R | - | bit0 LOCK, bit1 FCNT_VALID, bit2 I2C_MODE, bit3 RECOVER_ACTIVE, bits5:4 active VCO band |
| 0x0D | CONFIG2 | R/W, immediate | 0x0D | bits1:0 VCO_BAND, bit2 AUTO_RECOVER, bit3 AUTOBAND (I2C mode only) |
| 0x0F | ID | R | 0xA7 | chip ID |

GATE, TOL and CONFIG2 take effect immediately; GATE and TOL also apply in pin mode. Pin mode always uses
VCO band 1 as the starting point, with AUTOBAND and AUTO_RECOVER enabled.

## Analog design

> **PLACEHOLDER - to be written by the analog designer** (VCO and bands, charge pump and offset current,
> loop filter, bias, macro layout and pins, measured or simulated performance).
>
> For reference, the behavioral model used in the digital simulations (`src/pll_core_model.v`) assumes:
> Icp = 10 uA * (ICP+1), an optional 5 % offset sink current, R1 = 6 kOhm in series with C1 = 40 pF and C2 = 3 pF
> in parallel, Vc control range 0-1.5 V, VCO bands as listed in the frequency plan, and UP raising the frequency.

## How to test

### Pin mode (no software needed)

1. Feed a 25 MHz clock (`clk`), keep `rst_n` low for a few cycles and then release it.
2. Set `ui_in` = N_INT, for example 32 for 800 MHz. Set uio[3:2] = 01 (Icp 40 uA) and uio[7:4] = DIV_SEL,
   for example 4 for CK_OUT = 800 MHz / 32 = 25 MHz.
3. CK_MON (uo[3]) is f_vco / 1024 = 781.25 kHz and FB_MON (uo[2]) is 12.5 MHz when locked. LOCK (uo[1]) uses the
   default 2^16-cycle gate, so it rises about 5 ms after power-up.

### I2C (register mode)

The bus is standard I2C (100 kHz, 400 kHz, or up to 1 MHz with clk >= 25 MHz). SDA is open drain, so a pull-up
is needed on uio[0] and uio[1]. Example: f_ref = 25 MHz, f_vco = 756.25 MHz, so N = 30.25, N_INT = 30 and
N_FRAC = 0.25 * 2^24 = 0x400000, with 3rd-order MASH, Icp 40 uA and DIV_SEL 4:

```
S 0xA4 0x06 0x0C P                          GATE = 12 (164 us window at 25 MHz)
S 0xA4 0x01 0x1E 0x00 0x00 0x40 0x34 P      N_INT=30, FRAC=0x400000, ICP=3, DIV_SEL=4
S 0xA4 0x00 0x0F P                          CTRL: PLL_EN | I2C_MODE | SDM_ORDER=3  (commit)
S 0xA4 0x0C Sr 0xA5 [STATUS] P              wait for bit0 (LOCK)
S 0xA4 0x08 Sr 0xA5 [F0] [F1] [F2] [F3] P   FCNT = 30.25 * 2^12 / 1024 = 121
```

MicroPython (e.g. on the demo board RP2040, with SDA/SCL wired to uio[0]/uio[1]):

```python
from machine import I2C
A = 0x52
i2c = I2C(0, freq=400_000)                       # use the pins connected to uio[1:0]
assert i2c.readfrom_mem(A, 0x0F, 1)[0] == 0xA7   # ID
n = 30.25
frac = round((n % 1) * (1 << 24))
i2c.writeto_mem(A, 0x06, bytes([12]))            # gate 2^12
i2c.writeto_mem(A, 0x01, bytes([int(n), frac & 0xFF, (frac >> 8) & 0xFF, frac >> 16, 0x34]))
i2c.writeto_mem(A, 0x00, bytes([0x0F]))          # PLL_EN | I2C_MODE | MASH-3, commit
status = i2c.readfrom_mem(A, 0x0C, 1)[0]         # bit0 lock, bits5:4 band
fcnt = int.from_bytes(i2c.readfrom_mem(A, 0x08, 4), "little")
print("f_vco ~", fcnt * 1024 / (1 << 12) * 25e6 / 1e6, "MHz")
```

To go back to pin mode, write CTRL with I2C_MODE = 0, for example `S 0xA4 0x00 0x01 P`.

### Simulation

`cd test && make` runs the system tests: the TT top with the pll_core behavioral model (pll_dig RTL plus a
real-number charge pump, loop filter and VCO model). They cover pin-mode integer-N, I2C registers, fractional
N = 30.25, the output divider, AUTOBAND and AUTO_RECOVER. `make -f Makefile.pll_dig` runs the pll_dig unit tests
with an ideal VCO clock: every N from 12 to 255, fractional averages, the output divider, the PFD and prescaler
self-start. `make DUMP_ALL=1` also dumps the macro internals to `tb.fst`.

## External hardware

* Reference clock on `clk` (the TT clock, 25 MHz typical).
* I2C host with pull-ups on uio[0] (SDA) and uio[1] (SCL), for example the demo-board RP2040. Optional: in pin mode
  only the DIP switches and inputs are needed.
* An oscilloscope or frequency counter on CK_OUT, CK_MON and FB_MON.
