v {xschem version=3.4.4 file_version=1.2}
G {}
K {}
V {}
S {}
E {}
T {vco -- generated from analog/scripts/pll_design.py} -100 -260 0 0 0.6 0.6 {}
C {devices/iopin.sym} -300 -160 0 0 {name=p0 lab=vdd}
C {devices/iopin.sym} -300 -130 0 0 {name=p1 lab=vss}
C {devices/ipin.sym} -300 -100 0 0 {name=p2 lab=vc}
C {devices/ipin.sym} -300 -70 0 0 {name=p3 lab=b0}
C {devices/ipin.sym} -300 -40 0 0 {name=p4 lab=b1}
C {devices/ipin.sym} -300 -10 0 0 {name=p5 lab=enb}
C {devices/opin.sym} -300 20 0 1 {name=p6 lab=p0}
C {devices/opin.sym} -300 50 0 1 {name=p7 lab=n0}
C {devices/ipin.sym} -300 80 0 0 {name=p8 lab=vbn}
C {vco_bias.sym} 200 -40 0 0 {name=XB}
N 80 -80.0 60 -80.0 {lab=vdd}
C {devices/lab_pin.sym} 60 -80.0 0 0 {name=l1 sig_type=std_logic lab=vdd}
N 80 -60.0 60 -60.0 {lab=vss}
C {devices/lab_pin.sym} 60 -60.0 0 0 {name=l2 sig_type=std_logic lab=vss}
N 80 -40.0 60 -40.0 {lab=vc}
C {devices/lab_pin.sym} 60 -40.0 0 0 {name=l3 sig_type=std_logic lab=vc}
N 80 -20.0 60 -20.0 {lab=vbn}
C {devices/lab_pin.sym} 60 -20.0 0 0 {name=l4 sig_type=std_logic lab=vbn}
N 80 0.0 60 0.0 {lab=enb}
C {devices/lab_pin.sym} 60 0.0 0 0 {name=l5 sig_type=std_logic lab=enb}
C {vco_dcell.sym} 700 -40 0 0 {name=X0}
N 580 -110.0 560 -110.0 {lab=vdd}
C {devices/lab_pin.sym} 560 -110.0 0 0 {name=l6 sig_type=std_logic lab=vdd}
N 580 -90.0 560 -90.0 {lab=vss}
C {devices/lab_pin.sym} 560 -90.0 0 0 {name=l7 sig_type=std_logic lab=vss}
N 580 -70.0 560 -70.0 {lab=p0}
C {devices/lab_pin.sym} 560 -70.0 0 0 {name=l8 sig_type=std_logic lab=p0}
N 580 -50.0 560 -50.0 {lab=n0}
C {devices/lab_pin.sym} 560 -50.0 0 0 {name=l9 sig_type=std_logic lab=n0}
N 820 -110.0 840 -110.0 {lab=p1}
C {devices/lab_pin.sym} 840 -110.0 0 1 {name=l10 sig_type=std_logic lab=p1}
N 820 -90.0 840 -90.0 {lab=n1}
C {devices/lab_pin.sym} 840 -90.0 0 1 {name=l11 sig_type=std_logic lab=n1}
N 580 -30.0 560 -30.0 {lab=vbn}
C {devices/lab_pin.sym} 560 -30.0 0 0 {name=l12 sig_type=std_logic lab=vbn}
N 580 -10.0 560 -10.0 {lab=vc}
C {devices/lab_pin.sym} 560 -10.0 0 0 {name=l13 sig_type=std_logic lab=vc}
N 580 10.0 560 10.0 {lab=b0}
C {devices/lab_pin.sym} 560 10.0 0 0 {name=l14 sig_type=std_logic lab=b0}
N 580 30.0 560 30.0 {lab=b1}
C {devices/lab_pin.sym} 560 30.0 0 0 {name=l15 sig_type=std_logic lab=b1}
C {vco_dcell.sym} 1200 -40 0 0 {name=X1}
N 1080 -110.0 1060 -110.0 {lab=vdd}
C {devices/lab_pin.sym} 1060 -110.0 0 0 {name=l16 sig_type=std_logic lab=vdd}
N 1080 -90.0 1060 -90.0 {lab=vss}
C {devices/lab_pin.sym} 1060 -90.0 0 0 {name=l17 sig_type=std_logic lab=vss}
N 1080 -70.0 1060 -70.0 {lab=p1}
C {devices/lab_pin.sym} 1060 -70.0 0 0 {name=l18 sig_type=std_logic lab=p1}
N 1080 -50.0 1060 -50.0 {lab=n1}
C {devices/lab_pin.sym} 1060 -50.0 0 0 {name=l19 sig_type=std_logic lab=n1}
N 1320 -110.0 1340 -110.0 {lab=p2}
C {devices/lab_pin.sym} 1340 -110.0 0 1 {name=l20 sig_type=std_logic lab=p2}
N 1320 -90.0 1340 -90.0 {lab=n2}
C {devices/lab_pin.sym} 1340 -90.0 0 1 {name=l21 sig_type=std_logic lab=n2}
N 1080 -30.0 1060 -30.0 {lab=vbn}
C {devices/lab_pin.sym} 1060 -30.0 0 0 {name=l22 sig_type=std_logic lab=vbn}
N 1080 -10.0 1060 -10.0 {lab=vc}
C {devices/lab_pin.sym} 1060 -10.0 0 0 {name=l23 sig_type=std_logic lab=vc}
N 1080 10.0 1060 10.0 {lab=b0}
C {devices/lab_pin.sym} 1060 10.0 0 0 {name=l24 sig_type=std_logic lab=b0}
N 1080 30.0 1060 30.0 {lab=b1}
C {devices/lab_pin.sym} 1060 30.0 0 0 {name=l25 sig_type=std_logic lab=b1}
C {vco_dcell.sym} 200 380 0 0 {name=X2}
N 80 310.0 60 310.0 {lab=vdd}
C {devices/lab_pin.sym} 60 310.0 0 0 {name=l26 sig_type=std_logic lab=vdd}
N 80 330.0 60 330.0 {lab=vss}
C {devices/lab_pin.sym} 60 330.0 0 0 {name=l27 sig_type=std_logic lab=vss}
N 80 350.0 60 350.0 {lab=p2}
C {devices/lab_pin.sym} 60 350.0 0 0 {name=l28 sig_type=std_logic lab=p2}
N 80 370.0 60 370.0 {lab=n2}
C {devices/lab_pin.sym} 60 370.0 0 0 {name=l29 sig_type=std_logic lab=n2}
N 320 310.0 340 310.0 {lab=p3}
C {devices/lab_pin.sym} 340 310.0 0 1 {name=l30 sig_type=std_logic lab=p3}
N 320 330.0 340 330.0 {lab=n3}
C {devices/lab_pin.sym} 340 330.0 0 1 {name=l31 sig_type=std_logic lab=n3}
N 80 390.0 60 390.0 {lab=vbn}
C {devices/lab_pin.sym} 60 390.0 0 0 {name=l32 sig_type=std_logic lab=vbn}
N 80 410.0 60 410.0 {lab=vc}
C {devices/lab_pin.sym} 60 410.0 0 0 {name=l33 sig_type=std_logic lab=vc}
N 80 430.0 60 430.0 {lab=b0}
C {devices/lab_pin.sym} 60 430.0 0 0 {name=l34 sig_type=std_logic lab=b0}
N 80 450.0 60 450.0 {lab=b1}
C {devices/lab_pin.sym} 60 450.0 0 0 {name=l35 sig_type=std_logic lab=b1}
C {vco_dcell.sym} 700 380 0 0 {name=X3}
N 580 310.0 560 310.0 {lab=vdd}
C {devices/lab_pin.sym} 560 310.0 0 0 {name=l36 sig_type=std_logic lab=vdd}
N 580 330.0 560 330.0 {lab=vss}
C {devices/lab_pin.sym} 560 330.0 0 0 {name=l37 sig_type=std_logic lab=vss}
N 580 350.0 560 350.0 {lab=p3}
C {devices/lab_pin.sym} 560 350.0 0 0 {name=l38 sig_type=std_logic lab=p3}
N 580 370.0 560 370.0 {lab=n3}
C {devices/lab_pin.sym} 560 370.0 0 0 {name=l39 sig_type=std_logic lab=n3}
N 820 310.0 840 310.0 {lab=n0}
C {devices/lab_pin.sym} 840 310.0 0 1 {name=l40 sig_type=std_logic lab=n0}
N 820 330.0 840 330.0 {lab=p0}
C {devices/lab_pin.sym} 840 330.0 0 1 {name=l41 sig_type=std_logic lab=p0}
N 580 390.0 560 390.0 {lab=vbn}
C {devices/lab_pin.sym} 560 390.0 0 0 {name=l42 sig_type=std_logic lab=vbn}
N 580 410.0 560 410.0 {lab=vc}
C {devices/lab_pin.sym} 560 410.0 0 0 {name=l43 sig_type=std_logic lab=vc}
N 580 430.0 560 430.0 {lab=b0}
C {devices/lab_pin.sym} 560 430.0 0 0 {name=l44 sig_type=std_logic lab=b0}
N 580 450.0 560 450.0 {lab=b1}
C {devices/lab_pin.sym} 560 450.0 0 0 {name=l45 sig_type=std_logic lab=b1}
