#!/usr/bin/env python3
"""TSPC divide-by-2: max/min input frequency over corners.
The clock comes through the real D2S output buffer sizes (inverter 8/4 driven by 3/1.5)."""
import sys, os, json
import numpy as np
sys.path.insert(0, os.path.dirname(__file__))
from spicelib import header, run, crossings
HERE = os.path.dirname(os.path.abspath(__file__))
LIB = os.path.join(HERE, '..', 'spice', 'pll_analog.spice')


def net(f, corner='typical', temp=27, vdd=3.3, cload=30, out='w_div2.dat', ncyc=16):
    T = 1 / f
    tr = min(T / 5, 150e-12)
    return header(corner, temp) + f"""
.include {LIB}
Vdd vdd 0 {vdd}
Vck ck0 0 pulse(0 {vdd} 0.2n {tr} {tr} {T/2-tr} {T})
XI1p c ck0 vdd vdd pfet_03v3 w=3u l=0.28u
XI1n c ck0 0 0 nfet_03v3 w=1.5u l=0.28u
XI2p ck c vdd vdd pfet_03v3 w=8u l=0.28u nf=2
XI2n ck c 0 0 nfet_03v3 w=4u l=0.28u
XD vdd 0 ck out div2
Cl out 0 {cload}f
.control
set wr_singlescale
tran {T/100:.4g} {ncyc*T + 0.2e-9} 0
wrdata {out} v(ck) v(out)
.endc
.end
"""


def check(f, **kw):
    out = f"w_div2_{os.getpid()}.dat"
    run(net(f, out=out, **kw))
    d = np.loadtxt(out); os.unlink(out)
    t, ck, o = d[:, 0], d[:, 1], d[:, 2]
    vdd = kw.get('vdd', 3.3)
    sl = t > t[-1] / 2
    co = crossings(t[sl], o[sl], vdd / 2)
    cc = crossings(t[sl], ck[sl], vdd / 2)
    if len(co) < 3:
        return False, 0, 0
    ratio = len(cc) / max(1, len(co))
    duty = (o[sl] > vdd / 2).mean()
    swing = o[sl].max() - o[sl].min()
    return abs(ratio - 2) < 0.15 and swing > 0.9 * vdd, ratio, duty


if __name__ == '__main__':
    corners = json.loads(sys.argv[1]) if len(sys.argv) > 1 else [["typical", 27, 3.3], ["ss", 125, 3.0], ["ff", -40, 3.6]]
    freqs = json.loads(sys.argv[2]) if len(sys.argv) > 2 else [0.1e9, 0.5e9, 1.0e9, 1.5e9, 2.0e9, 2.5e9, 3.0e9]
    for corner, temp, vdd in corners:
        for f in freqs:
            ok, ratio, duty = check(f, corner=corner, temp=temp, vdd=vdd)
            print(f"{corner:7s} {temp:4d}C {vdd:.1f}V f_in={f/1e9:4.2f} GHz  {'OK ' if ok else 'BAD'} ratio={ratio:.2f} duty={duty:.2f}", flush=True)
