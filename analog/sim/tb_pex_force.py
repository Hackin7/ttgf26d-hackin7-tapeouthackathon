#!/usr/bin/env python3
"""Post-layout 'FORCE_UP' test: charge pump held up at maximum current, so the control
voltage sits at the loop-filter clamp and the VCO runs at its real maximum for the band.
This is what the FORCE_UP register bit measures on silicon (counter / CK_MON).
usage: tb_pex_force.py [corners-json] [bands-json]"""
import sys, os, json
import numpy as np
from multiprocessing import Pool
sys.path.insert(0, os.path.dirname(__file__))
from spicelib import header, run, crossings
import tb_pex_vco as P


def net(band, corner='typical', temp=27, vdd=3.3, out='w.dat', tstop=40e-9):
    b0, b1 = band & 1, (band >> 1) & 1
    conn = dict(P.CONN, up="vdd", icp0="vdd", icp1="vdd", icp2="vdd", vcv="vcf")
    return header(corner, temp) + f"""
.include {P.PEXP}
Vdd vdd 0 {vdd}
XA {" ".join(conn[p] for p in P.PORTS)} pll_analog
Vb0 band0 0 {b0 * vdd}
Vb1 band1 0 {b1 * vdd}
Ven en 0 {vdd}
Vdn dn 0 0
Vco cpo 0 0
Cl ckv 0 30f
.option method=gear reltol=1e-3
.control
set wr_singlescale
tran 5p {tstop} 0 20p
wrdata {out} v(ckf) v(ckv) v(vcf)
.endc
.end
"""


def measure(args):
    band, corner, temp, vdd = args
    if not P.PORTS:
        P.make_ports()
    out = f"w_force_{os.getpid()}_{band}.dat"
    _, log = run(net(band, corner, temp, vdd, out))
    try:
        d = np.loadtxt(out)
    except Exception:
        return args, None, None, log[-400:]
    os.unlink(out)
    t, ckf, vcf = d[:, 0], d[:, 1], d[:, 3]
    sl = t > t[-1] * 0.4
    cf = crossings(t[sl], ckf[sl], vdd / 2)
    f = (len(cf) - 1) / (cf[-1] - cf[0]) if len(cf) > 3 else None
    return args, f, vcf[sl].mean(), ""


if __name__ == '__main__':
    corners = json.loads(sys.argv[1]) if len(sys.argv) > 1 else [["typical", 27, 3.3]]
    bands = json.loads(sys.argv[2]) if len(sys.argv) > 2 else [0, 1, 2, 3]
    P.make_ports()
    jobs = [(b, c, t, v) for c, t, v in corners for b in bands]
    with Pool(int(os.environ.get("NPROC", "2"))) as p:
        for (band, corner, temp, vdd), f, vc, err in p.imap(measure, jobs):
            fs = f"{f/1e6:7.1f} MHz" if f else "no oscillation"
            vs = f"{vc:.3f} V (VDD-vc {vdd-vc:.2f})" if vc is not None else err
            print(f"{corner:7s} {temp:4d}C {vdd:.1f}V band={band}  FORCE_UP: f_vco={fs}  vcv={vs}", flush=True)
