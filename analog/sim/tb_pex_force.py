#!/usr/bin/env python3
"""Post-layout 'FORCE_UP' test: charge pump held up at maximum current, so the control
voltage sits at the loop-filter clamp and the VCO runs at its real maximum for the band.
This is what the FORCE_UP register bit measures on silicon (counter / CK_MON).
usage: tb_pex_force.py [corners-json] [bands-json]"""
import sys, os, json
from multiprocessing import Pool
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from spicelib import crossings, rate
import tb_pex_vco as P

# UP held on at the maximum charge-pump current; vcv renamed so it can be probed
FORCE_UP = dict(up="vdd", icp0="vdd", icp1="vdd", icp2="vdd", vcv="vcf")


def measure(args):
    band, corner, temp, vdd = args
    t, d = P.simulate(P.net(band, corner, temp, vdd, tstop=40e-9, conn=FORCE_UP,
                            probes=('ckf', 'ckv', 'vcf')))
    if t is None:
        return args, None, None, d
    cf = crossings(t, d[:, 0], vdd / 2)
    return args, rate(cf) if len(cf) > 3 else None, d[:, 2].mean(), ""


if __name__ == '__main__':
    corners = json.loads(sys.argv[1]) if len(sys.argv) > 1 else [["typical", 27, 3.3]]
    bands = json.loads(sys.argv[2]) if len(sys.argv) > 2 else [0, 1, 2, 3]
    P.make_ports()
    jobs = [(b, c, t, v) for c, t, v in corners for b in bands]
    with Pool(P.NPROC) as p:
        for (band, corner, temp, vdd), f, vc, err in p.imap(measure, jobs):
            fs = f"{f/1e6:7.1f} MHz" if f else "no oscillation"
            vs = f"{vc:.3f} V (VDD-vc {vdd-vc:.2f})" if vc is not None else err
            print(f"{corner:7s} {temp:4d}C {vdd:.1f}V band={band}  FORCE_UP: f_vco={fs}  vcv={vs}", flush=True)
