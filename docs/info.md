<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

This is a fractional-N phase-locked loop that synthesizes about 300 MHz to 1.25 GHz (typical silicon, post-layout
simulation) from the Tiny Tapeout clock `clk`, which serves as the PLL reference. The VCO output is divided by 2 inside the analog macro (`ckv` = f_vco / 2).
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

* **Dual-modulus prescaler /2 /3**, clocked by `ckv` (timed at 714 MHz in the typical corner). It uses three flip-flops with at most one
  gate between them and starts itself from any state.
* **Pulse-swallow counter**, clocked by the prescaler output PRE (up to 357 MHz). Each frame divides by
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
  field selects the band. Use this only to measure the VCO tuning range with FCNT. FORCE_UP drives Vc to its
  clamp, the highest frequency of the band: about 1.25 GHz in band 0 for typical silicon, but up to about 2 GHz on
  fast silicon at low temperature. Above f_vco = 1.43 GHz (ckv = 714 MHz, the timing limit of the dividers) the
  prescaler can miscount, and FCNT then reads low or garbage. Nothing in the loop pulls the VCO back down while a
  force bit is set. To recover, clear FORCE_UP and set FORCE_DN (Vc ramps back to VDD), or toggle PLL_EN: PLL_EN =
  0 pulls both loop-filter nodes to VDD, which stops the VCO, and resets the dividers. The same applies to any
  "unlimited" register setting that asks for more than the hardware can do.

### Frequency plan and limits

