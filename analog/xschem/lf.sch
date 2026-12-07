v {xschem version=3.4.4 file_version=1.2}
G {}
K {}
V {}
S {}
E {}
T {lf -- generated from analog/scripts/pll_design.py} -100 -260 0 0 0.6 0.6 {}
C {devices/iopin.sym} -300 -160 0 0 {name=p0 lab=vdd}
C {devices/iopin.sym} -300 -130 0 0 {name=p1 lab=vss}
C {devices/ipin.sym} -300 -100 0 0 {name=p2 lab=en}
C {devices/ipin.sym} -300 -70 0 0 {name=p3 lab=vclg}
C {devices/opin.sym} -300 -40 0 1 {name=p4 lab=vcp}
C {devices/opin.sym} -300 -10 0 1 {name=p5 lab=vcv}
C {symbols/ppolyf_u_1k.sym} 0 -160 0 0 {name=R10 W=1u L=10u model=ppolyf_u_1k spiceprefix=X m=1}
N 0 -130 0 -110 {lab=vcp}
C {devices/lab_pin.sym} 0 -110 1 0 {name=l1 sig_type=std_logic lab=vcp}
N 0 -190 0 -210 {lab=r1_1}
C {devices/lab_pin.sym} 0 -210 3 0 {name=l2 sig_type=std_logic lab=r1_1}
N -20 -160 -40 -160 {lab=vdd}
C {devices/lab_pin.sym} -40 -160 0 0 {name=l3 sig_type=std_logic lab=vdd}
C {symbols/ppolyf_u_1k.sym} 200 -160 0 0 {name=R11 W=1u L=10u model=ppolyf_u_1k spiceprefix=X m=1}
N 200 -130 200 -110 {lab=r1_1}
C {devices/lab_pin.sym} 200 -110 1 0 {name=l4 sig_type=std_logic lab=r1_1}
N 200 -190 200 -210 {lab=r1_2}
C {devices/lab_pin.sym} 200 -210 3 0 {name=l5 sig_type=std_logic lab=r1_2}
N 180 -160 160 -160 {lab=vdd}
C {devices/lab_pin.sym} 160 -160 0 0 {name=l6 sig_type=std_logic lab=vdd}
C {symbols/ppolyf_u_1k.sym} 400 -160 0 0 {name=R12 W=1u L=10u model=ppolyf_u_1k spiceprefix=X m=1}
N 400 -130 400 -110 {lab=r1_2}
C {devices/lab_pin.sym} 400 -110 1 0 {name=l7 sig_type=std_logic lab=r1_2}
N 400 -190 400 -210 {lab=r1_3}
C {devices/lab_pin.sym} 400 -210 3 0 {name=l8 sig_type=std_logic lab=r1_3}
N 380 -160 360 -160 {lab=vdd}
C {devices/lab_pin.sym} 360 -160 0 0 {name=l9 sig_type=std_logic lab=vdd}
C {symbols/ppolyf_u_1k.sym} 600 -160 0 0 {name=R13 W=1u L=10u model=ppolyf_u_1k spiceprefix=X m=1}
N 600 -130 600 -110 {lab=r1_3}
C {devices/lab_pin.sym} 600 -110 1 0 {name=l10 sig_type=std_logic lab=r1_3}
N 600 -190 600 -210 {lab=r1m}
C {devices/lab_pin.sym} 600 -210 3 0 {name=l11 sig_type=std_logic lab=r1m}
N 580 -160 560 -160 {lab=vdd}
C {devices/lab_pin.sym} 560 -160 0 0 {name=l12 sig_type=std_logic lab=vdd}
C {symbols/ppolyf_u_1k.sym} 800 -160 0 0 {name=R30 W=1u L=10u model=ppolyf_u_1k spiceprefix=X m=1}
N 800 -130 800 -110 {lab=vcp}
C {devices/lab_pin.sym} 800 -110 1 0 {name=l13 sig_type=std_logic lab=vcp}
N 800 -190 800 -210 {lab=r3_1}
C {devices/lab_pin.sym} 800 -210 3 0 {name=l14 sig_type=std_logic lab=r3_1}
N 780 -160 760 -160 {lab=vdd}
C {devices/lab_pin.sym} 760 -160 0 0 {name=l15 sig_type=std_logic lab=vdd}
C {symbols/ppolyf_u_1k.sym} 1000 -160 0 0 {name=R31 W=1u L=10u model=ppolyf_u_1k spiceprefix=X m=1}
N 1000 -130 1000 -110 {lab=r3_1}
C {devices/lab_pin.sym} 1000 -110 1 0 {name=l16 sig_type=std_logic lab=r3_1}
N 1000 -190 1000 -210 {lab=vcv}
C {devices/lab_pin.sym} 1000 -210 3 0 {name=l17 sig_type=std_logic lab=vcv}
N 980 -160 960 -160 {lab=vdd}
C {devices/lab_pin.sym} 960 -160 0 0 {name=l18 sig_type=std_logic lab=vdd}
C {symbols/pfet_03v3.sym} 0 20 0 0 {name=MC1 L=10u W=11.7u nf=1 m=44 model=pfet_03v3 spiceprefix=X ad=2.106p as=2.106p pd=23.76u ps=23.76u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 20 -10 20 -30 {lab=vdd}
C {devices/lab_pin.sym} 20 -30 3 0 {name=l19 sig_type=std_logic lab=vdd}
N -20 20 -40 20 {lab=r1m}
C {devices/lab_pin.sym} -40 20 0 0 {name=l20 sig_type=std_logic lab=r1m}
N 20 50 20 70 {lab=vdd}
C {devices/lab_pin.sym} 20 70 1 0 {name=l21 sig_type=std_logic lab=vdd}
N 20 20 40 20 {lab=vdd}
C {devices/lab_pin.sym} 40 20 0 1 {name=l22 sig_type=std_logic lab=vdd}
C {symbols/pfet_03v3.sym} 200 20 0 0 {name=MC2 L=10u W=11.7u nf=1 m=5 model=pfet_03v3 spiceprefix=X ad=2.106p as=2.106p pd=23.76u ps=23.76u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 220 -10 220 -30 {lab=vdd}
C {devices/lab_pin.sym} 220 -30 3 0 {name=l23 sig_type=std_logic lab=vdd}
N 180 20 160 20 {lab=vcp}
C {devices/lab_pin.sym} 160 20 0 0 {name=l24 sig_type=std_logic lab=vcp}
N 220 50 220 70 {lab=vdd}
C {devices/lab_pin.sym} 220 70 1 0 {name=l25 sig_type=std_logic lab=vdd}
N 220 20 240 20 {lab=vdd}
C {devices/lab_pin.sym} 240 20 0 1 {name=l26 sig_type=std_logic lab=vdd}
C {symbols/pfet_03v3.sym} 400 20 0 0 {name=MC3 L=4u W=11.7u nf=1 m=1 model=pfet_03v3 spiceprefix=X ad=2.106p as=2.106p pd=23.76u ps=23.76u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 420 -10 420 -30 {lab=vdd}
C {devices/lab_pin.sym} 420 -30 3 0 {name=l27 sig_type=std_logic lab=vdd}
N 380 20 360 20 {lab=vcv}
C {devices/lab_pin.sym} 360 20 0 0 {name=l28 sig_type=std_logic lab=vcv}
N 420 50 420 70 {lab=vdd}
C {devices/lab_pin.sym} 420 70 1 0 {name=l29 sig_type=std_logic lab=vdd}
N 420 20 440 20 {lab=vdd}
C {devices/lab_pin.sym} 440 20 0 1 {name=l30 sig_type=std_logic lab=vdd}
C {symbols/pfet_03v3.sym} 600 20 0 0 {name=MRSTA L=0.28u W=2u nf=1 m=1 model=pfet_03v3 spiceprefix=X ad=0.36p as=0.36p pd=4.36u ps=4.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 620 -10 620 -30 {lab=vdd}
C {devices/lab_pin.sym} 620 -30 3 0 {name=l31 sig_type=std_logic lab=vdd}
N 580 20 560 20 {lab=en}
C {devices/lab_pin.sym} 560 20 0 0 {name=l32 sig_type=std_logic lab=en}
N 620 50 620 70 {lab=vcp}
C {devices/lab_pin.sym} 620 70 1 0 {name=l33 sig_type=std_logic lab=vcp}
N 620 20 640 20 {lab=vdd}
C {devices/lab_pin.sym} 640 20 0 1 {name=l34 sig_type=std_logic lab=vdd}
C {symbols/pfet_03v3.sym} 800 20 0 0 {name=MRSTB L=0.28u W=2u nf=1 m=1 model=pfet_03v3 spiceprefix=X ad=0.36p as=0.36p pd=4.36u ps=4.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 820 -10 820 -30 {lab=vdd}
C {devices/lab_pin.sym} 820 -30 3 0 {name=l35 sig_type=std_logic lab=vdd}
N 780 20 760 20 {lab=en}
C {devices/lab_pin.sym} 760 20 0 0 {name=l36 sig_type=std_logic lab=en}
N 820 50 820 70 {lab=vcv}
C {devices/lab_pin.sym} 820 70 1 0 {name=l37 sig_type=std_logic lab=vcv}
N 820 20 840 20 {lab=vdd}
C {devices/lab_pin.sym} 840 20 0 1 {name=l38 sig_type=std_logic lab=vdd}
C {symbols/nfet_03v3.sym} 1000 20 0 0 {name=MCL L=1u W=2u nf=1 m=1 model=nfet_03v3 spiceprefix=X ad=0.36p as=0.36p pd=4.36u ps=4.36u nrd=0 nrs=0 sa=0 sb=0 sd=0}
N 1020 -10 1020 -30 {lab=vdd}
C {devices/lab_pin.sym} 1020 -30 3 0 {name=l39 sig_type=std_logic lab=vdd}
N 980 20 960 20 {lab=vclg}
C {devices/lab_pin.sym} 960 20 0 0 {name=l40 sig_type=std_logic lab=vclg}
N 1020 50 1020 70 {lab=vcv}
C {devices/lab_pin.sym} 1020 70 1 0 {name=l41 sig_type=std_logic lab=vcv}
N 1020 20 1040 20 {lab=vss}
C {devices/lab_pin.sym} 1040 20 0 1 {name=l42 sig_type=std_logic lab=vss}
