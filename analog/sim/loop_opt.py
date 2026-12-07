import numpy as np, sys, io
_o=sys.stdout; sys.stdout=io.StringIO()
from loop_jitter import loop, jitter
sys.stdout=_o
L=-100
res=[]
for C1 in [12e-12, 15e-12, 18e-12, 22e-12]:
  for R1 in [10e3, 14e3, 18e3, 24e3, 30e3, 40e3]:
    for b in [10, 16, 24]:
      C2 = C1/b
      for C3 in [0.5e-12, 1e-12, 2e-12]:
        for R3 in [10e3, 20e3, 40e3, 80e3]:
          for Icp in [2.5e-6, 5e-6, 10e-6]:
            try:
                fc, pm, jv, js = jitter(Icp, 0.9e9, 32, R1, C1, C2, R3, C3, Lvco1M=L)
            except IndexError:
                continue
            if pm < 45: continue
            worst = min(loop(I*k, Kv, N, R1, C1, C2, R3, C3)[4] for k in [0.5, 2] for I in [Icp] for Kv in [0.65e9, 1.3e9] for N in [20, 40])
            if worst < 35: continue
            area = (C1 + C2 + C3)/4.3e-15
            res.append((np.hypot(jv, js), jv, js, fc, pm, worst, C1, C2, R1, R3, C3, Icp, area))
res.sort(key=lambda x: x[0])
for r in res[:15]:
    print("tot=%.2fps vco=%.2f sd=%.2f fc=%.2fM PM=%.1f worst=%.1f C1=%.0fp C2=%.2fp R1=%.0fk R3=%.0fk C3=%.2fp Icp=%.1fu gate=%.0fum2" % (r[0], r[1], r[2], r[3]/1e6, r[4], r[5], r[6]*1e12, r[7]*1e12, r[8]/1e3, r[9]/1e3, r[10]*1e12, r[11]*1e6, r[12]))