| quantity | value |
|---|---|
| reference f_ref (`clk`) | 10-50 MHz, 25 MHz typical. The slow-corner timing (ss, 125 C) of the TT-side logic closes up to 25 MHz |
| N = N_INT + N_FRAC/2^16 | N_k = N_INT + y_k must stay in 4..511: N_INT >= 4 for integer-N, N_INT >= 7 for MASH-3. Not clamped: out-of-range values give wrong or wrapped divisions, but nothing locks up |
| f_vco | typical silicon: 300 MHz-1.25 GHz in four overlapping bands, see [Analog design](#analog-design). The upper end is set by the Vc clamp, and the dividers are timed to f_vco = 1.43 GHz |
| frequency resolution | 2 * f_ref / 2^16 (763 Hz at 25 MHz) |
| clock channels | f_vco / 2^(K+1), K = 0..7, phase step 1 / f_vco (PHASE in 2/f_vco steps plus HALF) |
| FCNT | 16 bit, 8.8 fixed point, N <= 255.99 |

The registers apply no range clamps: every field goes to the hardware as written.

### Charge-pump current and jitter

The loop filter is fixed, so ICP sets the loop bandwidth. A wider loop suppresses more VCO phase noise but passes
more of the sigma-delta quantization noise. The table comes from a linear model (`analog/sim/loop_jitter.py`) with
the post-layout VCO gain (Kv about 0.9 GHz/V), an assumed VCO phase noise of -100 dBc/Hz at 1 MHz offset,
f_ref = 25 MHz, f_vco / f_ref = 32, MASH-1-1-1, jitter referred to a 1 GHz carrier and integrated from 1 kHz to
f_ref / 2:

| ICP (Icp) | loop bandwidth | phase margin | VCO jitter | MASH-3 jitter | total, fractional |
|---|---|---|---|---|---|
| 0 (2.5 uA) | 0.42 MHz | 51 deg | 5.3 ps | 5.8 ps | **7.9 ps rms** |
| 3 (10 uA) | 1.28 MHz | 41 deg | 3.4 ps | 26.5 ps | 26.7 ps rms |

* **Fractional-N: use ICP = 0**, which the loop filter was optimized for. MASH-2 or MASH-1 lower the quantization
  noise further if their spurs are acceptable.
* **Integer-N (SDM_ORDER = 0): use ICP = 3** (the reset value). There is no quantization noise, so the wider loop
  gives the lowest jitter, about 3.4 ps rms.
* CP_OFFSET adds a constant sink current, which moves the PFD away from its dead zone in fractional mode at the
  cost of slightly higher reference spurs.
* Keep the chip outputs slow and few (see below). Fast edges on the pads couple into the VCO supply.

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

`hackin7_pll_analog` is a full-custom 124.32 x 138.32 um macro built from 3.3 V devices on Metal1 to Metal3. A single
Python description (`analog/scripts/pll_design.py`) generates the xschem schematics (`analog/xschem`), the SPICE
netlists (`analog/spice`) and the layout (`analog/layout/pnr.py`, a row-based device generator, placer and router).
The layout passes the KLayout GF180MCU DRC deck and Netgen LVS, and is extracted with Magic for the post-layout
simulations.

![hackin7_pll_analog layout](images/pll_analog.png)

* **VCO**: a 4-stage differential ring of Maneatis symmetric-load cells. Each load is a diode PMOS in parallel with
  a PMOS biased by Vc. A replica bias sets the NMOS tail current so that the swing runs from VDD down to Vc. The
  control is referenced to VDD (the VCO is tuned by Vsg = VDD - Vc), and the loop filter is also referenced to VDD,
  so supply noise appears as common mode. Two band bits switch MOS capacitors (about 24 fF and 48 fF) onto every
  ring node. Band 0 is the fastest band (no capacitor switched in) and band 3 the slowest.
* **Differential to single-ended**: a PMOS differential pair with a Vc-gated tail and an NMOS mirror load, followed
  by two inverters. The differential sensing keeps the duty cycle near 50 %.
* **Divide-by-2**: a TSPC flip-flop toggling on every VCO edge. `ckv` = f_vco / 2 goes to the digital macro, so the
  standard cells never see the full VCO frequency.
* **Charge pump**: a current-steering pump with a 2.5 uA unit current from a poly-resistor reference, Icp =
  2.5 uA * (ICP + 1). A unity-gain buffer holds the idle current-source drains at Vc, which removes charge sharing
  when a switch turns on. CP_OFFSET adds a constant sink current that keeps the PFD out of its dead zone in
  fractional mode. UP sinks current, which lowers Vc and raises the frequency.
* **Loop filter**: third order, passive, referenced to VDD. R1 = 40 kOhm in series with C1 = 22 pF, C2 = 2.2 pF in
  parallel, then R3 = 20 kOhm and C3 = 0.2 pF. The capacitors are PMOS devices in inversion and the resistors are
  ppolyf_u_1k segments. The values minimize the total integrated jitter including the MASH-1-1-1 quantization noise
  (`analog/sim/loop_opt.py`) at Icp = 2.5 uA.
* **Vc clamp**: an NMOS follower stops Vc from going lower than about 0.86 V, which caps the VCO frequency in each
  band (about 1.25 GHz in band 0 for typical silicon).
* **Enable**: PLL_EN = 0 pulls both loop-filter nodes to VDD, which stops the VCO. After PLL_EN = 1 the loop always
  starts from the lowest frequency and ramps up.
* **Decoupling**: every free slot in the device rows is filled with VDD-VSS MOS capacitors, about 6.6 pF in total.

### Post-layout simulation

The VCO was simulated on the extracted netlist (`analog/sim/tb_pex_vco.py`, `tb_pex_force.py`; results in
`analog/sim/pex_*.txt`). The table gives f_vco in MHz, from the frequency at Vsg = 1.5 V up to the clamp-limited
maximum that FORCE_UP reaches:

| corner | band 0 | band 1 | band 2 | band 3 |
|---|---|---|---|---|
| typical, 27 C, 3.3 V | 564-1249 | 449-1039 | 372-876 | 317-756 |
| ss, 125 C, 3.0 V | 371-709 | 299-594 | 257-505 | 334 (Vsg 1.8 V)-440 |
| ff, -40 C, 3.6 V | 887-1987 | 702-1651 | 576-1386 | 489-1188 |

* Band 0 continues down to about 300 MHz at Vsg = 1.2 V (typical), and the bands overlap. That gives
  300 MHz-1.25 GHz for typical silicon. The tuning gain is about 0.8-0.9 GHz/V in the middle of each band.
* The 500 MHz-1 GHz design range is covered at the typical and fast corners. At the slow corner (ss, 125 C,
  3.0 V) the clamp limits the VCO to about 710 MHz.
* The digital macro is timed for ckv = 714 MHz (f_vco = 1.43 GHz) in the typical corner, above the
  clamp-limited VCO maximum there. Only fast silicon at low temperature with FORCE_UP can outrun the dividers (see
  FORCE_UP / FORCE_DN above).
* Some sweep points report "no oscillation" at high Vsg. That is an artifact of starting the ring from its DC
  operating point at that Vsg. With Vc ramped from a low Vsg, as the loop does after PLL_EN, every band oscillates
  up to Vsg = 2.8 V (`analog/sim/pex_vco_ramp.txt`).

A transistor-level closed-loop simulation (`analog/sim/tb_pll.py`: the analog schematic and a standard-cell PFD,
with an ideal XSPICE divider) of the loop before the divide-by-2 was added locks 25 MHz to 800 MHz (divide by 32) in
8.3 us at Icp = 10 uA, with a mean frequency error of -3.9 ppm and 8 mV of ripple on Vc:

![closed-loop lock transient](images/pll_lock.png)

## Layout

![tile layout](images/chip.png)

The design uses a 1x2 tile. `hackin7_pll_analog` sits in the bottom-left corner, mirrored so that its pins face
`hackin7_pll_dig` on its right. The `up`, `dn` and `ckv` pins of the two macros are level with each other, so these
three nets cross the gap as short straight wires. The TT-side logic (I2C, registers, frequency counter and lock
detect) fills the band above the macros. The top-level Metal4 power straps connect to the Metal3 power stripes of
both macros.

The views are rebuilt as follows:

* `analog/layout/run_all.sh` generates, checks and extracts the analog macro and copies its GDS and LEF to
  `macros/hackin7_pll_analog`.
* `hard/pll_dig/harden.sh` hardens the fast digital macro with LibreLane (3.3 V `gf180mcu_as_sc_mcu7t3v3` cells,
  ckv constrained at 1.40 ns) into `macros/hackin7_pll_dig`.
* The tile is hardened with the standard Tiny Tapeout flow, with `src/config.json` placing the two macros.

The tile routes with no DRC errors, passes Magic and KLayout DRC and LVS, and passes all 13 checks of the Tiny
Tapeout precheck, including the full GF180MCU DRC and the antenna check. Timing is met at f_ref = 50 MHz in
the typical and fast corners. The slow corner (ss, 125 C, 3.0 V) closes up to f_ref = 25 MHz.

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
Use MASH-3 with Icp = 2.5 uA (the low-jitter setting for fractional-N), and four quadrature clocks at
f_vco / 16 = 47.27 MHz:

```
S 0x60 0x06 0x0C P                               GATE = 12 (164 us window at 25 MHz)
S 0x60 0x01 0x0F 0x00 0x20 P                     N_INT = 15, N_FRAC = 0x2000 (FRAC1 commits)
S 0x60 0x05 0x00 P                               ICP = 0 (2.5 uA)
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
i2c.writeto_mem(A, 0x05, bytes([0]))             # ICP = 0 (2.5 uA) for fractional-N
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

`make DUMP_ALL=1` also dumps the macro internals to `tb.fst`. `make GATES=yes` runs the system tests on the routed
tile netlist (copy `runs/wokwi/final/pnl/tt_um_hackin7_tapeouthackathon.pnl.v` to `test/gate_level_netlist.v`),
with the `hackin7_pll_dig` RTL and the analog model standing in for the two macros. All 7 system tests pass on
that netlist.

The analog testbenches in `analog/sim` run ngspice with the GF180MCU models:

* `tb_vco.py`, `tb_cp_dc.py` and `tb_div2.py`: VCO tuning and bands, charge-pump DC matching, and the
  divide-by-2 over the corners
* `tb_pll.py` and `analyze_pll.py`: the closed-loop transient
* `tb_pex_vco.py` and `tb_pex_force.py`: post-layout VCO sweeps and FORCE_UP on the extracted macro
* `loop_model.py`, `loop_opt.py` and `loop_jitter.py`: the linear loop model, the loop-filter optimization and the
  jitter estimate

## External hardware

* A reference clock on `clk` (the TT clock, 25 MHz typical).
* An I2C host with pull-ups on uio[0] (SDA) and uio[1] (SCL), for example the demo-board RP2040. In pin mode only
  the DIP switches are needed.
* An oscilloscope or frequency counter on CH0..CH3, CK_MON and FB_MON. Keep the observed outputs at or below
  ~50 MHz (see "Output pins and noise").
