#!/usr/bin/env python3
"""
Generate xschem schematics (.sch) and symbols (.sym) for the PLL analog macro
from pll_design.py.  Devices use the GF180MCU PDK xschem symbols; every
device terminal gets a short wire stub and a net label, ports use
ipin/opin/iopin.  The schematics are then netlisted by xschem itself
(see Makefile target `xschem-netlist`), and that netlist is what LVS uses.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
from pll_design import SUBCKTS, ORDER, NF, PF, RH  # noqa: E402

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "xschem")
HDR = "v {xschem version=3.4.4 file_version=1.2}\n"

# terminal positions (relative to symbol origin) and stub direction
PINS = {
    NF: {"d": (20, -30, 0, -1), "g": (-20, 0, -1, 0), "s": (20, 30, 0, 1), "b": (20, 0, 1, 0)},
    PF: {"s": (20, -30, 0, -1), "g": (-20, 0, -1, 0), "d": (20, 30, 0, 1), "b": (20, 0, 1, 0)},
    # symbol pin order is M,P,B: put our "p" terminal on the symbol M pin so netlists match exactly
    RH: {"p": (0, 30, 0, 1), "m": (0, -30, 0, -1), "b": (-20, 0, -1, 0)},
}
SYM = {NF: "symbols/nfet_03v3.sym", PF: "symbols/pfet_03v3.sym", RH: "symbols/ppolyf_u_1k.sym"}
INPUTS = {"inp", "inn", "up", "dn", "pll_en", "icp0", "icp1", "icp2", "cp_offset", "band0", "band1",
          "b0", "b1", "en", "enb", "vbn", "vc", "vbncp", "vbpcp", "cpoff", "vclg"}
OUTPUTS = {"outp", "outn", "out", "ckv", "p0", "n0", "vcp", "vcv"}
STUB = 20
_LAB = [0]


def _next():
    _LAB[0] += 1
    return _LAB[0]


def label(x, y, net, dx, dy):
    """wire stub from (x,y) in direction (dx,dy) + lab_pin at the end."""
    x2, y2 = x + dx * STUB, y + dy * STUB
    s = f"N {x} {y} {x2} {y2} {{lab={net}}}\n"
    # lab_pin text extends to the right for rot=0 flip=0; flip for left-going stubs
    if dx < 0:
        rot, flip = 0, 0
    elif dx > 0:
        rot, flip = 0, 1
    elif dy < 0:
        rot, flip = 3, 0
    else:
        rot, flip = 1, 0
    s += f"C {{devices/lab_pin.sym}} {x2} {y2} {rot} {flip} {{name=l{_next()} sig_type=std_logic lab={net}}}\n"
    return s


def dev_attrs(name, model, prm):
    if model in (NF, PF):
        w, l, nf, m = prm["w"], prm["l"], prm.get("nf", 1), prm.get("m", 1)
        wf = w / nf
        ad = int((nf + 1) / 2) * wf * 0.18
        as_ = int((nf + 2) / 2) * wf * 0.18
        pd = 2 * int((nf + 1) / 2) * (wf + 0.18)
        ps = 2 * int((nf + 2) / 2) * (wf + 0.18)
        return (f"name={name} L={l:g}u W={w:g}u nf={nf} m={m} model={model} spiceprefix=X "
                f"ad={ad:.4g}p as={as_:.4g}p pd={pd:.4g}u ps={ps:.4g}u nrd=0 nrs=0 sa=0 sb=0 sd=0")
    return f"name={name} W={prm['w']:g}u L={prm['l']:g}u model={model} spiceprefix=X m=1"


def port_kind(pname):
    if pname in ("vdd", "vss"):
        return "devices/iopin.sym"
    if pname in OUTPUTS:
        return "devices/opin.sym"
    return "devices/ipin.sym"


def sym_geometry(ports):
    left = [p for p in ports if port_kind(p) != "devices/opin.sym"]
    right = [p for p in ports if port_kind(p) == "devices/opin.sym"]
    h = max(len(left), len(right)) * 20 + 20
    pos = {}
    for i, p in enumerate(left):
        pos[p] = (-120, -h / 2 + 20 + i * 20, -1, 0)
    for i, p in enumerate(right):
        pos[p] = (120, -h / 2 + 20 + i * 20, 1, 0)
    return pos, h


def write_sym(name, ports):
    pos, h = sym_geometry(ports)
    s = HDR + "G {}\nK {type=subcircuit\nformat=\"@name @pinlist @symname\"\ntemplate=\"name=x1\"\n}\nV {}\nS {}\nE {}\n"
    s += f"L 4 -100 {-h/2} 100 {-h/2} {{}}\nL 4 -100 {h/2} 100 {h/2} {{}}\nL 4 -100 {-h/2} -100 {h/2} {{}}\nL 4 100 {-h/2} 100 {h/2} {{}}\n"
    for p in ports:  # order of B lines == @pinlist order == .subckt port order
        x, y, dx, _ = pos[p]
        d = {"devices/iopin.sym": "inout", "devices/ipin.sym": "in", "devices/opin.sym": "out"}[port_kind(p)]
        s += f"B 5 {x-2.5} {y-2.5} {x+2.5} {y+2.5} {{name={p} dir={d}}}\n"
        s += f"L 7 {x} {y} {x - dx*20} {y} {{}}\n"
        if dx < 0:
            s += f"T {{{p}}} -95 {y-6} 0 0 0.2 0.2 {{}}\n"
        else:
            s += f"T {{{p}}} 95 {y-6} 0 1 0.2 0.2 {{}}\n"
    s += f"T {{@symname}} -60 {-h/2-30} 0 0 0.3 0.3 {{}}\nT {{@name}} -60 {h/2+5} 0 0 0.25 0.25 {{}}\n"
    with open(os.path.join(OUT, name + ".sym"), "w") as f:
        f.write(s)


def write_sch(name, sc):
    s = HDR + "G {}\nK {}\nV {}\nS {}\nE {}\n"
    s += f"T {{{name} -- generated from analog/scripts/pll_design.py}} -100 -260 0 0 0.6 0.6 {{}}\n"
    # ports
    for i, pname in enumerate(sc["ports"]):
        x, y = -300, -160 + i * 30
        s += f"C {{{port_kind(pname)}}} {x} {y} 0 {1 if port_kind(pname) == 'devices/opin.sym' else 0} {{name=p{i} lab={pname}}}\n"
    # devices in a grid
    ncol = 8 if len(sc["devices"]) > 16 else 6
    for k, (dname, model, pins, prm) in enumerate(sc["devices"]):
        cx = 0 + (k % ncol) * 200
        cy = -160 + (k // ncol) * 180
        rot = 0
        s += f"C {{{SYM[model]}}} {cx} {cy} {rot} 0 {{{dev_attrs(dname, model, prm)}}}\n"
        for t, (px, py, dx, dy) in PINS[model].items():
            s += label(cx + px, cy + py, pins[t], dx, dy)
    # hierarchical instances
    base_y = -160 + ((len(sc["devices"]) + ncol - 1) // ncol) * 180 + 120
    for k, (iname, cell, conn) in enumerate(sc["insts"]):
        cports = SUBCKTS[cell]["ports"]
        pos, h = sym_geometry(cports)
        cx = 200 + (k % 3) * 500
        cy = base_y + (k // 3) * 420
        s += f"C {{{cell}.sym}} {cx} {cy} 0 0 {{name={iname}}}\n"
        for pname in cports:
            px, py, dx, dy = pos[pname]
            s += label(cx + px, cy + py, conn[pname], dx, dy)
    with open(os.path.join(OUT, name + ".sch"), "w") as f:
        f.write(s)


def main():
    os.makedirs(OUT, exist_ok=True)
    for name in ORDER:
        sc = SUBCKTS[name]
        _LAB[0] = 0
        write_sym(name, sc["ports"])
        write_sch(name, sc)
    print("wrote", len(ORDER), "schematics to", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
