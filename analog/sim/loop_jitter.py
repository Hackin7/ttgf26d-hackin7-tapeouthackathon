import numpy as np
import sys, io; _o=sys.stdout; sys.stdout=io.StringIO()
from loop_model import Z
sys.stdout=_o
fref=25e6
def loop(Icp, Kv, N, R1, C1, C2, R3, C3):
    f = np.logspace(3, 9, 4000); s = 2j*np.pi*f
    G = Icp*Kv/N * Z(s, R1, C1, C2, R3, C3) / s
    i = np.where(np.abs(G) < 1)[0][0]
    fc = f[i]; pm = 180 + np.degrees(np.angle(G[i]))
    H = G/(1+G)
    return f, G, H, fc, pm
def jitter(Icp, Kv, N, *lf, Lvco1M=-90.0, fvco=1e9):
    f, G, H, fc, pm = loop(Icp, Kv, N, *lf)
    Svco = 2*10**(Lvco1M/10)*(1e6/f)**2          # rad^2/Hz (DSB)
    Ssd = (2*np.pi)**2/(12*fref)*(2*np.sin(np.pi*np.minimum(f, fref/2)/fref))**4
    m = f < fref/2
    pv = np.trapezoid((Svco*np.abs(1-H)**2)[m], f[m]); ps = np.trapezoid((Ssd*np.abs(H)**2)[m], f[m])
    k = 1e12/(2*np.pi*fvco)
    return fc, pm, np.sqrt(pv)*k, np.sqrt(ps)*k
cur = (14e3, 36e-12, 1.5e-12, 4e3, 0.68e-12)
r = jitter(20e-6, 0.9e9, 32, *cur); print("current: fc=%.2fM PM=%.1f  jit vco=%.2fps sd=%.2fps tot=%.2f" % (r[0]/1e6, r[1], r[2], r[3], np.hypot(r[2], r[3])))
res = []
for C1 in [12e-12, 15e-12, 18e-12]:
  for R1 in np.arange(16e3, 44e3, 2e3):
    for b in [12, 16, 20, 24]:
      C2 = C1/b
      for C3 in [0.3e-12, 0.4e-12, 0.6e-12]:
        for R3 in [5e3, 10e3, 20e3, 30e3, 40e3]:
          for Icp in [10e-6]:
            fc, pm, jv, js = jitter(Icp, 0.9e9, 32, R1, C1, C2, R3, C3)
            if pm < 50: continue
            worst = min(loop(I, Kv, N, R1, C1, C2, R3, C3)[4] for I in [5e-6, 20e-6] for Kv in [0.65e9, 1.3e9] for N in [20, 40])
            res.append((np.hypot(jv, js), jv, js, fc, pm, worst, C1, C2, R1, R3, C3))
res.sort(key=lambda x: x[0] + (0 if x[5] > 40 else 100))
for r in res[:12]:
    print("tot=%.2fps vco=%.2f sd=%.2f fc=%.2fM PM=%.1f worst=%.1f C1=%.0fp C2=%.2fp R1=%.0fk R3=%.0fk C3=%.2fp" % (r[0], r[1], r[2], r[3]/1e6, r[4], r[5], r[6]*1e12, r[7]*1e12, r[8]/1e3, r[9]/1e3, r[10]*1e12))
