v {xschem version=3.4.4 file_version=1.2}
G {}
K {}
V {}
S {}
E {}
T {cp -- generated from analog/scripts/pll_design.py} -100 -260 0 0 0.6 0.6 {}
C {devices/iopin.sym} -300 -160 0 0 {name=p0 lab=vdd}
C {devices/iopin.sym} -300 -130 0 0 {name=p1 lab=vss}
C {devices/ipin.sym} -300 -100 0 0 {name=p2 lab=up}
C {devices/ipin.sym} -300 -70 0 0 {name=p3 lab=dn}
C {devices/ipin.sym} -300 -40 0 0 {name=p4 lab=vbncp}
C {devices/ipin.sym} -300 -10 0 0 {name=p5 lab=vbpcp}
C {devices/ipin.sym} -300 20 0 0 {name=p6 lab=cpoff}
C {devices/opin.sym} -300 50 0 1 {name=p7 lab=vcp}
C {symbols/pfet_03v3.sym} 0 -160 0 0 {name=XU1p L=0.28u W=1u nf=1 m=1 model=pfet_03v3 spiceprefix=X ad=0.18p as=0.18p pd=2.36u ps=2.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 20 -190 20 -210 {lab=vdd}
C {devices/lab_pin.sym} 20 -210 3 0 {name=l1 sig_type=std_logic lab=vdd}
N -20 -160 -40 -160 {lab=up}
C {devices/lab_pin.sym} -40 -160 0 0 {name=l2 sig_type=std_logic lab=up}
N 20 -130 20 -110 {lab=upb}
C {devices/lab_pin.sym} 20 -110 1 0 {name=l3 sig_type=std_logic lab=upb}
N 20 -160 40 -160 {lab=vdd}
C {devices/lab_pin.sym} 40 -160 0 1 {name=l4 sig_type=std_logic lab=vdd}
C {symbols/nfet_03v3.sym} 200 -160 0 0 {name=XU1n L=0.28u W=0.5u nf=1 m=1 model=nfet_03v3 spiceprefix=X ad=0.09p as=0.09p pd=1.36u ps=1.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 220 -190 220 -210 {lab=upb}
C {devices/lab_pin.sym} 220 -210 3 0 {name=l5 sig_type=std_logic lab=upb}
N 180 -160 160 -160 {lab=up}
C {devices/lab_pin.sym} 160 -160 0 0 {name=l6 sig_type=std_logic lab=up}
N 220 -130 220 -110 {lab=vss}
C {devices/lab_pin.sym} 220 -110 1 0 {name=l7 sig_type=std_logic lab=vss}
N 220 -160 240 -160 {lab=vss}
C {devices/lab_pin.sym} 240 -160 0 1 {name=l8 sig_type=std_logic lab=vss}
C {symbols/pfet_03v3.sym} 400 -160 0 0 {name=XU2p L=0.28u W=1u nf=1 m=1 model=pfet_03v3 spiceprefix=X ad=0.18p as=0.18p pd=2.36u ps=2.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 420 -190 420 -210 {lab=vdd}
C {devices/lab_pin.sym} 420 -210 3 0 {name=l9 sig_type=std_logic lab=vdd}
N 380 -160 360 -160 {lab=upb}
C {devices/lab_pin.sym} 360 -160 0 0 {name=l10 sig_type=std_logic lab=upb}
N 420 -130 420 -110 {lab=upd}
C {devices/lab_pin.sym} 420 -110 1 0 {name=l11 sig_type=std_logic lab=upd}
N 420 -160 440 -160 {lab=vdd}
C {devices/lab_pin.sym} 440 -160 0 1 {name=l12 sig_type=std_logic lab=vdd}
C {symbols/nfet_03v3.sym} 600 -160 0 0 {name=XU2n L=0.28u W=0.5u nf=1 m=1 model=nfet_03v3 spiceprefix=X ad=0.09p as=0.09p pd=1.36u ps=1.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 620 -190 620 -210 {lab=upd}
C {devices/lab_pin.sym} 620 -210 3 0 {name=l13 sig_type=std_logic lab=upd}
N 580 -160 560 -160 {lab=upb}
C {devices/lab_pin.sym} 560 -160 0 0 {name=l14 sig_type=std_logic lab=upb}
N 620 -130 620 -110 {lab=vss}
C {devices/lab_pin.sym} 620 -110 1 0 {name=l15 sig_type=std_logic lab=vss}
N 620 -160 640 -160 {lab=vss}
C {devices/lab_pin.sym} 640 -160 0 1 {name=l16 sig_type=std_logic lab=vss}
C {symbols/pfet_03v3.sym} 800 -160 0 0 {name=XD1p L=0.28u W=1u nf=1 m=1 model=pfet_03v3 spiceprefix=X ad=0.18p as=0.18p pd=2.36u ps=2.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 820 -190 820 -210 {lab=vdd}
C {devices/lab_pin.sym} 820 -210 3 0 {name=l17 sig_type=std_logic lab=vdd}
N 780 -160 760 -160 {lab=dn}
C {devices/lab_pin.sym} 760 -160 0 0 {name=l18 sig_type=std_logic lab=dn}
N 820 -130 820 -110 {lab=dnb}
C {devices/lab_pin.sym} 820 -110 1 0 {name=l19 sig_type=std_logic lab=dnb}
N 820 -160 840 -160 {lab=vdd}
C {devices/lab_pin.sym} 840 -160 0 1 {name=l20 sig_type=std_logic lab=vdd}
C {symbols/nfet_03v3.sym} 1000 -160 0 0 {name=XD1n L=0.28u W=0.5u nf=1 m=1 model=nfet_03v3 spiceprefix=X ad=0.09p as=0.09p pd=1.36u ps=1.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 1020 -190 1020 -210 {lab=dnb}
C {devices/lab_pin.sym} 1020 -210 3 0 {name=l21 sig_type=std_logic lab=dnb}
N 980 -160 960 -160 {lab=dn}
C {devices/lab_pin.sym} 960 -160 0 0 {name=l22 sig_type=std_logic lab=dn}
N 1020 -130 1020 -110 {lab=vss}
C {devices/lab_pin.sym} 1020 -110 1 0 {name=l23 sig_type=std_logic lab=vss}
N 1020 -160 1040 -160 {lab=vss}
C {devices/lab_pin.sym} 1040 -160 0 1 {name=l24 sig_type=std_logic lab=vss}
C {symbols/pfet_03v3.sym} 1200 -160 0 0 {name=XD2p L=0.28u W=1u nf=1 m=1 model=pfet_03v3 spiceprefix=X ad=0.18p as=0.18p pd=2.36u ps=2.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 1220 -190 1220 -210 {lab=vdd}
C {devices/lab_pin.sym} 1220 -210 3 0 {name=l25 sig_type=std_logic lab=vdd}
N 1180 -160 1160 -160 {lab=dnb}
C {devices/lab_pin.sym} 1160 -160 0 0 {name=l26 sig_type=std_logic lab=dnb}
N 1220 -130 1220 -110 {lab=dnd}
C {devices/lab_pin.sym} 1220 -110 1 0 {name=l27 sig_type=std_logic lab=dnd}
N 1220 -160 1240 -160 {lab=vdd}
C {devices/lab_pin.sym} 1240 -160 0 1 {name=l28 sig_type=std_logic lab=vdd}
C {symbols/nfet_03v3.sym} 1400 -160 0 0 {name=XD2n L=0.28u W=0.5u nf=1 m=1 model=nfet_03v3 spiceprefix=X ad=0.09p as=0.09p pd=1.36u ps=1.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 1420 -190 1420 -210 {lab=dnd}
C {devices/lab_pin.sym} 1420 -210 3 0 {name=l29 sig_type=std_logic lab=dnd}
N 1380 -160 1360 -160 {lab=dnb}
C {devices/lab_pin.sym} 1360 -160 0 0 {name=l30 sig_type=std_logic lab=dnb}
N 1420 -130 1420 -110 {lab=vss}
C {devices/lab_pin.sym} 1420 -110 1 0 {name=l31 sig_type=std_logic lab=vss}
N 1420 -160 1440 -160 {lab=vss}
C {devices/lab_pin.sym} 1440 -160 0 1 {name=l32 sig_type=std_logic lab=vss}
C {symbols/nfet_03v3.sym} 0 20 0 0 {name=MNS L=2u W=4u nf=1 m=1 model=nfet_03v3 spiceprefix=X ad=0.72p as=0.72p pd=8.36u ps=8.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 20 -10 20 -30 {lab=ns}
C {devices/lab_pin.sym} 20 -30 3 0 {name=l33 sig_type=std_logic lab=ns}
N -20 20 -40 20 {lab=vbncp}
C {devices/lab_pin.sym} -40 20 0 0 {name=l34 sig_type=std_logic lab=vbncp}
N 20 50 20 70 {lab=vss}
C {devices/lab_pin.sym} 20 70 1 0 {name=l35 sig_type=std_logic lab=vss}
N 20 20 40 20 {lab=vss}
C {devices/lab_pin.sym} 40 20 0 1 {name=l36 sig_type=std_logic lab=vss}
C {symbols/nfet_03v3.sym} 200 20 0 0 {name=MNSW1 L=0.28u W=2u nf=1 m=1 model=nfet_03v3 spiceprefix=X ad=0.36p as=0.36p pd=4.36u ps=4.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 220 -10 220 -30 {lab=vcp}
C {devices/lab_pin.sym} 220 -30 3 0 {name=l37 sig_type=std_logic lab=vcp}
N 180 20 160 20 {lab=upd}
C {devices/lab_pin.sym} 160 20 0 0 {name=l38 sig_type=std_logic lab=upd}
N 220 50 220 70 {lab=ns}
C {devices/lab_pin.sym} 220 70 1 0 {name=l39 sig_type=std_logic lab=ns}
N 220 20 240 20 {lab=vss}
C {devices/lab_pin.sym} 240 20 0 1 {name=l40 sig_type=std_logic lab=vss}
C {symbols/nfet_03v3.sym} 400 20 0 0 {name=MNSW2 L=0.28u W=2u nf=1 m=1 model=nfet_03v3 spiceprefix=X ad=0.36p as=0.36p pd=4.36u ps=4.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 420 -10 420 -30 {lab=vbuf}
C {devices/lab_pin.sym} 420 -30 3 0 {name=l41 sig_type=std_logic lab=vbuf}
N 380 20 360 20 {lab=upb}
C {devices/lab_pin.sym} 360 20 0 0 {name=l42 sig_type=std_logic lab=upb}
N 420 50 420 70 {lab=ns}
C {devices/lab_pin.sym} 420 70 1 0 {name=l43 sig_type=std_logic lab=ns}
N 420 20 440 20 {lab=vss}
C {devices/lab_pin.sym} 440 20 0 1 {name=l44 sig_type=std_logic lab=vss}
C {symbols/pfet_03v3.sym} 600 20 0 0 {name=MPS L=2u W=8u nf=2 m=1 model=pfet_03v3 spiceprefix=X ad=0.72p as=1.44p pd=8.36u ps=16.72u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 620 -10 620 -30 {lab=vdd}
C {devices/lab_pin.sym} 620 -30 3 0 {name=l45 sig_type=std_logic lab=vdd}
N 580 20 560 20 {lab=vbpcp}
C {devices/lab_pin.sym} 560 20 0 0 {name=l46 sig_type=std_logic lab=vbpcp}
N 620 50 620 70 {lab=ps}
C {devices/lab_pin.sym} 620 70 1 0 {name=l47 sig_type=std_logic lab=ps}
N 620 20 640 20 {lab=vdd}
C {devices/lab_pin.sym} 640 20 0 1 {name=l48 sig_type=std_logic lab=vdd}
C {symbols/pfet_03v3.sym} 800 20 0 0 {name=MPSW1 L=0.28u W=4u nf=1 m=1 model=pfet_03v3 spiceprefix=X ad=0.72p as=0.72p pd=8.36u ps=8.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 820 -10 820 -30 {lab=ps}
C {devices/lab_pin.sym} 820 -30 3 0 {name=l49 sig_type=std_logic lab=ps}
N 780 20 760 20 {lab=dnb}
C {devices/lab_pin.sym} 760 20 0 0 {name=l50 sig_type=std_logic lab=dnb}
N 820 50 820 70 {lab=vcp}
C {devices/lab_pin.sym} 820 70 1 0 {name=l51 sig_type=std_logic lab=vcp}
N 820 20 840 20 {lab=vdd}
C {devices/lab_pin.sym} 840 20 0 1 {name=l52 sig_type=std_logic lab=vdd}
C {symbols/pfet_03v3.sym} 1000 20 0 0 {name=MPSW2 L=0.28u W=4u nf=1 m=1 model=pfet_03v3 spiceprefix=X ad=0.72p as=0.72p pd=8.36u ps=8.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 1020 -10 1020 -30 {lab=ps}
C {devices/lab_pin.sym} 1020 -30 3 0 {name=l53 sig_type=std_logic lab=ps}
N 980 20 960 20 {lab=dnd}
C {devices/lab_pin.sym} 960 20 0 0 {name=l54 sig_type=std_logic lab=dnd}
N 1020 50 1020 70 {lab=vbuf}
C {devices/lab_pin.sym} 1020 70 1 0 {name=l55 sig_type=std_logic lab=vbuf}
N 1020 20 1040 20 {lab=vdd}
C {devices/lab_pin.sym} 1040 20 0 1 {name=l56 sig_type=std_logic lab=vdd}
C {symbols/nfet_03v3.sym} 1200 20 0 0 {name=MNO L=2u W=0.6u nf=1 m=1 model=nfet_03v3 spiceprefix=X ad=0.108p as=0.108p pd=1.56u ps=1.56u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 1220 -10 1220 -30 {lab=no}
C {devices/lab_pin.sym} 1220 -30 3 0 {name=l57 sig_type=std_logic lab=no}
N 1180 20 1160 20 {lab=vbncp}
C {devices/lab_pin.sym} 1160 20 0 0 {name=l58 sig_type=std_logic lab=vbncp}
N 1220 50 1220 70 {lab=vss}
C {devices/lab_pin.sym} 1220 70 1 0 {name=l59 sig_type=std_logic lab=vss}
N 1220 20 1240 20 {lab=vss}
C {devices/lab_pin.sym} 1240 20 0 1 {name=l60 sig_type=std_logic lab=vss}
C {symbols/nfet_03v3.sym} 1400 20 0 0 {name=MNOSW L=0.28u W=1u nf=1 m=1 model=nfet_03v3 spiceprefix=X ad=0.18p as=0.18p pd=2.36u ps=2.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 1420 -10 1420 -30 {lab=vcp}
C {devices/lab_pin.sym} 1420 -30 3 0 {name=l61 sig_type=std_logic lab=vcp}
N 1380 20 1360 20 {lab=cpoff}
C {devices/lab_pin.sym} 1360 20 0 0 {name=l62 sig_type=std_logic lab=cpoff}
N 1420 50 1420 70 {lab=no}
C {devices/lab_pin.sym} 1420 70 1 0 {name=l63 sig_type=std_logic lab=no}
N 1420 20 1440 20 {lab=vss}
C {devices/lab_pin.sym} 1440 20 0 1 {name=l64 sig_type=std_logic lab=vss}
C {symbols/nfet_03v3.sym} 0 200 0 0 {name=MU1 L=1u W=4u nf=1 m=1 model=nfet_03v3 spiceprefix=X ad=0.72p as=0.72p pd=8.36u ps=8.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 20 170 20 150 {lab=u1}
C {devices/lab_pin.sym} 20 150 3 0 {name=l65 sig_type=std_logic lab=u1}
N -20 200 -40 200 {lab=vcp}
C {devices/lab_pin.sym} -40 200 0 0 {name=l66 sig_type=std_logic lab=vcp}
N 20 230 20 250 {lab=ut}
C {devices/lab_pin.sym} 20 250 1 0 {name=l67 sig_type=std_logic lab=ut}
N 20 200 40 200 {lab=vss}
C {devices/lab_pin.sym} 40 200 0 1 {name=l68 sig_type=std_logic lab=vss}
C {symbols/nfet_03v3.sym} 200 200 0 0 {name=MU2 L=1u W=4u nf=1 m=1 model=nfet_03v3 spiceprefix=X ad=0.72p as=0.72p pd=8.36u ps=8.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 220 170 220 150 {lab=vbuf}
C {devices/lab_pin.sym} 220 150 3 0 {name=l69 sig_type=std_logic lab=vbuf}
N 180 200 160 200 {lab=vbuf}
C {devices/lab_pin.sym} 160 200 0 0 {name=l70 sig_type=std_logic lab=vbuf}
N 220 230 220 250 {lab=ut}
C {devices/lab_pin.sym} 220 250 1 0 {name=l71 sig_type=std_logic lab=ut}
N 220 200 240 200 {lab=vss}
C {devices/lab_pin.sym} 240 200 0 1 {name=l72 sig_type=std_logic lab=vss}
C {symbols/pfet_03v3.sym} 400 200 0 0 {name=MPU1 L=1u W=4u nf=1 m=1 model=pfet_03v3 spiceprefix=X ad=0.72p as=0.72p pd=8.36u ps=8.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 420 170 420 150 {lab=vdd}
C {devices/lab_pin.sym} 420 150 3 0 {name=l73 sig_type=std_logic lab=vdd}
N 380 200 360 200 {lab=u1}
C {devices/lab_pin.sym} 360 200 0 0 {name=l74 sig_type=std_logic lab=u1}
N 420 230 420 250 {lab=u1}
C {devices/lab_pin.sym} 420 250 1 0 {name=l75 sig_type=std_logic lab=u1}
N 420 200 440 200 {lab=vdd}
C {devices/lab_pin.sym} 440 200 0 1 {name=l76 sig_type=std_logic lab=vdd}
C {symbols/pfet_03v3.sym} 600 200 0 0 {name=MPU2 L=1u W=4u nf=1 m=1 model=pfet_03v3 spiceprefix=X ad=0.72p as=0.72p pd=8.36u ps=8.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 620 170 620 150 {lab=vdd}
C {devices/lab_pin.sym} 620 150 3 0 {name=l77 sig_type=std_logic lab=vdd}
N 580 200 560 200 {lab=u1}
C {devices/lab_pin.sym} 560 200 0 0 {name=l78 sig_type=std_logic lab=u1}
N 620 230 620 250 {lab=vbuf}
C {devices/lab_pin.sym} 620 250 1 0 {name=l79 sig_type=std_logic lab=vbuf}
N 620 200 640 200 {lab=vdd}
C {devices/lab_pin.sym} 640 200 0 1 {name=l80 sig_type=std_logic lab=vdd}
C {symbols/nfet_03v3.sym} 800 200 0 0 {name=MUT L=2u W=8u nf=2 m=1 model=nfet_03v3 spiceprefix=X ad=0.72p as=1.44p pd=8.36u ps=16.72u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 820 170 820 150 {lab=ut}
C {devices/lab_pin.sym} 820 150 3 0 {name=l81 sig_type=std_logic lab=ut}
N 780 200 760 200 {lab=vbncp}
C {devices/lab_pin.sym} 760 200 0 0 {name=l82 sig_type=std_logic lab=vbncp}
N 820 230 820 250 {lab=vss}
C {devices/lab_pin.sym} 820 250 1 0 {name=l83 sig_type=std_logic lab=vss}
N 820 200 840 200 {lab=vss}
C {devices/lab_pin.sym} 840 200 0 1 {name=l84 sig_type=std_logic lab=vss}
