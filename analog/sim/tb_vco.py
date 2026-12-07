#!/usr/bin/env python3
"""VCO + D2S tuning curve per band (open loop, vc forced)."""
import sys, json, os
import numpy as np
sys.path.insert(0, os.path.dirname(__file__))
from spicelib import header, run, freq
HERE = os.path.dirname(os.path.abspath(__file__))
LIB = os.environ.get('LIB', os.path.join(HERE, '..', 'spice', 'pll_analog.spice'))

def net(vc, band, corner='typical', temp=27, vdd=3.3, tstop=40, cload=40):
    b0, b1 = band & 1, (band >> 1) & 1
    return header(corner, temp) + f"""
.include {LIB}
Vdd vdd 0 {vdd}
Vc vc 0 {vdd - vc}
Vb0 b0 0 {b0*vdd}
Vb1 b1 0 {b1*vdd}
Venb enb 0 0
XV vdd 0 vc b0 b1 enb p0 n0 vbn vco
XD vdd 0 p0 n0 vc enb ckv d2s
Cl ckv 0 {cload}f
.ic v(XV.p1)={vdd} v(XV.n1)={vdd-1}
.control
set wr_singlescale
tran 5p {tstop}n 0
wrdata w_vco.dat v(ckv) i(Vdd) v(p0) v(n0)
.endc
.end
"""

def measure(vsg, band, **kw):
    v, out = run(net(vsg, band, **kw))
    d = np.loadtxt('w_vco.dat'); t = d[:, 0]; ck = d[:, 1]; i = d[:, 2]
    n = len(t); sl = slice(n // 2, n)
    vdd = kw.get('vdd', 3.3)
    f = freq(t, ck, vdd / 2)
    if f is None:
        return None, None, None
    hi = (ck[sl] > vdd / 2).mean()
    return f, -i[sl].mean(), hi

if __name__ == '__main__':
    kw = json.loads(sys.argv[1]) if len(sys.argv) > 1 else {}
    bands = json.loads(sys.argv[2]) if len(sys.argv) > 2 else [0, 1, 2, 3]
    vsgs = json.loads(sys.argv[3]) if len(sys.argv) > 3 else [1.0, 1.3, 1.6, 1.9, 2.2]
    for band in bands:
        for vsg in vsgs:
            f, i, duty = measure(vsg, band, **kw)
            if f: print(f"band={band} VDD-vc={vsg:.2f} f={f/1e6:7.1f} MHz I={i*1e3:.2f} mA duty={duty:.2f}", flush=True)
            else: print(f"band={band} VDD-vc={vsg:.2f} no oscillation", flush=True)
