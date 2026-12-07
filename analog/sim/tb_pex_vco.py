#!/usr/bin/env python3
"""Post-layout VCO tuning curves: the Magic-extracted pll_analog (with parasitic C) with the
control voltage vcv forced from outside.  Reports f_vco (from the full-rate D2S output ckf)
and checks that ckv = f_vco/2.
usage: tb_pex_vco.py [corners-json] [bands-json] [vsg-json]"""
import sys, os, json, re
import numpy as np
from multiprocessing import Pool
sys.path.insert(0, os.path.dirname(__file__))
from spicelib import header, run, crossings
HERE = os.path.dirname(os.path.abspath(__file__))
PEX = os.path.join(HERE, '..', 'layout', 'build', 'pex', 'hackin7_pll_analog_pex.spice')
PEXP = os.path.join(HERE, 'pll_analog_pex_ports.spice')


PORTS = []
CONN = dict(band0="band0", band1="band1", ckv="ckv", cp_offset="cpo", dn="dn", icp0="i0", icp1="i1",
            icp2="i2", pll_en="en", up="up", vss="0", vdd="vdd", vcv="vc", ckf="ckf")


def make_ports():
    """expose the internal vcv and ckf nets as extra subckt ports"""
    s = open(PEX).read()
    m = re.search(r'^\.subckt \S+ (.*)$', s, flags=re.M)
    PORTS[:] = m.group(1).split()
    # Magic's ext2spice sometimes leaves the vdd port off the subckt line although the
    # net is extracted correctly (LVS matches it by name); expose it explicitly.
    PORTS[:] = PORTS + [p for p in ("vdd", "vss") if p not in PORTS] + ["vcv", "ckf"]
    s = s[:m.start()] + ".subckt pll_analog " + " ".join(PORTS) + s[m.end():]
    open(PEXP, 'w').write(s)


RAMP = os.environ.get("RAMP", "0") == "1"


def vc_src(vsg, vdd):
    """forced control voltage; RAMP=1 starts the ring at Vsg = 1.6 V and ramps to the target
    within 8 ns (as the loop does), instead of starting from the DC point at the target."""
    if RAMP:
        return f"PWL(0 {vdd - 1.6} 2n {vdd - 1.6} 8n {vdd - vsg})"
    return f"{vdd - vsg}"


def net(vsg, band, corner='typical', temp=27, vdd=3.3, out='w.dat', tstop=30e-9):
    b0, b1 = band & 1, (band >> 1) & 1
    return header(corner, temp) + f"""
.include {PEXP}
Vdd vdd 0 {vdd}
Vc vc 0 {vc_src(vsg, vdd)}
XA {" ".join(CONN[p] for p in PORTS)} pll_analog
Vb0 band0 0 {b0 * vdd}
Vb1 band1 0 {b1 * vdd}
Ven en 0 {vdd}
Vup up 0 0
Vdn dn 0 0
Vi0 i0 0 0
Vi1 i1 0 0
Vi2 i2 0 0
Vco cpo 0 0
Cl ckv 0 30f
.option method=gear reltol=1e-3
.control
set wr_singlescale
tran 5p {tstop} 0 20p
wrdata {out} v(ckf) v(ckv)
.endc
.end
"""


def measure(args):
    vsg, band, corner, temp, vdd = args
    if not PORTS:
        make_ports()
    out = f"w_pexvco_{os.getpid()}_{band}_{vsg:.2f}.dat"
    _, log = run(net(vsg, band, corner, temp, vdd, out))
    try:
        d = np.loadtxt(out)
    except Exception:
        return args, None, None, log[-500:]
    os.unlink(out)
    t, ckf, ckv = d[:, 0], d[:, 1], d[:, 2]
    sl = t > t[-1] * 0.4
    cf = crossings(t[sl], ckf[sl], vdd / 2)
    cv = crossings(t[sl], ckv[sl], vdd / 2)
    if len(cf) < 4 or len(cv) < 3:
        return args, None, None, ""
    f = (len(cf) - 1) / (cf[-1] - cf[0])
    fv = (len(cv) - 1) / (cv[-1] - cv[0])
    return args, f, fv, ""


if __name__ == '__main__':
    corners = json.loads(sys.argv[1]) if len(sys.argv) > 1 else [["typical", 27, 3.3]]
    bands = json.loads(sys.argv[2]) if len(sys.argv) > 2 else [0, 1, 2, 3]
    vsgs = json.loads(sys.argv[3]) if len(sys.argv) > 3 else [1.0, 1.3, 1.6, 1.9, 2.2, 2.5]
    make_ports()
    jobs = [(v, b, c, t, vd) for c, t, vd in corners for b in bands for v in vsgs]
    with Pool(int(os.environ.get("NPROC", "3"))) as p:
        for (vsg, band, corner, temp, vdd), f, fv, err in p.imap(measure, jobs):
            if f:
                print(f"{corner:7s} {temp:4d}C {vdd:.1f}V band={band} VDD-vc={vsg:.2f}  f_vco={f/1e6:7.1f} MHz  "
                      f"ckv={fv/1e6:6.1f} MHz (x2 {2*fv/f:.3f})", flush=True)
            else:
                print(f"{corner:7s} {temp:4d}C {vdd:.1f}V band={band} VDD-vc={vsg:.2f}  no oscillation {err}", flush=True)
