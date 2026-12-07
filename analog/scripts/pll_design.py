"""
Single source of truth for the transistor-level design of the PLL analog macro
(GF180MCU-D, 3.3 V devices).  From this description we generate:

  * SPICE subcircuits used by the ngspice testbenches  (gen_spice.py)
  * xschem schematics (.sch) + symbols (.sym)          (gen_xschem.py)
  * the layout                                         (../layout/pnr.py)

Every device is (name, model, pins, params).  Pin order per model:
  nfet / pfet : d g s b       (w, l in um, nf fingers)
  res         : p m b         (w, l in um, model ppolyf_u_1k)
"""
import json
import math
import os


NF = "nfet_03v3"
PF = "pfet_03v3"
RH = "ppolyf_u_1k"

# Port lists ----------------------------------------------------------------
SUBCKTS = {}


def subckt(name, ports, devices, insts=()):
    SUBCKTS[name] = dict(ports=ports, devices=devices, insts=list(insts))


WF_MAX = 4.4      # max finger width that fits the 7.28 um layout row


def _nf(w, nf):
    """use more fingers if a finger would not fit into a layout row"""
    return max(nf, math.ceil(w / WF_MAX - 1e-9))


def n(name, d, g, s, b="vss", w=1.0, l=0.28, nf=1, m=1, auto_nf=True):
    return (name, NF, dict(d=d, g=g, s=s, b=b), dict(w=w, l=l, nf=_nf(w, nf) if auto_nf else nf, m=m))


def p(name, d, g, s, b="vdd", w=1.0, l=0.28, nf=1, m=1, auto_nf=True):
    """auto_nf=False for MOS capacitors, which live in the taller cap block"""
    return (name, PF, dict(d=d, g=g, s=s, b=b), dict(w=w, l=l, nf=_nf(w, nf) if auto_nf else nf, m=m))


def r(name, pp, m, b="vss", w=1.0, l=10.0):
    return (name, RH, dict(p=pp, m=m, b=b), dict(w=w, l=l))


def inv(name, a, y, wp, wn, l=0.28, vdd="vdd", vss="vss"):
    return [p(name + "p", y, a, vdd, vdd, wp, l), n(name + "n", y, a, vss, vss, wn, l)]


# ---------------------------------------------------------------------------
# VCO delay cell: Maneatis-style symmetric-load differential stage.
#   loads  : diode PMOS || PMOS biased by vc  (swing VDD .. vc, VDD referenced)
#   tail   : NMOS biased by vbn from the replica bias
#   band   : switched MOS capacitors on both outputs (b0 ~24 fF, b1 ~48 fF); long, narrow
#            gates keep the switch-side junction small, so a switched-off cap loads the ring less
# ---------------------------------------------------------------------------
VCO = dict(win=8.0, lin=0.28, nfin=2, wt=16.0, lt=0.5, nft=4,
           wl=8.0, ll=0.35, nfl=2, wc0=2.0, lc0=4.4, wc1=4.0, lc1=4.4, wsw0=3.0, wsw1=6.0)
d = []
d += [n("M1", "outn", "inp", "tail", w=VCO["win"], l=VCO["lin"], nf=VCO["nfin"]),
      n("M2", "outp", "inn", "tail", w=VCO["win"], l=VCO["lin"], nf=VCO["nfin"]),
      n("MT", "tail", "vbn", "vss", w=VCO["wt"], l=VCO["lt"], nf=VCO["nft"])]
for side in ("p", "n"):
    o = "out" + side
    d += [p("ML%sa" % side, o, o, "vdd", w=VCO["wl"], l=VCO["ll"], nf=VCO["nfl"]),
          p("ML%sb" % side, o, "vc", "vdd", w=VCO["wl"], l=VCO["ll"], nf=VCO["nfl"])]
    for bit, (wc, lc, ws) in enumerate([(VCO["wc0"], VCO["lc0"], VCO["wsw0"]), (VCO["wc1"], VCO["lc1"], VCO["wsw1"])]):
        x = "x%d%s" % (bit, side)
        d += [n("MC%d%s" % (bit, side), x, o, x, w=wc, l=lc, nf=1),
              n("MS%d%s" % (bit, side), x, "b%d" % bit, "vss", w=ws, l=0.28, nf=1 if ws <= 4 else 2)]
subckt("vco_dcell", ["vdd", "vss", "inp", "inn", "outp", "outn", "vbn", "vc", "b0", "b1"], d)

# Replica bias: I_tail = 2 * I(load PMOS @ Vsg = VDD - vc)
subckt("vco_bias", ["vdd", "vss", "vc", "vbn", "enb"], [
    p("MB1", "vbn", "vc", "vdd", w=2 * VCO["wl"], l=VCO["ll"], nf=2 * VCO["nfl"]),
    n("MB2", "vbn", "vbn", "vss", w=VCO["wt"], l=VCO["lt"], nf=VCO["nft"]),
    n("MBEN", "vbn", "enb", "vss", w=2.0, l=0.28),
])

