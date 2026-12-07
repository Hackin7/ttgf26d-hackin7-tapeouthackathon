#!/usr/bin/env python3
"""Charge pump DC: sink (UP) and source (DN) currents vs vcp for each icp code."""
import sys, os, json
sys.path.insert(0, os.path.dirname(__file__))
from spicelib import header, run
HERE = os.path.dirname(os.path.abspath(__file__))
LIB = os.path.join(HERE, '..', 'spice', 'pll_analog.spice')
def net(icp, up, dn, off=0, corner='typical', temp=27, vdd=3.3):
    b = [(icp >> k) & 1 for k in range(3)]
    return header(corner, temp) + f"""
.include {LIB}
Vdd vdd 0 {vdd}
Ven en 0 {vdd}
Venb enb 0 0
Vi0 i0 0 {b[0]*vdd}
Vi1 i1 0 {b[1]*vdd}
Vi2 i2 0 {b[2]*vdd}
Vup up 0 {up*vdd}
Vdn dn 0 {dn*vdd}
Voff off 0 {off*vdd}
XB vdd 0 en enb i0 i1 i2 vbncp vbpcp vclg cp_bias
XC vdd 0 up dn vbncp vbpcp off vcp cp
Vcp vcp 0 1.5
.control
dc Vcp 0.6 2.8 0.2
wrdata w_cp.dat i(Vcp)
.endc
.end
"""
import numpy as np
if __name__ == '__main__':
    kw = json.loads(sys.argv[1]) if len(sys.argv) > 1 else {}
    vs = np.arange(0.6, 2.81, 0.2)
    for icp in [0, 3, 7]:
        run(net(icp, 1, 0, **kw)); up = np.loadtxt('w_cp.dat')[:, 1]
        run(net(icp, 0, 1, **kw)); dn = np.loadtxt('w_cp.dat')[:, 1]
        run(net(icp, 0, 0, off=1, **kw)); of = np.loadtxt('w_cp.dat')[:, 1]
        print(f"icp={icp}")
        for v, a, b, c in zip(vs, up, dn, of):
            # i(Vcp) positive = current flowing into the source's + terminal from the circuit
            print(f"  vcp={v:.1f}  UP(sink)={a*1e6:7.2f}uA  DN(source)={-b*1e6:7.2f}uA  mismatch={(a+b)/max(abs(a),1e-12)*100:6.1f}%  offset={c*1e6:6.2f}uA")
