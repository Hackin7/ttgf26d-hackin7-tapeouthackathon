import numpy as np
def Z(s, R1, C1, C2, R3, C3):
    z1 = R1 + 1/(s*C1)
    zc2 = 1/(s*C2)
    zp = 1/(1/z1 + 1/zc2)
    # R3-C3 section: transfer from vcp to vcv
    h3 = (1/(s*C3))/(R3 + 1/(s*C3))
    # loading of R3C3 on zp neglected small correction: include
    zl = R3 + 1/(s*C3)
    zt = 1/(1/zp + 1/zl)
    return zt * h3
def analyze(Icp, Kv, N, R1=13e3, C1=30e-12, C2=3e-12, R3=8e3, C3=1.5e-12):
    f = np.logspace(3, 9, 6000); s = 2j*np.pi*f
    G = Icp*Kv/N * Z(s, R1, C1, C2, R3, C3) / s   # Kv in Hz/V; loop gain (dimensionless)
    i = np.where(np.abs(G) < 1)[0][0]
    fc = f[i]; pm = 180 + np.degrees(np.angle(G[i]))
    H = G/(1+G)
    peak = 20*np.log10(np.abs(H).max())
    return fc, pm, peak
for Kv in [0.65e9, 0.9e9, 1.3e9]:
    for N in [20, 32, 40]:
        for code in [1, 3, 7]:
            Icp = (code+1)*5e-6
            fc, pm, pk = analyze(Icp, Kv, N)
            print(f"Kv={Kv/1e9:.2f}G N={N:2d} Icp={Icp*1e6:4.0f}uA fc={fc/1e6:5.2f}MHz PM={pm:5.1f} peak={pk:4.2f}dB")

print("--- search")
best=[]
for C1 in [25e-12, 30e-12, 35e-12, 40e-12]:
  for b in [10, 14, 18, 24]:
    C2 = C1/b
    for R1 in np.arange(6e3, 24e3, 1e3):
      for C3 in [0.3e-12, 0.5e-12, 0.8e-12]:
        for R3 in [2e3, 4e3, 6e3]:
          fc, pm, pk = analyze(20e-6, 0.9e9, 32, R1, C1, C2, R3, C3)
          worst = min(analyze(Icp, Kv, N, R1, C1, C2, R3, C3)[1] for Icp in [10e-6, 40e-6] for Kv in [0.65e9,1.3e9] for N in [20,40])
          best.append((pm, worst, fc, C1, C2, R1, R3, C3))
best.sort(key=lambda x: -(x[1] + 0.5*x[0] - 5*abs(x[2]/1e6-1.0)))
for b in best[:10]:
    print("PMnom=%.1f PMworst=%.1f fc=%.2fMHz C1=%.0fp C2=%.2fp R1=%.0fk R3=%.0fk C3=%.1fp" % (b[0], b[1], b[2]/1e6, b[3]*1e12, b[4]*1e12, b[5]/1e3, b[6]/1e3, b[7]*1e12))