# Ring of VCO_STAGES differential cells, last stage crossed (one net inversion).
VCO_STAGES = int(os.environ.get("VCO_STAGES", "4"))
_ring = []
for k in range(VCO_STAGES):
    last = k == VCO_STAGES - 1
    _ring.append((f"X{k}", "vco_dcell", dict(vdd="vdd", vss="vss", inp=f"p{k}", inn=f"n{k}",
                                            outp="n0" if last else f"p{k+1}", outn="p0" if last else f"n{k+1}",
                                            vbn="vbn", vc="vc", b0="b0", b1="b1")))
subckt("vco", ["vdd", "vss", "vc", "b0", "b1", "enb", "p0", "n0", "vbn"], [], insts=[
    ("XB", "vco_bias", dict(vdd="vdd", vss="vss", vc="vc", vbn="vbn", enb="enb")), *_ring])

# ---------------------------------------------------------------------------
# Differential (VDD..vc swing) to CMOS converter.
# PMOS differential pair (inputs sit near VDD, so a PMOS pair keeps its tail
# in saturation) whose tail PMOS is gated by vc, i.e. its current tracks the
# VCO current/frequency.  NMOS mirror load -> single-ended node "a" that
# swings ~0 .. tail, squared up by a 2-inverter buffer driving CKV.
# Differential sensing keeps the duty cycle near 50 % and rejects
# common-mode / supply noise.  A matched dummy inverter loads node "b".
# ---------------------------------------------------------------------------
D2S = dict(wt=8.0, lt=0.5, nft=2, wpa=4.0, wna=2.0, lna=0.5, wb1p=3.0, wb1n=1.5, wb2p=8.0, wb2n=4.0)
d = [p("MPT", "ts", "vc", "vdd", w=D2S["wt"], l=D2S["lt"], nf=D2S["nft"]),
     p("MPA", "a", "inp", "ts", w=D2S["wpa"]), p("MPB", "b", "inn", "ts", w=D2S["wpa"]),
     n("MNB", "b", "b", "vss", w=D2S["wna"], l=D2S["lna"]), n("MNA", "a", "b", "vss", w=D2S["wna"], l=D2S["lna"]),
     n("MENA", "a", "enb", "vss", w=0.5)]
d += inv("XO1", "a", "c", D2S["wb1p"], D2S["wb1n"])
d += inv("XO2", "c", "out", D2S["wb2p"], D2S["wb2n"])
subckt("d2s", ["vdd", "vss", "inp", "inn", "vc", "enb", "out"], d)

# ---------------------------------------------------------------------------
# Charge-pump bias: poly resistor reference -> I0 = 2.5 uA unit,
# I_set = (1 + icp) * I0, vbncp / vbpcp mirror gates.
# ---------------------------------------------------------------------------
CPB = dict(rb_n=8, rb_l=96.0, rb_w=1.0)
d = [p("MSWR", "rtop", "enb", "vdd", w=2.0),
     # bias resistor split into CPB["rb_n"] equal series segments (layout-friendly)
     *[r(f"RB{k}", "rtop" if k == 0 else f"rb{k}", "nr" if k == CPB["rb_n"] - 1 else f"rb{k+1}", "vdd",
         w=CPB["rb_w"], l=CPB["rb_l"] / CPB["rb_n"]) for k in range(CPB["rb_n"])],
     n("MNR", "nr", "nr", "vss", w=4.0, l=2.0),
     n("MNM", "pb0", "nr", "vss", w=0.5, l=2.0),
     p("MP0", "pb0", "pb0", "vdd", w=2.0, l=2.0),
     p("MPU0", "isum", "pb0", "vdd", w=2.0, l=2.0),
     p("MPU1", "i1", "pb0", "vdd", w=2.0, l=2.0),
     p("MPS1", "isum", "icpb0", "i1", w=1.0),
     p("MPU2", "i2", "pb0", "vdd", w=4.0, l=2.0, nf=2),
     p("MPS2", "isum", "icpb1", "i2", w=1.0),
     p("MPU4", "i4", "pb0", "vdd", w=8.0, l=2.0, nf=4),
     p("MPS4", "isum", "icpb2", "i4", w=1.0),
     n("MNCP", "isum", "isum", "vss", w=4.0, l=2.0),
     n("MNP", "vbpcp", "isum", "vss", w=4.0, l=2.0),
     p("MPP", "vbpcp", "vbpcp", "vdd", w=8.0, l=2.0, nf=2),
     n("MOFF1", "isum", "enb", "vss", w=0.5),
     n("MOFF2", "nr", "enb", "vss", w=0.5),
     p("MOFF3", "vbpcp", "en", "vdd", w=0.5),
     p("MOFF4", "pb0", "en", "vdd", w=0.5),
     # Vc clamp bias: 2.5 uA into two stacked diodes
     p("MPCL", "vclg", "pb0", "vdd", w=2.0, l=2.0),
     n("MD1", "vclg", "vclg", "m1", w=1.0, l=2.0),
     n("MD2", "m1", "m1", "vss", w=1.0, l=2.0),
     ]
