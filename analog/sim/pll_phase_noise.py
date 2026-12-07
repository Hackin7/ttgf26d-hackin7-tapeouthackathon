#!/usr/bin/env python3
"""Closed-loop phase-noise budget of the PLL and the datasheet phase-noise figure.

Operating point: f_ref = 25 MHz, f_vco = 800 MHz (N_tot = f_vco / f_ref = 32; the divider
counts ckv = f_vco / 2, so N = 16), band 1, typical corner.  Every contributor is referred
to the VCO output and shaped by the linear loop model (loop_model.py):

  VCO           simulated: transient noise of the schematic VCO (tb_vco_pn.py -> pn_vco.txt),
                white FM, high-passed by the loop: 1 / |1 + G|^2
  loop filter   4kTR of R1 and R3, through the filter network to Vc, then Kv / f
  charge pump   simulated: ngspice .noise of the charge pump and its bias with both switches
                on, times the fraction of each reference period the pump conducts
  modulator     MASH-m quantization (fractional-N only), low-passed by the loop
  reference     an assumed 25 MHz crystal oscillator (XO), times N_tot^2, low-passed

G = Icp Kv Z(s) / (s N_tot) is the open-loop gain and H = G / (1 + G).  Noise powers add
(the sources are uncorrelated).  L(f) is the single-sideband phase noise in dBc/Hz; the rms
jitter integrates 2 L(f) from 12 kHz to 20 MHz, the band commercial clock data sheets use.
Not modelled: flicker noise in the VCO (the close-in VCO noise is optimistic), the D2S,
divide-by-2 and digital divider noise, the reference input path of the Tiny Tapeout chip,
supply noise and reference spurs.
usage: pll_phase_noise.py            (prints the jitter table and writes the figure)
"""
import os
import re
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from loop_model import LF, filter_noise, loop
from spicelib import header, run, bits

HERE = os.path.dirname(os.path.abspath(__file__))
LIB = os.path.join(HERE, '..', 'spice', 'pll_analog.spice')
OUT = os.path.join(HERE, '..', '..', 'docs', 'images', 'phase_noise.png')
KT = 1.380649e-23 * 300.15
FREF, NTOT, FVCO = 25e6, 32, 800e6
VSG, BAND = 1.75, 1                 # operating point of the VCO noise run (797 MHz)
KV = 0.87e9                         # Hz/V, schematic band 1 at VSG (tb_vco.py: 743.6 / 830.8 MHz at 1.70 / 1.80 V)
T_RESET = 0.42e-9                   # PFD reset pulse: UP and DN both on (closed-loop transient)
MASH = 3                            # modulator order in fractional mode
JIT_BAND = (12e3, 20e6)
F = np.logspace(3, 8, 2001)         # 1 kHz .. 100 MHz offset


def vco_noise():
    """White-FM coefficient c (s^2/s) from pn_vco.txt: (c(a) - c(0)) / a^2, averaged over a."""
    runs = {}
    for line in open(os.path.join(HERE, 'pn_vco.txt')):
        m = re.search(rf'band={BAND} VDD-vc={VSG:.2f} noise=(\S+) f_vco=\s*(\S+) MHz.* c=(\S+) s', line)
        if m:
            runs[float(m[1])] = (float(m[2]) * 1e6, float(m[3]))
    f0, floor = runs.pop(0.0)
    cs = {a: (c - floor) / a ** 2 for a, (_, c) in runs.items()}
    return f0, np.mean(list(cs.values())), cs, floor


def cp_noise(code):
    """One-sided output-current noise density (A^2/Hz) of the charge pump with UP and DN on,
    Vcp held at VDD - VSG, from an ngspice .noise analysis (includes flicker and the bias)."""
    sub = open(LIB).read()
    cells = ''.join(re.search(rf'^\.subckt {c} .*?^\.ends {c}\n', sub, re.M | re.S)[0]
                    for c in ('cp_bias', 'cp'))
    f, v = run(header() + cells + f"""
Vdd vdd 0 3.3
Ven en 0 3.3
Venb enb 0 0
{bits(["i0", "i1", "i2"], code, 3.3)}Vup up 0 3.3
Vdn dn 0 3.3
Voff off 0 0
XB vdd 0 en enb i0 i1 i2 vbncp vbpcp vclg cp_bias
XC vdd 0 up dn vbncp vbpcp off vcp cp
Vm vcp vm 0
Vfix vm 0 dc {3.3 - VSG} ac 1
Hs out 0 Vm 1
.control
noise v(out) Vfix dec 20 100 1e9
setplot noise1
set wr_singlescale
wrdata w.dat onoise_spectrum
.endc
.end
""", timeout=600, data='w.dat')[0].T
    return np.interp(np.log(F), np.log(f), v ** 2)


def xo(f):
    """Assumed 25 MHz XO: -135 dBc/Hz at 1 kHz, -150 at 10 kHz, -157 dBc/Hz floor."""
    pts = np.array([[1e2, -110], [1e3, -135], [1e4, -150], [1e5, -155], [1e6, -157], [1e9, -157]])
    return 10 ** (np.interp(np.log10(f), np.log10(pts[:, 0]), pts[:, 1]) / 10)


