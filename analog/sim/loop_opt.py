#!/usr/bin/env python3
"""Loop-filter search: the values (and Icp) that minimize the integrated jitter (VCO +
MASH-1-1-1) at Kv = 0.9 GHz/V, N_tot = 32, f_ref = 25 MHz, keeping >= 45 deg phase margin
nominally and >= 35 deg over Icp x0.5..2, Kv 0.65..1.3 GHz/V and N_tot 20..40.

The VCO is an assumed white-FM source (L at 1 MHz, scaled to a 1 GHz carrier).  The
modulator noise is the two-sided MASH density (equal to L), x4 because the divider counts
ckv = f_vco / 2.  pll_phase_noise.py has the full budget with the simulated noise sources.
"""
import numpy as np

from loop_model import loop

FREF = 25e6


def jitter(Icp, Kv, N, lf, Lvco1M=-100.0, fvco=1e9, order=3):
    """(bandwidth, phase margin, VCO jitter, modulator jitter), integrated 1 kHz .. f_ref/2."""
    f, G, H, fc, pm = loop(Icp, Kv, N, lf, np.logspace(3, np.log10(FREF / 2), 3000))
    Lvco = 10 ** (Lvco1M / 10) * (1e6 / f) ** 2
    Lsd = 4 * (2 * np.pi) ** 2 / (12 * FREF) * (2 * np.sin(np.pi * f / FREF)) ** (2 * (order - 1))
    k = 1 / (2 * np.pi * fvco)
    return (fc, pm, k * np.sqrt(2 * np.trapezoid(Lvco * np.abs(1 - H) ** 2, f)),
            k * np.sqrt(2 * np.trapezoid(Lsd * np.abs(H) ** 2, f)))


if __name__ == '__main__':
    res = []
    for C1 in (12e-12, 15e-12, 18e-12, 22e-12):
        for R1 in (10e3, 14e3, 18e3, 24e3, 30e3, 40e3):
            for ratio in (10, 16, 24):
                for C3 in (0.5e-12, 1e-12, 2e-12):
                    for R3 in (10e3, 20e3, 40e3, 80e3):
                        for Icp in (2.5e-6, 5e-6, 10e-6):
                            lf = dict(R1=R1, C1=C1, C2=C1 / ratio, R3=R3, C3=C3)
                            fc, pm, jv, js = jitter(Icp, 0.9e9, 32, lf)
                            if pm < 45:
                                continue
                            worst = min(loop(Icp * k, Kv, N, lf)[4] for k in (0.5, 2)
                                        for Kv in (0.65e9, 1.3e9) for N in (20, 40))
                            if worst >= 35:
                                res.append((np.hypot(jv, js), jv, js, fc, pm, worst, lf, Icp))
    res.sort(key=lambda x: x[0])
    for tot, jv, js, fc, pm, worst, lf, Icp in res[:15]:
        print(f"tot={tot * 1e12:.2f}ps vco={jv * 1e12:.2f} sd={js * 1e12:.2f} fc={fc / 1e6:.2f}M "
              f"PM={pm:.1f} worst={worst:.1f} R1={lf['R1'] / 1e3:.0f}k C1={lf['C1'] * 1e12:.0f}p "
              f"C2={lf['C2'] * 1e12:.2f}p R3={lf['R3'] / 1e3:.0f}k C3={lf['C3'] * 1e12:.1f}p Icp={Icp * 1e6:.1f}u")
