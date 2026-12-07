#!/usr/bin/env python3
"""Linear (small-signal) model of the PLL loop.

The charge pump drives node vcp: R1 + C1 and C2 to VDD, then R3 into vcv with C3 to VDD
(C3 includes the ~0.25 pF of VCO gates on vcv).  Z(s) is the transimpedance from the
charge-pump current to Vc = vcv, and the open-loop gain is

    G(s) = Icp Kv Z(s) / (s N_tot)        Kv in Hz/V, N_tot = f_vco / f_ref

usage: loop_model.py      (prints bandwidth and phase margin over ICP, Kv and N_tot)
"""
import numpy as np

LF = dict(R1=40e3, C1=22e-12, C2=2.2e-12, R3=20e3, C3=0.45e-12)


def _branches(s, R1, C1, C2, R3, C3):
    z1 = R1 + 1 / (s * C1)          # R1 + C1 branch
    zc2 = 1 / (s * C2)
    zl = R3 + 1 / (s * C3)          # R3 + C3 branch
    zc3 = 1 / (s * C3)
    return z1, zc2, zl, zc3


def Z(s, R1, C1, C2, R3, C3):
    """Transimpedance from the charge-pump current to vcv (V/A)."""
    z1, zc2, zl, zc3 = _branches(s, R1, C1, C2, R3, C3)
    return zc3 / zl / (1 / z1 + 1 / zc2 + 1 / zl)


def filter_noise(s, R1, C1, C2, R3, C3):
    """(R, transfer) for the thermal-noise voltage of R1 and R3 to vcv (open loop)."""
    z1, zc2, zl, zc3 = _branches(s, R1, C1, C2, R3, C3)
    rest1 = 1 / (1 / zc2 + 1 / zl)               # what R1's branch sees at vcp
    zp = 1 / (1 / z1 + 1 / zc2)                  # what R3 sees at vcp
    return [(R1, rest1 / (rest1 + z1) * zc3 / zl), (R3, zc3 / (zp + R3 + zc3))]


def loop(Icp, Kv, N, lf=LF, f=np.logspace(3, 9, 6000)):
    """Open-loop gain G, closed-loop H = G / (1 + G), bandwidth (|G| = 1) and phase margin."""
    s = 2j * np.pi * f
    G = Icp * Kv / N * Z(s, **lf) / s
    ph = np.degrees(np.unwrap(np.angle(G)))
    ph -= 360 * np.round((ph[0] + 180) / 360)   # two integrators: -180 deg at low f
    i = np.argmax(np.abs(G) < 1)
    return f, G, G / (1 + G), f[i], 180 + ph[i]


if __name__ == '__main__':
    for Kv in (0.45e9, 0.8e9, 1.25e9):
        for N in (24, 32, 48):
            for code in (0, 3, 7):
                f, G, H, fc, pm = loop(2.5e-6 * (code + 1), Kv, N)
                print(f"Kv={Kv / 1e9:.2f} GHz/V N_tot={N:2d} ICP={code} fc={fc / 1e6:5.2f} MHz "
                      f"PM={pm:5.1f} deg peaking={20 * np.log10(np.abs(H).max()):4.2f} dB")
