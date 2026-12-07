# =============================================================================
# pll_dig.sdc - timing constraints for pll_dig (fast digital part of pll_core)
# Cells: gf180mcu_as_sc_mcu7t3v3 (3.3 V), CKV up to 1.2 GHz (constrained at 0.8 ns).
#
# Clock structure (see src/pll_dig.v):
#   ckv     primary, VCO clock                            -> DMP, FB retiming, output divider
#   pre     generated, Q of DMP flop "p" (net "pre")      -> pulse-swallow counters
#           = ckv/4 (MC=0) or ckv/5 (MC=1); /4 is the worst case
#   fbclk   generated, Q of PRE flop "first" (net "fbclk")-> sigma-delta modulator
#           high for one PRE period, period P >= 3 PRE periods (N >= 12)
# The clock-source flops "p" and "first" drive clock pins only; separate data copies
# ("a" in the DMP, "first_d" for the FB retimer) carry the same timing as data, so no
# clock net is used as data.
#   ref_clk primary, reference                            -> PFD only (asynchronous)
#
# Net names: the generated-clock source nets "pre" and "fbclk" and the register
# "u_odiv.hi" carry (* keep *) in the RTL, so a flattened yosys netlist keeps these
# names (cell instances themselves are renamed _NNN_). If your flow renames nets,
# adapt the patterns below and check with report_clock_properties / report_checks.
# =============================================================================

# driver (output) pin of a net in the flattened netlist
proc pll_drv_pin {net} {
    return [get_pins -of_objects [get_nets $net] -filter "direction == output"]
}

set CKV_PERIOD 0.8
set REF_PERIOD 20.0

# ----------------------------------------------------------------------------
# Clocks
# ----------------------------------------------------------------------------
create_clock -name ckv     -period $CKV_PERIOD [get_ports ckv]
create_clock -name ref_clk -period $REF_PERIOD [get_ports ref_clk]

create_generated_clock -name pre -source [get_ports ckv] -divide_by 4 \
    [pll_drv_pin pre]

# rises at a PRE rising edge, falls one PRE period later, repeats after 3 PRE periods
create_generated_clock -name fbclk -source [pll_drv_pin pre] -edges {1 3 7} \
    [pll_drv_pin fbclk]

set_clock_uncertainty 0.05 [get_clocks ckv]
set_clock_uncertainty 0.10 [get_clocks {pre fbclk}]
set_clock_uncertainty 0.20 [get_clocks ref_clk]

# The reference is asynchronous to the VCO domains. Only the PFD "up" flop is
# clocked by ref_clk (D = 1), so there are no real data paths between the groups.
set_clock_groups -asynchronous -group [get_clocks ref_clk] -group [get_clocks {ckv pre fbclk}]

# ----------------------------------------------------------------------------
# Multicycle paths (synchronous, deterministic sampling points)
# ----------------------------------------------------------------------------
# PRE -> ckv: MC (pulse-swallow counter -> DMP flop c) and the frame flag
# (first_d -> FB retiming flop) are sampled only on the ckv edge on which the DMP
# leaves state 010, i.e. 3 ckv edges after the PRE edge that launched them.
# Budget: PRE clock-tree insertion + clk->q + 1 gate within 3 * 0.8 ns.
set_multicycle_path -setup 3 -from [get_clocks pre] -to [get_clocks ckv]
set_multicycle_path -hold  2 -from [get_clocks pre] -to [get_clocks ckv]

# fbclk -> PRE: P-1 / S (u_sdm.p_load / s_load) are registered on the frame-start
# edge and only used at the next frame start, >= 3 PRE cycles later.
set_multicycle_path -setup 3 -from [get_clocks fbclk] -to [get_clocks pre]
set_multicycle_path -hold  2 -from [get_clocks fbclk] -to [get_clocks pre]

# Output divider: bits 4..15 (u_odiv.hi) only change when the registered carry e4
# is 1, i.e. once every 16 ckv cycles -> the 12-bit incrementer hi -> hi is a
# 16-cycle path. The e4 -> hi (MUX2 select) path stays single-cycle.
set ODIV_HI [get_cells -of_objects [pll_drv_pin {u_odiv.hi*}]]
set_multicycle_path -setup 16 -from $ODIV_HI -to $ODIV_HI
set_multicycle_path -hold  15 -from $ODIV_HI -to $ODIV_HI

# ----------------------------------------------------------------------------
# Quasi-static / asynchronous inputs
# ----------------------------------------------------------------------------
# Configuration: n_int/n_frac/sdm_* are captured in the fbclk domain only >= 2
# fbclk cycles after cfg_toggle changed (data stable long before).
# div_sel: static; a change may produce one short ck_out pulse.
set_false_path -from [get_ports {n_int[*] n_frac[*] sdm_order[*] sdm_dither div_sel[*]}]
# cfg_toggle: 2-flop synchronizer in the fbclk domain
set_false_path -from [get_ports cfg_toggle]
# rst_n: asynchronous assert, de-assert synchronized per domain (pll_rst_sync).
# Recovery/removal from the synchronizer outputs are timed normally.
set_false_path -from [get_ports rst_n]

# ----------------------------------------------------------------------------
# Outputs
# ----------------------------------------------------------------------------
# up/dn: asynchronous PFD outputs to the charge pump.
# ck_out/ck_mon/fb_mon: clocks leaving the macro (only their own jitter matters).
set_false_path -to [get_ports {up dn ck_out ck_mon fb_mon}]

# The behavioral PFD (pll_pfd) has an asynchronous reset loop (up & dn -> RN).
# When it is replaced by explicit cells, break that loop explicitly, e.g.
#   set_disable_timing [get_cells <pfd_reset_and_gate>]
# and leave the PFD out of the clock-tree (fb_rt drives the dn flop clock pin).
