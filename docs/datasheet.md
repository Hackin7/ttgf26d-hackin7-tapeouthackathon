# tt_um_hackin7_tapeouthackathon

## 300 MHz to 1.25 GHz Fractional-N Frequency Synthesizer with Four Phase-Adjustable Outputs and I2C Interface

**PRELIMINARY.** This datasheet describes a design that has not yet been fabricated. All performance figures
come from simulation: post-layout (extracted) simulation for the VCO, transistor-level simulation for the
closed loop, static timing analysis for the digital logic, and a linear model for jitter. Silicon measurements
will replace them. The source of every number is listed in the [Electrical characteristics](#63-electrical-characteristics).

---

## 1 Features

* Integrated VCO, charge pump and loop filter: **no external components** besides the reference clock (a crystal
  oscillator module is recommended; a bare crystal is not supported, see 8.5)
* Output frequency range (VCO, typical silicon): **300 MHz to 1.25 GHz** in four overlapping bands
* **Fractional-N** feedback divider with a 16-bit fractional word
  * 763 Hz frequency resolution at f_ref = 25 MHz
  * Third-order **MASH-1-1-1 sigma-delta modulator**, order selectable 1 to 3, plus integer-N mode
  * Optional LSB dither and charge-pump offset current for low fractional spurs
* Programmable **charge-pump current**: 2.5 uA to 20 uA in 2.5 uA steps
* Estimated integrated jitter (linear model, 1 kHz to 12.5 MHz, see 6.3): **3.4 ps rms** integer-N, **7.9 ps rms**
  fractional-N
* **Four clock outputs**, each with:
  * an independent divider: f_vco / 2 to f_vco / 256 (divide by 2^(K+1), K = 0 to 7)
  * a programmable phase offset with a resolution of one VCO period (1.25 ns at 800 MHz)
  * deterministic phase alignment of all outputs on a SYNC command
* On-chip **frequency counter** and **lock detector**, readable over I2C
* **Automatic VCO band selection** and automatic recovery from VCO overrange
* Open-loop **test modes** (FORCE_UP, FORCE_DN) to measure the top of each VCO band
* **I2C target interface**, 100 kHz to 1 MHz; address 0x30 to 0x33, selected with two pins
* **Pin-programmable mode** for integer-N operation without software
* 3.3 V supply, GF180MCU 180 nm CMOS, 2 Tiny Tapeout tiles (346.64 um x 325.36 um)

## 2 Applications

* Clock generation for experiments with high-speed logic, ADCs and SerDes test structures
* Multi-phase and quadrature clock generation
* Teaching and characterization of PLLs, VCOs and sigma-delta modulators
* Frequency synthesis from a low-cost crystal oscillator

## 3 Description

The device is a fractional-N phase-locked loop (PLL) frequency synthesizer. It multiplies the reference clock on
`clk` (10 MHz to 50 MHz) up to a VCO frequency of 300 MHz to 1.25 GHz, set in steps of 2 * f_ref / 65536. The VCO,
charge pump and third-order loop filter are on chip.

The VCO output is divided by 2 (`ckv`) and drives the feedback divider and four output channels. Each channel
divides `ckv` by a power of two and can be delayed in steps of one VCO period, so the outputs can be set up as
in-phase, quadrature or arbitrarily skewed clocks. A SYNC command restarts all channels from the same edge.

An I2C interface gives access to all settings and to an on-chip frequency counter, so the VCO frequency can be read
back without a frequency counter instrument. Without a host, the device starts in pin mode, where the input pins
select the integer multiplier, the charge-pump current and the output divider.

**Device information**

| item | value |
|---|---|
| design | `tt_um_hackin7_tapeouthackathon` (Tiny Tapeout, GF180MCU shuttle) |
| process | GlobalFoundries GF180MCU (180 nm CMOS), 3.3 V devices |
| area | 2 tiles (1x2), 346.64 um x 325.36 um |
| supply | 3.3 V nominal (3.0 V to 3.6 V) |

**Simplified block diagram**

```
                 ┌──────────────────────────── hackin7_pll_analog ─────────────────────────────┐
 clk ──┬───► PFD ─up/dn─► charge pump ──► loop filter ──Vc──► VCO (4 bands) ──► ÷2 ──────────┐ │
       │      ▲               ▲ ICP, CP_OFFSET                     ▲ band                    │ │
       │      │               └───────────────────────────────────────────────────────────── │ ┘
       │      │                                                                       ckv    │
       │      └── ÷ N_k  (prescaler /2/3 + counter) ◄── MASH-1-1-1 (N_INT, N_FRAC) ◄─────────┤
       │                                                                                     │
       │          4 output channels: ÷ 2^K, PHASE, HALF, SYNC  ◄─────────────────────────────┘
       │               └──► CH0 (uo[0]), CH1..CH3 (uo[2..4])
       │
       └──► I2C registers ── frequency counter ── lock detect ── AUTOBAND / AUTO_RECOVER ──► LOCK (uo[1])
```

## 4 Revision history

| revision | date | change |
|---|---|---|
| 0.1 | December 2026 | Preliminary release, simulation data only |

## 5 Pin configuration and functions

The pins are the standard Tiny Tapeout project pins.

| pin | name | type | description |
|---|---|---|---|
| clk | CLK | I | Reference clock input (f_ref), 10 MHz to 50 MHz |
| rst_n | RST_N | I | Active-low reset. Resets all registers and dividers |
| ena | ENA | I | Tiny Tapeout design enable (always 1 when the design is selected) |
| ui[5:0] | N_INT[5:0] | I | Pin mode: integer multiplier N_INT (4 to 63). Ignored in I2C mode |
| ui[6] | A0 | I | I2C address bit 0 |
| ui[7] | A1 | I | I2C address bit 1 |
| uio[0] | SDA | I/O, open drain | I2C data. Needs an external pull-up |
| uio[1] | SCL | I | I2C clock. Needs an external pull-up |
| uio[3:2] | ICP[2:1] | I | Pin mode: charge-pump current code bits 2:1 (bit 0 = 1): 5, 10, 15 or 20 uA |
| uio[6:4] | K0[2:0] | I | Pin mode: CH0 divider exponent K (CH0 = f_vco / 2^(K+1)) |
| uio[7] | - | I | Not used |
| uo[0] | CH0 | O | Output channel 0 |
| uo[1] | LOCK | O | Lock indicator (high when locked) |
| uo[2] | FB_MON / CH1 | O | Feedback divider output / 2, or CH1 when MULTI_OUT = 1 |
| uo[3] | CK_MON / CH2 | O | VCO frequency / 1024, or CH2 when MULTI_OUT = 1 |
| uo[4] | REF_MON / CH3 | O | Reference / 2, or CH3 when MULTI_OUT = 1 |
| uo[5] | I2C_MODE | O | High when the registers control the device |
| uo[6] | FCNT_VALID | O | High when the frequency counter holds a valid result |
| uo[7] | FCNT_TICK | O | Toggles at the end of every frequency-counter gate window |

## 6 Specifications

### 6.1 Absolute maximum ratings

The absolute maximum ratings (supply voltage, input voltage, ESD, storage temperature) are those of the Tiny
Tapeout GF180MCU chip and its carrier board. Refer to the Tiny Tapeout documentation.

### 6.2 Recommended operating conditions

| parameter | min | nom | max | unit | notes |
|---|---|---|---|---|---|
| supply voltage | 3.0 | 3.3 | 3.6 | V | |
| junction temperature | -40 | 27 | 125 | C | the VCO range narrows at high temperature, see 6.3 |
| reference frequency f_ref, 27 C | 10 | 25 | 50 | MHz | |
| reference frequency f_ref, full temperature range | 10 | 25 | 25 | MHz | slow-corner timing of the control logic |
| I2C clock frequency f_SCL | | | 1000 | kHz | f_SCL = 1 MHz needs f_ref >= 25 MHz |

### 6.3 Electrical characteristics

Typical values at 27 C, VDD = 3.3 V, f_ref = 25 MHz. Minimum and maximum values are the extremes of the slow
(ss, 125 C, 3.0 V) and fast (ff, -40 C, 3.6 V) process corners. Source: **PEX** = post-layout simulation of the
extracted analog macro, **SCH** = transistor-level schematic simulation, **STA** = static timing analysis,
**MOD** = linear loop model, **DES** = by design.

#### Reference input and phase detector

| parameter | conditions | min | typ | max | unit | source |
|---|---|---|---|---|---|---|
| PFD frequency f_PFD | f_PFD = f_ref (no reference divider) | 10 | 25 | 50 | MHz | DES |
| PFD type | tri-state, with anti-dead-zone reset delay | | | | | DES |

#### Charge pump and loop filter

| parameter | conditions | min | typ | max | unit | source |
|---|---|---|---|---|---|---|
| charge-pump current Icp | Icp = 2.5 uA * (ICP + 1), ICP = 0 to 7 | 2.5 | | 20 | uA | DES |
| charge-pump current step | | | 2.5 | | uA | DES |
| offset sink current | CP_OFFSET = 1 | | 0.15 * Icp | | | DES |
| loop filter | R1 = 40 kOhm, C1 = 22 pF, C2 = 2.2 pF, R3 = 20 kOhm, C3 = 0.2 pF, all on chip | | | | | DES |
| loop bandwidth | ICP = 0, Kv = 0.9 GHz/V, f_vco / f_ref = 32 | | 0.42 | | MHz | MOD |
| loop bandwidth | ICP = 3, Kv = 0.9 GHz/V, f_vco / f_ref = 32 | | 1.28 | | MHz | MOD |
| phase margin | ICP = 0 / ICP = 3, same conditions | | 51 / 41 | | deg | MOD |

The loop bandwidth is proportional to Icp * Kv / N. It is lower in the slower bands, where Kv is smaller (see
the VCO table).

#### VCO

| parameter | conditions | min | typ | max | unit | source |
|---|---|---|---|---|---|---|
| VCO frequency, all bands | typical silicon | | 0.30 to 1.25 | | GHz | PEX |
| VCO maximum frequency (band 0, at the Vc clamp) | ss, 125 C, 3.0 V / typical / ff, -40 C, 3.6 V | 0.71 | 1.25 | 1.99 | GHz | PEX |
| VCO gain Kv | band 0, typical, over the tuning range | | 0.63 to 0.89 | | GHz/V | PEX |
| VCO gain Kv | band 3, typical, over the tuning range | | 0.43 to 0.52 | | GHz/V | PEX |
| VCO gain Kv | all bands, all corners | 0.36 | | 1.25 | GHz/V | PEX |
| number of bands | selected by VCO_BAND or AUTOBAND | | 4 | | | DES |

VCO frequency range per band (MHz), from the frequency at Vsg = VDD - Vc = 1.5 V up to the Vc clamp:

| corner | band 0 | band 1 | band 2 | band 3 |
|---|---|---|---|---|
| typical, 27 C, 3.3 V | 564 to 1249 | 449 to 1039 | 372 to 876 | 317 to 756 |
| ss, 125 C, 3.0 V | 371 to 709 | 299 to 594 | 257 to 505 | 334 to 440 |
| ff, -40 C, 3.6 V | 887 to 1987 | 702 to 1651 | 576 to 1386 | 489 to 1188 |

Band 0 tunes down to 297 MHz at Vsg = 1.2 V (typical). For the ss corner, band 3 starts at Vsg = 1.8 V.

#### Dividers and modulator

| parameter | conditions | min | typ | max | unit | source |
|---|---|---|---|---|---|---|
| ckv frequency (= f_vco / 2), divider timing limit | typical corner | | | 714 | MHz | STA |
| ckv frequency, divider timing limit | slow corner (estimate: typical / 1.5) | | | 475 | MHz | STA |
| divide-by-2 input frequency | all corners | | | 1.8 | GHz | SCH |
| instantaneous divide ratio N_k | N_k = N_INT + y_k | 4 | | 511 | | DES |
| integer part N_INT | integer-N / MASH-3 | 4 / 7 | | 255 | | DES |
| fractional word N_FRAC | | 0 | | 65535 | | DES |
| frequency resolution | 2 * f_ref / 2^16, f_ref = 25 MHz | | 763 | | Hz | DES |
| modulator output range y_k | order 1 / 2 / 3 | | 0..1 / -1..2 / -3..4 | | | DES |

#### Closed-loop performance

| parameter | conditions | min | typ | max | unit | source |
|---|---|---|---|---|---|---|
| lock time | f_ref = 25 MHz to f_vco = 800 MHz, ICP = 3, starting from Vsg = 1.55 V, earlier design revision without the divide-by-2 | | 8.3 | | us | SCH |
| frequency error after lock | same conditions, average | | -3.9 | | ppm | SCH |
| control-voltage ripple | same conditions | | 8 | | mV | SCH |
| integrated jitter, integer-N | ICP = 3, 1 kHz to 12.5 MHz, f_vco = 1 GHz, VCO -100 dBc/Hz at 1 MHz | | 3.4 | | ps rms | MOD |
| integrated jitter, fractional-N | ICP = 0, MASH-3, same conditions | | 7.9 | | ps rms | MOD |
| integrated jitter, fractional-N | ICP = 3, MASH-3, same conditions | | 26.7 | | ps rms | MOD |

The jitter figures use an assumed VCO phase noise and are estimates only.

#### Output channels

| parameter | conditions | min | typ | max | unit | source |
|---|---|---|---|---|---|---|
| channel frequency | f_vco / 2^(K+1), K = 0 to 7 | f_vco / 256 | | f_vco / 2 | | DES |
| recommended frequency at an output pin | to limit supply noise and pad distortion | | | 50 | MHz | DES |
| duty cycle | all K | | 50 | | % | DES |
| phase step | HALF = 1 | | 1 / f_vco | | | DES |
| phase range | PHASE = 0 to 2^K - 1 ckv cycles, plus HALF | 0 | | 2^(K+1) - 1 | VCO periods | DES |
| output levels and drive | Tiny Tapeout GPIO pad | | | | | |

#### Frequency counter and lock detector

| parameter | conditions | min | typ | max | unit | source |
|---|---|---|---|---|---|---|
| gate window | 2^G clk cycles, G = GATE | 2^9 | 2^16 | 2^17 | cycles | DES |
| FCNT format | 256 * f_ckv / f_ref = 128 * f_vco / f_ref, 8.8 fixed point | | | | | DES |
| f_vco resolution per window | 1024 * f_ref / 2^G; f_ref = 25 MHz, G = 17 | | 195 | | kHz | DES |
| lock tolerance | \|FCNT - 256 * N\| <= 4 * TOL | | | | | DES |
| lock indication delay | 2 consecutive windows inside the tolerance | | 2 | 3 | windows | DES |

#### Power (estimates)

| parameter | conditions | min | typ | max | unit | source |
|---|---|---|---|---|---|---|
| fast digital macro power | ckv = 714 MHz, default switching activity | | 30 | | mW | STA |
| control logic power | f_ref = 50 MHz, default switching activity | | 7.8 | | mW | STA |
| analog macro supply current | f_vco = 800 MHz | | TBD | | mA | SCH |

The digital power figures assume a default switching activity for every net and should be read as upper-bound
estimates. The fast digital macro scales roughly with f_vco.

### 6.4 I2C timing

The I2C interface follows the I2C-bus specification for 7-bit addressing in Standard-mode (100 kHz), Fast-mode
(400 kHz) and Fast-mode Plus (1 MHz). SCL and SDA are sampled with `clk` through two-stage synchronizers and a
two-sample glitch filter. The device never stretches the clock.

| parameter | min | max | unit | notes |
|---|---|---|---|---|
| f_SCL | | 1000 | kHz | verified in simulation with f_ref = 25 MHz and 50 MHz |
| target address | 0x30 | 0x33 | | 0x30 \| {A1, A0} |

### 6.5 Typical characteristics

![VCO tuning curves](images/vco_tuning.png)

*Figure 1. VCO frequency versus control voltage, post-layout, typical corner. The diamonds mark the highest
frequency of each band, set by the Vc clamp.*

![Closed-loop lock transient](images/pll_lock.png)

*Figure 2. Closed-loop lock transient, f_ref = 25 MHz to f_vco = 800 MHz, ICP = 3 (transistor-level simulation,
earlier design revision without the divide-by-2).*

## 7 Detailed description

### 7.1 Overview

The device is a type-II charge-pump PLL. A tri-state phase-frequency detector (PFD) compares the reference with
the divided VCO clock and drives a charge pump. A passive third-order loop filter converts the charge-pump current
into the VCO control voltage Vc. A differential ring VCO generates f_vco, which is divided by 2 to `ckv`. A
dual-modulus prescaler and a pulse-swallow counter divide `ckv` by N_k, and a MASH-1-1-1 sigma-delta modulator
changes N_k every reference cycle so that the average divide ratio is N_INT + N_FRAC / 2^16. In lock:

```
f_vco = 2 * f_ref * (N_INT + N_FRAC / 2^16)
f_CHn = f_vco / 2^(K_n + 1)
```

The design is split into three blocks: a full-custom analog macro (PFD excluded), a fast digital macro running from
`ckv`, and the control logic running from `clk`. See `info.md` for the circuit-level description.

### 7.2 Functional block diagram

```
 clk (f_ref) ─┬──────────────────────────────────────────────────────────────────┐ ref_clk
              │ control logic (clk domain)                                       │
 ui/uio pins ─┤ I2C target + registers ── config, cfg_toggle, SYNC ──► fast digital macro ◄─┘
              │ pin-mode logic                                       (ckv domain)
              │ frequency counter ◄─ ck_mon (f_vco/1024)                │ up/dn  ▲ ckv
              │ lock detect, AUTOBAND, AUTO_RECOVER ── icp, band, en ─► analog macro
              └── uo[0] CH0, uo[2..4] CH1..CH3 or FB_MON / CK_MON / REF_MON   (CP, loop filter, VCO, /2)

 fast digital macro:
   ref_clk ─► PFD ─up/dn─► (analog) ─ckv─┬─► /2/3 prescaler ─PRE─► pulse-swallow counter ─FB─┐
               ▲                         │        ▲ MC                    ▲ P, S             │
               └──── FB retimed by ckv ◄─┤        └──── MASH-1-1-1 SDM ◄──┴── fbclk ◄────────┘
                                         └─► ckv/2 timebase + 4 clock channels ─► CH0..CH3, ck_mon
```

### 7.3 Feature description

#### 7.3.1 Phase-frequency detector

The PFD is built from two flip-flops with a common reset. Its reset path has a short delay, so both outputs
pulse briefly on every cycle, which keeps the charge pump out of the dead zone. The feedback edge is retimed by a
`ckv` flip-flop before it reaches the PFD, so the feedback period is an exact number of `ckv` cycles.

#### 7.3.2 Charge pump

The charge pump steers a current of Icp = 2.5 uA * (ICP + 1) into or out of the loop filter. A unity-gain buffer
keeps the inactive current sources at the loop-filter voltage, which avoids charge sharing when a switch turns on.
With CP_OFFSET = 1, a constant sink current of about 0.15 * Icp is added. The loop then settles with a constant
phase offset, so the PFD always operates away from zero phase error, where its response is most linear. This is
intended to lower fractional spurs, at the cost of higher reference spurs; it has not been characterized yet.

#### 7.3.3 Loop filter

The loop filter is a third-order passive network referenced to VDD: R1 + C1 (main integrator and stabilizing
zero), C2 (first pole) and R3 + C3 (second pole, attenuates reference ripple). It is fully integrated. Its values
were optimized for minimum total jitter in fractional mode at ICP = 0.

#### 7.3.4 VCO and band selection

The VCO is a four-stage differential ring oscillator with symmetric loads and replica bias. It is tuned by
Vsg = VDD - Vc: a lower Vc gives a higher frequency. Switched capacitors split the range into four overlapping
bands; band 0 is the fastest. An NMOS clamp limits how far Vc can fall, which sets the top frequency of each band
(see the VCO table and Figure 1).

The band is chosen by VCO_BAND (CONFIG2[1:0]) or, with AUTOBAND = 1, by a search (see 7.3.9).

#### 7.3.5 Divide-by-2

A true single-phase clock (TSPC) flip-flop divides the VCO by 2. Its output `ckv` has close to 50 % duty cycle and
is the clock for everything downstream.

#### 7.3.6 Feedback divider and sigma-delta modulator

The feedback divider is a /2 /3 dual-modulus prescaler followed by a pulse-swallow counter. Together they divide
`ckv` by any integer N_k from 4 to 511.

The MASH-1-1-1 modulator adds a sequence y_k to N_INT so that the average of N_k equals N_INT + N_FRAC / 2^16:

| SDM_ORDER | mode | y_k range | N_INT range for N_k in 4..511 |
|---|---|---|---|
| 0 | integer-N | 0 | 4 to 255 |
| 1 | first order | 0 to 1 | 4 to 255 |
| 2 | second order (MASH-1-1) | -1 to 2 | 5 to 255 |
| 3 | third order (MASH-1-1-1) | -3 to 4 | 7 to 255 |

Higher orders push the quantization noise further out in frequency, where the loop filter removes it, but use a
wider spread of divide ratios. DITHER = 1 sets the LSB of the fractional input, which breaks up periodic patterns
(idle tones) for fractions with few set bits.

N_INT, N_FRAC, SDM_ORDER and DITHER are **double-buffered**: they are loaded together into the modulator at a
feedback-cycle boundary after a commit (a write to CTRL or FRAC1). The other registers act immediately.

#### 7.3.7 Output channels

Each of the four channels divides `ckv` by 2^K (K = 0 to 7), with 50 % duty cycle. PHASE delays the channel by
PHASE mod 2^K `ckv` cycles, and HALF adds a further half `ckv` cycle (one VCO period) through a falling-edge
flip-flop. After a SYNC (CLKCTRL bit 0), the rising edges of channel n are at

```
t = t0 + (PHASE_n mod 2^K_n) + HALF_n / 2 + m * 2^K_n      (in ckv cycles)
```

for every channel and every K, so the phase relationships are repeatable. Write the channel settings first, then
SYNC. A disabled channel holds its state and its output stays low. When all channels and the monitors are off,
the channel timebase stops as well, which removes its switching noise.

CH0 is always on uo[0]. CH1 to CH3 appear on uo[2] to uo[4] when MULTI_OUT = 1; otherwise these pins carry the
monitor clocks.

#### 7.3.8 Frequency counter and lock detector

The frequency counter counts edges of CK_MON (f_vco / 1024) during a gate window of 2^G reference cycles and
reports FCNT = 128 * f_vco / f_ref, so that FCNT = 256 * N in lock (8.8 fixed point). A window in which the
configuration changed is discarded. FCNT_VALID shows that FCNT holds a valid result, and FCNT_TICK toggles at the
end of every window. FCNT does not change during an I2C read, so the two FCNT bytes always belong together.

LOCK goes high after two consecutive windows with |FCNT - 256 * N| <= 4 * TOL and low after the first window
outside the tolerance. The comparison uses N_FRAC truncated to 8 bits. This is a frequency lock detector: it
confirms the average frequency, not the phase.

#### 7.3.9 AUTOBAND and AUTO_RECOVER

* **AUTOBAND** (CONFIG2[3]): if LOCK does not go high within 4 windows, the next band is tried, in the order 1,
  2, 0, 3. The search stops at the first band that locks. STATUS[5:4] shows the band in use.
* **AUTO_RECOVER** (CONFIG2[2]): if the loop is not locked and FCNT stays above 1.25 times the target for two
  windows, the PLL is disabled for one window and then restarted. This recovers from a VCO that runs faster than
  the dividers can count. STATUS[3] is high during recovery.

#### 7.3.10 Open-loop test modes

FORCE_UP (CONFIG2[4]) holds the charge pump on in the up direction, which drives Vc to its clamp and the VCO to
the top of the band. FORCE_DN (CONFIG2[5]) holds it on in the down direction, which pulls Vc to VDD: the VCO stops
(it does not run below its start-up frequency, about 300 MHz in band 0 and 320 MHz to 450 MHz in bands 1 to 3 for
typical silicon), and FCNT reads 0. Setting both holds Vc at its present value. The frequency counter keeps
measuring, so the maximum frequency of each band can be read out, and a band's frequency at any Vc on the way up
by clearing FORCE_UP early (both bits set). Lock detection, AUTOBAND and AUTO_RECOVER are paused while a force
bit is set. The force bits work in I2C mode only.

> **Caution.** On fast silicon at low temperature, FORCE_UP can drive the VCO to about 2 GHz, which is above the
> divider timing limit (f_vco = 1.43 GHz). The dividers and the frequency counter may then miscount. To recover,
> set FORCE_DN instead of FORCE_UP, or clear and set PLL_EN.

### 7.4 Device functional modes

| mode | entered by | behaviour |
|---|---|---|
| **pin mode** | reset; CTRL.I2C_MODE = 0 | Integer-N. N_INT = ui[5:0], ICP = {uio[3:2], 1}, CH0 with K = uio[6:4], monitors on, AUTOBAND and AUTO_RECOVER on. A change of ui[5:0] is applied within 256 clk cycles |
| **I2C mode** | CTRL.I2C_MODE = 1 | All settings from the registers |
| **power-down** | CTRL.PLL_EN = 0 (I2C mode) | Loop filter pulled to VDD, VCO stopped, dividers held in reset. Registers and I2C stay active |
| **open loop** | CONFIG2.FORCE_UP or FORCE_DN = 1 (I2C mode) | Charge pump forced, see 7.3.10 |

The registers keep their values when switching from I2C mode back to pin mode.

### 7.5 Programming

The device is an I2C target with the 7-bit address 0x30 | {A1, A0} (0x30 to 0x33), set by ui[7:6].

* **Write**: START, address + W, register pointer, data, data, ..., STOP. The pointer increments after every byte.
* **Read**: START, address + W, register pointer, repeated START, address + R, data, data, ..., NACK, STOP. A read
  without a pointer write starts at the current pointer.
* The pointer is 5 bits wide and wraps from 0x1F to 0x00. Reserved addresses read 0 and ignore writes.
* Writing CTRL (0x00) or FRAC1 (0x03) **commits** N_INT, N_FRAC, SDM_ORDER and DITHER to the modulator. Commits are
  applied at most once per 256 clk cycles; a later commit is held until then. A burst write to 0x01 to 0x03
  therefore updates N in one step.

### 7.6 Register map

| addr | name | access | reset | bit 7 | bit 6 | bit 5 | bit 4 | bit 3 | bit 2 | bit 1 | bit 0 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 0x00 | CTRL | R/W | 0x01 | - | - | CP_OFFSET | DITHER | SDM_ORDER[1] | SDM_ORDER[0] | I2C_MODE | PLL_EN |
| 0x01 | N_INT | R/W | 0x10 | N_INT[7:0] | | | | | | | |
| 0x02 | FRAC0 | R/W | 0x00 | N_FRAC[7:0] | | | | | | | |
| 0x03 | FRAC1 | R/W | 0x00 | N_FRAC[15:8] | | | | | | | |
| 0x05 | ICP | R/W | 0x03 | - | - | - | - | - | ICP[2] | ICP[1] | ICP[0] |
| 0x06 | GATE | R/W | 0x10 | - | - | - | G[4] | G[3] | G[2] | G[1] | G[0] |
| 0x07 | TOL | R/W | 0x04 | TOL[7:0] | | | | | | | |
| 0x08 | FCNT0 | R | - | FCNT[7:0] | | | | | | | |
| 0x09 | FCNT1 | R | - | FCNT[15:8] | | | | | | | |
| 0x0C | STATUS | R | - | - | - | BAND[1] | BAND[0] | RECOVER | I2C_MODE | FCNT_VALID | LOCK |
| 0x0D | CONFIG2 | R/W | 0x0D | - | - | FORCE_DN | FORCE_UP | AUTOBAND | AUTO_RECOVER | VCO_BAND[1] | VCO_BAND[0] |
| 0x0F | ID | R | 0xA7 | ID[7:0] | | | | | | | |
| 0x10 | CH0_CFG | R/W | 0x14 | - | - | - | EN | HALF | K[2] | K[1] | K[0] |
| 0x11 | CH0_PHASE | R/W | 0x00 | - | PHASE[6:0] | | | | | | |
| 0x12 | CH1_CFG | R/W | 0x00 | as CH0_CFG | | | | | | | |
| 0x13 | CH1_PHASE | R/W | 0x00 | as CH0_PHASE | | | | | | | |
| 0x14 | CH2_CFG | R/W | 0x00 | as CH0_CFG | | | | | | | |
| 0x15 | CH2_PHASE | R/W | 0x00 | as CH0_PHASE | | | | | | | |
| 0x16 | CH3_CFG | R/W | 0x00 | as CH0_CFG | | | | | | | |
| 0x17 | CH3_PHASE | R/W | 0x00 | as CH0_PHASE | | | | | | | |
| 0x18 | CLKCTRL | R/W | 0x04 | - | - | - | - | - | MON_EN | MULTI_OUT | SYNC |

Addresses 0x04, 0x0A, 0x0B, 0x0E and 0x19 to 0x1F are reserved. No register clamps its value: settings outside the
ranges in section 6 are passed to the hardware unchanged, which allows experiments beyond the specified range.

#### 7.6.1 CTRL (0x00), reset 0x01

Writing this register commits N_INT, N_FRAC, SDM_ORDER and DITHER.

| bit | field | description |
|---|---|---|
| 7:6 | - | Reserved, read 0 |
| 5 | CP_OFFSET | 1 = add the charge-pump offset sink current (about 0.15 * Icp). Can lower fractional spurs |
| 4 | DITHER | 1 = set the LSB of the modulator input to break up idle tones |
| 3:2 | SDM_ORDER | 0 = integer-N, 1 = first order, 2 = MASH-1-1, 3 = MASH-1-1-1 |
| 1 | I2C_MODE | 0 = pin mode, 1 = I2C mode (registers control the device) |
| 0 | PLL_EN | 1 = PLL running. 0 = power-down: loop filter to VDD, VCO stopped, dividers in reset (I2C mode only) |

#### 7.6.2 N_INT (0x01), reset 0x10

| bit | field | description |
|---|---|---|
| 7:0 | N_INT | Integer part of N. Valid range 4 to 255 (7 to 255 for SDM_ORDER = 3). Applied on commit |

#### 7.6.3 FRAC0 (0x02) and FRAC1 (0x03), reset 0x00

| bit | field | description |
|---|---|---|
| 7:0 | N_FRAC[7:0] (FRAC0), N_FRAC[15:8] (FRAC1) | Fractional part of N, N_FRAC / 65536. Writing FRAC1 commits |

#### 7.6.4 ICP (0x05), reset 0x03

| bit | field | description |
|---|---|---|
| 7:3 | - | Reserved, read 0 |
| 2:0 | ICP | Charge-pump current, Icp = 2.5 uA * (ICP + 1). Use 0 for fractional-N and 3 for integer-N (see 8.1) |

#### 7.6.5 GATE (0x06), reset 0x10

| bit | field | description |
|---|---|---|
| 7:5 | - | Reserved, read 0 |
| 4:0 | G | Frequency-counter gate window = 2^G clk cycles. Useful range 9 to 17. G > 17: no window ever ends |

#### 7.6.6 TOL (0x07), reset 0x04

| bit | field | description |
|---|---|---|
| 7:0 | TOL | Lock tolerance: LOCK requires \|FCNT - 256 * N\| <= 4 * TOL. With f_ref = 25 MHz, one unit of TOL is 781 kHz of f_vco |

#### 7.6.7 FCNT0 (0x08) and FCNT1 (0x09), read only

| bit | field | description |
|---|---|---|
| 15:0 | FCNT | Measured frequency, FCNT = 128 * f_vco / f_ref (8.8 fixed point; equals 256 * N in lock). Read both bytes in one transfer |

#### 7.6.8 STATUS (0x0C), read only

| bit | field | description |
|---|---|---|
| 7:6 | - | Reserved, read 0 |
| 5:4 | BAND | VCO band in use |
| 3 | RECOVER | 1 = AUTO_RECOVER is restarting the PLL |
| 2 | I2C_MODE | Copy of CTRL.I2C_MODE |
| 1 | FCNT_VALID | 1 = FCNT holds a valid measurement |
| 0 | LOCK | 1 = frequency within the lock tolerance |

#### 7.6.9 CONFIG2 (0x0D), reset 0x0D

| bit | field | description |
|---|---|---|
| 7:6 | - | Reserved, read 0 |
| 5 | FORCE_DN | 1 = force the charge pump down: Vc goes to VDD and the VCO stops. I2C mode only |
| 4 | FORCE_UP | 1 = force the charge pump up (highest frequency). Both FORCE bits = 1: hold Vc. I2C mode only |
| 3 | AUTOBAND | 1 = search the VCO band automatically |
| 2 | AUTO_RECOVER | 1 = restart the PLL when the VCO runs too fast |
| 1:0 | VCO_BAND | VCO band when AUTOBAND = 0, and starting band of the search. 0 = fastest, 3 = slowest |

#### 7.6.10 ID (0x0F), read only

| bit | field | description |
|---|---|---|
| 7:0 | ID | Always 0xA7 |

#### 7.6.11 CHn_CFG (0x10, 0x12, 0x14, 0x16), reset 0x14 for CH0, 0x00 for CH1 to CH3

| bit | field | description |
|---|---|---|
| 7:5 | - | Reserved, read 0 |
| 4 | EN | 1 = channel enabled. A newly enabled channel starts at the next SYNC |
| 3 | HALF | 1 = delay by half a ckv cycle (one VCO period). With K = 0 this inverts the output |
| 2:0 | K | Divider exponent: f_CHn = f_vco / 2^(K+1) |

#### 7.6.12 CHn_PHASE (0x11, 0x13, 0x15, 0x17), reset 0x00

| bit | field | description |
|---|---|---|
| 7 | - | Reserved, read 0 |
| 6:0 | PHASE | Delay in ckv cycles (two VCO periods each), modulo 2^K |

#### 7.6.13 CLKCTRL (0x18), reset 0x04

| bit | field | description |
|---|---|---|
| 7:3 | - | Reserved, read 0 |
| 2 | MON_EN | 1 = enable the frequency counter and the monitor clocks. 0 = counter, LOCK, AUTOBAND and AUTO_RECOVER stop |
| 1 | MULTI_OUT | 1 = CH1 to CH3 on uo[2] to uo[4]. 0 = FB_MON, CK_MON and REF_MON on these pins |
| 0 | SYNC | Write 1 to restart all channels in phase. Always reads 0 |

## 8 Application and implementation

### 8.1 Frequency planning

1. **Choose f_vco.** It must lie inside one band at the expected temperature (see 6.3). For the full temperature
   range keep f_vco between about 0.4 GHz and 0.7 GHz; at room temperature 0.3 GHz to 1.25 GHz is available.
   If an output frequency below 300 MHz is needed, choose a higher f_vco and divide it with the output channel.
2. **Compute N** = f_vco / (2 * f_ref). Then N_INT = floor(N) and N_FRAC = round((N - N_INT) * 65536). The actual
   frequency is f_vco = 2 * f_ref * (N_INT + N_FRAC / 65536).
3. **Choose the mode.** If N_FRAC = 0, use SDM_ORDER = 0 (integer-N). Otherwise use SDM_ORDER = 3, and try
   DITHER = 1 or CP_OFFSET = 1 if spurs appear.
4. **Choose ICP.** ICP = 3 (10 uA) for integer-N, ICP = 0 (2.5 uA) for fractional-N. These give the lowest jitter
   with the integrated loop filter. The loop bandwidth scales with Icp * Kv / (2N); keep it below f_ref / 10.
5. **Choose the output dividers.** f_CHn = f_vco / 2^(K+1). Keep outputs that leave the chip at or below 50 MHz.
6. **Choose the phases.** Delay in VCO periods = 2 * (PHASE mod 2^K) + HALF.

Example: f_ref = 25 MHz, f_vco = 756.25 MHz. N = 15.125, N_INT = 15 (0x0F), N_FRAC = 8192 (0x2000), fractional
mode with ICP = 0. Four quadrature outputs at 47.27 MHz use K = 3 and PHASE = 0, 2, 4 and 6.

### 8.2 Typical application

```
                 3.3 V
                   │
               ┌───┴───┐  pull-ups, e.g. 2.2 kOhm
               │       │
 ┌────────┐    │       │    ┌──────────────────────────────┐
 │  host  │────┴── SDA ┼───►│ uio[0] SDA       CH0  uo[0]  ├──► clock out, 50 MHz or less
 │ (I2C)  │─────── SCL ┴───►│ uio[1] SCL       LOCK uo[1]  ├──► LED or host
 └────────┘                 │                  CH1..CH3    ├──► uo[2..4]
 ┌────────┐                 │                  uo[2..4]    │
 │ 25 MHz │────────────────►│ clk                          │
 │ clock  │                 │ ui[7:6] A1, A0  ◄── strap low for address 0x30
 └────────┘                 └──────────────────────────────┘
```

On the Tiny Tapeout demo board, the RP2040 can act as the I2C host and as the clock source.

Initialization sequence (I2C), for the example in 8.1:

```
1. write 0x06 = 0x0C        GATE = 12 (164 us window), for faster lock indication
2. write 0x01..0x03 = 0x0F 0x00 0x20     N_INT = 15, N_FRAC = 0x2000 (commits)
3. write 0x05 = 0x00        ICP = 0 (2.5 uA)
4. write 0x00 = 0x0F        PLL_EN | I2C_MODE | SDM_ORDER = 3 (commits)
5. write 0x10..0x17 = 0x13 0x00 0x13 0x02 0x13 0x04 0x13 0x06    CH0..CH3: EN, K = 3, PHASE 0/2/4/6
6. write 0x18 = 0x07        MON_EN | MULTI_OUT | SYNC
7. poll 0x0C until bit 0 (LOCK) = 1
8. read 0x08..0x09          FCNT = 3872 (= 256 * 15.125)
```

### 8.3 Power-up and reset

After reset the device is in pin mode with the PLL enabled. In pin mode, LOCK uses the default gate window of
2^16 clk cycles (2.6 ms at 25 MHz) and rises after two to three windows. In I2C mode, a shorter gate (G = 12)
gives a lock indication within about 0.5 ms.

The loop always starts from the lowest frequency after reset or PLL_EN, because the loop filter is pulled to VDD
while the PLL is disabled.

### 8.4 Board and system recommendations

* Use a clean reference: reference phase noise inside the loop bandwidth is multiplied by 20 log10(2N) at the
  output.
* Route fast outputs as short traces with a series resistor near the chip, and enable only the outputs you need.
  Static outputs add no noise.
* Do not leave FORCE_UP set on unknown silicon; see the caution in 7.3.10.

### 8.5 Reference clock source

Drive `clk` with a crystal oscillator module (XO or TCXO) with a logic-level output. Reference phase noise inside
the loop bandwidth reaches the output raised by 20 log10(f_vco / f_ref), about 30 dB at 800 MHz from 25 MHz, so the
reference usually sets the close-in phase noise. A clock generated by a microcontroller, such as the demo-board
RP2040, is adequate for functional tests but will dominate the jitter.

The device has **no crystal oscillator** and does not support a bare crystal:

| connection | status | reason |
|---|---|---|
| crystal between a digital output and a digital input (gate oscillator) | not workable | The Tiny Tapeout pad buffers and project multiplexer add a delay that is a noticeable part of the crystal period, and a gain and phase that cannot be controlled or simulated. The input cannot be biased at mid-supply. The loop is likely to oscillate at a delay-set frequency or not start, and the slow sine edges on a digital input add jitter and crosstalk |
| crystal on two analog pins with an on-chip Pierce amplifier | not implemented | The series resistance and capacitance of the analog pin path form a low-pass filter inside the oscillator loop (for example 500 Ohm with a 20 pF load capacitor: corner at 16 MHz), which costs loop gain and phase and needs a much larger amplifier current. Analog pins also need the analog tile template, may add shuttle cost, and would move the frequency counter timebase to a new clock domain. The result would not improve on an XO module |
| crystal oscillator module into `clk` | **recommended** | Best phase noise, no chip change |

## 9 Layout

![Tile layout](images/chip.png)

*Figure 3. Layout of the 1x2 tile. The analog macro (bottom left) and the fast digital macro (bottom right) sit
side by side so that the up, dn and ckv connections are short and straight; the control logic fills the top.*

| block | size | content |
|---|---|---|
| analog macro `hackin7_pll_analog` | 124.32 um x 138.32 um | VCO, divide-by-2, charge pump, loop filter, bias, 6.6 pF supply decoupling |
| fast digital macro `hackin7_pll_dig` | 204 um x 185 um | prescaler, pulse-swallow counter, MASH modulator, PFD, output channels |
| control logic | rest of the tile | I2C, registers, frequency counter, lock detect |

## 10 Device and documentation support

* `docs/info.md`: design description for readers new to PLLs, with a glossary
* `analog/xschem`, `analog/spice`: schematics and netlists of the analog macro
* `analog/sim`: ngspice testbenches, post-layout results (`pex_*.txt`) and the loop model
* `src`: Verilog sources; `test`: cocotb testbenches
* `hard/pll_dig`, `analog/layout`: hardening and layout flows for the two macros