for i in range(3):
    d += inv("XI%d" % i, "icp%d" % i, "icpb%d" % i, 1.0, 0.5)
subckt("cp_bias", ["vdd", "vss", "en", "enb", "icp0", "icp1", "icp2", "vbncp", "vbpcp", "vclg"],
       [(nm.replace("isum", "vbncp") if False else nm, md, {k: ("vbncp" if v == "isum" else v) for k, v in pins.items()}, prm)
        for (nm, md, pins, prm) in d])

# ---------------------------------------------------------------------------
# Charge pump: current-steering switches + unity-gain buffer (keeps the
# idle current-source drains at vcp -> no charge sharing), optional constant
# offset sink current (linearises the PFD/CP for fractional-N).
#   UP -> sink current (raises frequency: lower vc), DN -> source current.
# ---------------------------------------------------------------------------
d = []
d += inv("XU1", "up", "upb", 1.0, 0.5) + inv("XU2", "upb", "upd", 1.0, 0.5)
d += inv("XD1", "dn", "dnb", 1.0, 0.5) + inv("XD2", "dnb", "dnd", 1.0, 0.5)
d += [n("MNS", "ns", "vbncp", "vss", w=4.0, l=2.0),
      n("MNSW1", "vcp", "upd", "ns", w=2.0),
      n("MNSW2", "vbuf", "upb", "ns", w=2.0),
      p("MPS", "ps", "vbpcp", "vdd", w=8.0, l=2.0, nf=2),
      p("MPSW1", "vcp", "dnb", "ps", w=4.0),
      p("MPSW2", "vbuf", "dnd", "ps", w=4.0),
      # offset sink (cp_offset)
      n("MNO", "no", "vbncp", "vss", w=0.6, l=2.0),
      n("MNOSW", "vcp", "cpoff", "no", w=1.0),
      # unity gain buffer (5T OTA, NMOS input)
      n("MU1", "u1", "vcp", "ut", w=4.0, l=1.0),
      n("MU2", "vbuf", "vbuf", "ut", w=4.0, l=1.0),
      p("MPU1", "u1", "u1", "vdd", w=4.0, l=1.0),
      p("MPU2", "vbuf", "u1", "vdd", w=4.0, l=1.0),
      n("MUT", "ut", "vbncp", "vss", w=8.0, l=2.0, nf=2),
      ]
subckt("cp", ["vdd", "vss", "up", "dn", "vbncp", "vbpcp", "cpoff", "vcp"], d)

# ---------------------------------------------------------------------------
# Loop filter (referenced to VDD for supply rejection of the PMOS-controlled
# VCO).  Optimised for total integrated jitter incl. MASH-1-1-1 quantisation
# noise (analog/sim/loop_opt.py): fc ~ 0.4 MHz @ Icp = 2.5 uA, N = 32:
#   R1 = 40k, C1 = 22 pF, C2 = 2.2 pF, R3 = 20k, C3 = 0.2 pF (+ ~0.25 pF VCO gates)
# MOS capacitors: PMOS in inversion, gate = node, S/D/B = VDD, drawn as
# 11.7 x 10 um unit fingers in a dedicated all-Nwell capacitor block.
# Resistors: 10 um ppolyf_u_1k segments in series, laid out over Nwell (bulk = vdd).
# ---------------------------------------------------------------------------
LF = dict(r_seg=10.0, n_r1=4, n_r3=2, cu_w=11.7, cu_l=10.0, n_c1=44, n_c2=5, n_c3=1, c3_l=4.0)


def rchain(name, a, b, nseg, l):
    nodes = [a] + [f"{name.lower()}_{k}" for k in range(1, nseg)] + [b]
    return [r(f"{name}{k}", nodes[k], nodes[k + 1], "vdd", w=1.0, l=l) for k in range(nseg)]


d = rchain("R1", "vcp", "r1m", LF["n_r1"], LF["r_seg"]) + rchain("R3", "vcp", "vcv", LF["n_r3"], LF["r_seg"])
# arrays of identical unit capacitors (m = number of unit fingers)
d.append(p("MC1", "vdd", "r1m", "vdd", w=LF["cu_w"], l=LF["cu_l"], m=LF["n_c1"], auto_nf=False))
d.append(p("MC2", "vdd", "vcp", "vdd", w=LF["cu_w"], l=LF["cu_l"], m=LF["n_c2"], auto_nf=False))
d.append(p("MC3", "vdd", "vcv", "vdd", w=LF["cu_w"], l=LF["c3_l"], m=LF["n_c3"], auto_nf=False))
d += [p("MRSTA", "vcp", "en", "vdd", w=2.0), p("MRSTB", "vcv", "en", "vdd", w=2.0),
      n("MCL", "vdd", "vclg", "vcv", w=2.0, l=1.0)]        # Vc lower clamp (max frequency)
