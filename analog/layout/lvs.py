#!/usr/bin/env python3
"""Magic extraction + netgen LVS of a layout against the xschem netlist.
usage: lvs.py [gds] [top]
netgen runs inside the LibreLane image (newer netgen than the distro one)."""
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ANALOG = os.path.dirname(HERE)
PDK = os.environ.get("PDK_ROOT", "/root/pdk")
IMAGE = "ghcr.io/librelane/librelane:3.0.14"
gds = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "build", "hackin7_pll_analog.gds"))
top = sys.argv[2] if len(sys.argv) > 2 else "hackin7_pll_analog"
work = os.path.join(HERE, "build", "lvs")
os.makedirs(work, exist_ok=True)
ext = os.path.join(work, f"{top}_ext.spice")
env = dict(os.environ, PDK_ROOT=PDK, GDS=gds, TOP=top, OUT=ext, PEX="0")
# schematic netlist straight from xschem
sch = os.path.join(ANALOG, "spice", "xschem", "pll_analog.spice")
subprocess.run(["xschem", "--rcfile", "xschemrc", "-n", "-s", "-q", "-x", "--tcl", "set lvs_netlist 1",
                "-o", os.path.dirname(sch), os.path.join(ANALOG, "xschem", "pll_analog.sch")],
               cwd=os.path.join(ANALOG, "xschem"), env=dict(env, PWD=os.path.join(ANALOG, "xschem")), capture_output=True, timeout=120, check=True)
r = subprocess.run(["magic", "-dnull", "-noconsole", "-rcfile", f"{PDK}/gf180mcuD/libs.tech/magic/gf180mcuD.magicrc",
                    os.path.join(HERE, "extract.tcl")], cwd=work, env=env, capture_output=True, text=True)
if not os.path.exists(ext):
    print(r.stdout[-3000:], r.stderr[-2000:])
    sys.exit(2)
rep = os.path.join(work, "lvs.report")
if os.path.exists(rep):
    os.remove(rep)
cmd = (f"netgen -batch lvs '{ext} {top}' '{sch} pll_analog' "
       f"{PDK}/gf180mcuD/libs.tech/netgen/gf180mcuD_setup.tcl {rep}")
r = subprocess.run(["docker", "run", "--rm", "-v", "/home/user:/home/user", "-v", f"{PDK}:{PDK}", "-w", work,
                    IMAGE, "bash", "-lc", cmd], capture_output=True, text=True)
txt = open(rep).read() if os.path.exists(rep) else ""
for ln in r.stdout.splitlines()[-12:]:
    print(ln)
ok = ("Circuits match uniquely" in txt and "Netlists do not match" not in txt
      and "failed pin matching" not in txt and "property errors" not in txt)
print("LVS", "PASS" if ok else "FAIL", "->", rep)
sys.exit(0 if ok else 1)