def budget(code, frac, c_vco, s_cp):
    """Each contributor's L(f) at the VCO output (linear, per Hz) and the loop figures."""
    icp = 2.5e-6 * (code + 1)
    s = 2j * np.pi * F
    _, G, H, fc, pm = loop(icp, KV, NTOT, LF, F)
    E = 1 / (1 + G)
    vc = (KV / F) ** 2 * np.abs(E) ** 2                      # Vc noise (V^2/Hz) -> phase
    # charge pump: conducts during the reset pulse; in fractional mode also for the
    # modulator's phase error (mean |e| ~ 0.56 ckv periods for MASH-3), one source at a time
    duty = T_RESET * FREF + (0.5 * 0.56 * 2 / FVCO * FREF if frac else 0)
    L = {
        'VCO': FVCO ** 2 * c_vco / F ** 2 * np.abs(E) ** 2,
        'loop filter': 0.5 * sum(4 * KT * r * np.abs(h) ** 2 for r, h in filter_noise(s, **LF)) * vc,
        'charge pump': 0.5 * duty * s_cp * (2 * np.pi / icp) ** 2 * NTOT ** 2 * np.abs(H) ** 2,
        'reference': xo(F) * NTOT ** 2 * np.abs(H) ** 2,
    }
    if frac:
        # MASH-m: two-sided density = L; x4 because the divider counts ckv = f_vco / 2
        L['modulator'] = (4 * (2 * np.pi) ** 2 / (12 * FREF) *
                          (2 * np.sin(np.pi * F / FREF)) ** (2 * (MASH - 1)) * np.abs(H) ** 2)
    return L, fc, pm


def jitter(L):
    m = (F >= JIT_BAND[0]) & (F <= JIT_BAND[1])
    return np.sqrt(2 * np.trapezoid(L[m], F[m])) / (2 * np.pi * FVCO)


def plot(cases, c_vco):
    import matplotlib
    matplotlib.use('Agg')
    import matplotlib.pyplot as plt
    COL = {'VCO': '#257de0', 'loop filter': '#f47230', 'charge pump + reference': '#00b894',
           'modulator': '#f2a600'}
    INK, INK2, GRID = '#191919', '#666666', '#e6e6e6'
    fig, axs = plt.subplots(1, 2, figsize=(10, 4.4), dpi=150, sharey=True)
    for ax, (title, L, fc, pm, tj) in zip(axs, cases):
        parts = {'VCO': L['VCO'], 'loop filter': L['loop filter'],
                 'charge pump + reference': L['charge pump'] + L['reference']}
        if 'modulator' in L:
            parts['modulator'] = L['modulator']
        ax.semilogx(F, 10 * np.log10(FVCO ** 2 * c_vco / F ** 2), color='#bbbbbb', lw=1.2, ls='--',
                    label='free-running VCO')
        for k, v in parts.items():
            ax.semilogx(F, 10 * np.log10(v), color=COL[k], lw=1.6, label=k)
        ax.semilogx(F, 10 * np.log10(sum(L.values())), color=INK, lw=2.4, label='total')
        ax.axvspan(*JIT_BAND, color='#f6f6f6', zorder=0, lw=0)
        ax.set_title(f'{title}\nloop bandwidth {fc / 1e6:.2f} MHz, PM {pm:.0f} deg, '
                     f'jitter {tj * 1e12:.2f} ps rms', color=INK, fontsize=9.5, loc='left')
        ax.set_xlim(F[0], F[-1])
        ax.set_ylim(-170, -60)
        ax.set_xlabel('offset frequency (Hz)', color=INK)
        ax.grid(True, which='major', color=GRID, lw=0.8)
        ax.set_axisbelow(True)
        for sp in ('top', 'right'):
            ax.spines[sp].set_visible(False)
        for sp in ('left', 'bottom'):
            ax.spines[sp].set_color('#bbbbbb')
        ax.tick_params(colors=INK2)
    axs[0].set_ylabel('L(f)  (dBc/Hz) at f_vco = 800 MHz', color=INK)
    axs[1].text(1.4e4, -166, 'jitter integration band\n12 kHz - 20 MHz', color=INK2, fontsize=7.5)
    h, lab = axs[1].get_legend_handles_labels()
    fig.legend(h, lab, loc='lower center', ncol=6, frameon=False, fontsize=8.5, labelcolor=INK2)
    fig.tight_layout(rect=(0, 0.07, 1, 1))
    fig.savefig(OUT)
    try:   # palette PNG keeps the datasheet images within the 1 MB budget
        from PIL import Image
        Image.open(OUT).convert('RGB').quantize(64, dither=Image.Dither.NONE).save(OUT, optimize=True)
    except ImportError:
        pass
    print('wrote', os.path.normpath(OUT), os.path.getsize(OUT), 'bytes')


if __name__ == '__main__':
    f0, c_vco, cs, floor = vco_noise()
    print(f'VCO: f0 = {f0 / 1e6:.1f} MHz, c = {c_vco:.3e} s (noise scale -> c: '
          + ', '.join(f'{a:g}: {c:.3e}' for a, c in cs.items()) + f'; numerical floor {floor:.1e})')
    print(f'  free-running L(1 MHz) = {10 * np.log10(FVCO ** 2 * c_vco / 1e12):.1f} dBc/Hz at 800 MHz')
    rows, best = [], {}
    for code in range(8):
        s_cp = cp_noise(code)
        for frac in (False, True):
            L, fc, pm = budget(code, frac, c_vco, s_cp)
            tj = jitter(sum(L.values()))
            parts = '  '.join(f'{k} {jitter(v) * 1e12:5.2f}' for k, v in L.items())
            rows.append(f'ICP={code} {"frac" if frac else "int "} fc={fc / 1e6:5.2f} MHz PM={pm:4.1f}  '
                        f'total {tj * 1e12:5.2f} ps  ({parts})')
            if frac not in best or tj < best[frac][4]:
                best[frac] = (code, L, fc, pm, tj)
    print('\n'.join(rows))
    cases = [(f'integer-N, ICP = {best[False][0]}', *best[False][1:]),
             (f'fractional-N (MASH-{MASH}), ICP = {best[True][0]}', *best[True][1:])]
    plot(cases, c_vco)