subckt("lf", ["vdd", "vss", "en", "vclg", "vcp", "vcv"], d)

# ---------------------------------------------------------------------------
# Divide-by-2 between the D2S and the CKV output: a TSPC (true single-phase
# clock) flip-flop with its inverted output fed back to D.  The digital
# prescaler then only sees f_vco/2 at ~50 % duty.
#   stage 1 (p-latch, transparent while ck=0): x = ~qb
#   stage 2 (precharged high while ck=0, evaluates on ck=1): y = ~x
#   stage 3 (n-latch, transparent while ck=1): qb = ~y   -> qb toggles every rising edge
# ---------------------------------------------------------------------------
DIV2 = dict(wp=3.0, wn=2.0, wb1p=2.0, wb1n=1.0, wb2p=6.0, wb2n=3.0)
d = [p("MP1", "a", "qb", "vdd", w=DIV2["wp"]), p("MP2", "x", "ck", "a", w=DIV2["wp"]),
     n("MN1", "x", "qb", "vss", w=DIV2["wn"]),
     p("MP3", "y", "ck", "vdd", w=DIV2["wp"]), n("MN2", "y", "x", "b", w=DIV2["wn"]),
     n("MN3", "b", "ck", "vss", w=DIV2["wn"]),
     p("MP4", "qb", "y", "vdd", w=DIV2["wp"]), n("MN4", "qb", "ck", "c", w=DIV2["wn"]),
     n("MN5", "c", "y", "vss", w=DIV2["wn"])]
d += inv("XB1", "qb", "o1", DIV2["wb1p"], DIV2["wb1n"])
d += inv("XB2", "o1", "out", DIV2["wb2p"], DIV2["wb2n"])
subckt("div2", ["vdd", "vss", "ck", "out"], d)

# ---------------------------------------------------------------------------
# Top: pll_analog
# ---------------------------------------------------------------------------
d = inv("XEN1", "pll_en", "enb", 2.0, 1.0) + inv("XEN2", "enb", "en", 2.0, 1.0)
# Supply decoupling: the layout fills every free row slot with vdd-vss MOS capacitors
# (NMOS gate=vdd in N rows, PMOS gate=vss in P rows).  analog/layout/pnr.py records
# their totals in decap.json so that LVS and the simulations include them.
_DCJ = os.path.join(os.path.dirname(os.path.abspath(__file__)), "decap.json")
DECAP = json.load(open(_DCJ)) if os.path.exists(_DCJ) else {}
if DECAP.get("n"):
    d.append(n("DCN", "vss", "vdd", "vss", w=DECAP["n"]["w"], l=DECAP["n"]["l"], nf=DECAP["n"]["nf"], auto_nf=False))
if DECAP.get("p"):
    d.append(p("DCP", "vdd", "vss", "vdd", w=DECAP["p"]["w"], l=DECAP["p"]["l"], nf=DECAP["p"]["nf"], auto_nf=False))
subckt("pll_analog",
       ["vdd", "vss", "up", "dn", "pll_en", "icp0", "icp1", "icp2", "cp_offset", "band0", "band1", "ckv"],
       d,
       insts=[
           ("XCPB", "cp_bias", dict(vdd="vdd", vss="vss", en="en", enb="enb", icp0="icp0", icp1="icp1", icp2="icp2",
                                     vbncp="vbncp", vbpcp="vbpcp", vclg="vclg")),
           ("XCP", "cp", dict(vdd="vdd", vss="vss", up="up", dn="dn", vbncp="vbncp", vbpcp="vbpcp", cpoff="cp_offset", vcp="vcp")),
           ("XLF", "lf", dict(vdd="vdd", vss="vss", en="en", vclg="vclg", vcp="vcp", vcv="vcv")),
           ("XVCO", "vco", dict(vdd="vdd", vss="vss", vc="vcv", b0="band0", b1="band1", enb="enb", p0="p0", n0="n0", vbn="vbn")),
           ("XD2S", "d2s", dict(vdd="vdd", vss="vss", inp="p0", inn="n0", vc="vcv", enb="enb", out="ckf")),
           ("XDIV", "div2", dict(vdd="vdd", vss="vss", ck="ckf", out="ckv")),
       ])

ORDER = ["vco_dcell", "vco_bias", "vco", "d2s", "div2", "cp_bias", "cp", "lf", "pll_analog"]
