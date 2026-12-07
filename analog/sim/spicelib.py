import subprocess, re, os, tempfile
import numpy as np
PDK='/root/pdk/gf180mcuD'
def header(corner='typical', temp=27):
    c2 = 'typical' if corner=='typical' else corner[:2]
    if corner in ('fs','sf'): c2='typical'
    return f""".include {PDK}/libs.tech/ngspice/design.ngspice
.lib {PDK}/libs.tech/ngspice/sm141064.ngspice {corner}
.lib {PDK}/libs.tech/ngspice/sm141064.ngspice res_{c2}
.lib {PDK}/libs.tech/ngspice/sm141064.ngspice moscap_{c2}
.temp {temp}
"""
def run(netlist, timeout=1800, keep=None):
    fd, path = tempfile.mkstemp(suffix='.sp', dir='.')
    os.write(fd, netlist.encode()); os.close(fd)
    p = subprocess.run(['ngspice','-b',path], capture_output=True, text=True, timeout=timeout)
    out = p.stdout + p.stderr
    if keep: os.rename(path, keep)
    else: os.unlink(path)
    vals = {}
    for m in re.finditer(r'^\s*([A-Za-z_][\w]*)\s*=\s*([-+0-9.eE]+)', out, re.M):
        vals[m.group(1).lower()] = float(m.group(2))
    return vals, out
def load_wrdata(fn):
    d = np.loadtxt(fn)
    # wrdata writes pairs: t v1 t v2 ...
    t = d[:,0]
    cols = d[:,1::2]
    return t, cols
def crossings(t, v, level=0.0, rising=True):
    s = v - level
    if rising: idx = np.where((s[:-1] < 0) & (s[1:] >= 0))[0]
    else: idx = np.where((s[:-1] > 0) & (s[1:] <= 0))[0]
    return t[idx] - s[idx]*(t[idx+1]-t[idx])/(s[idx+1]-s[idx])
def freq(t, v, level=0.0, last=20):
    c = crossings(t, v, level)
    if len(c) < 4: return None
    c = c[-last:] if len(c) > last else c[len(c)//2:]
    return (len(c)-1)/(c[-1]-c[0])
