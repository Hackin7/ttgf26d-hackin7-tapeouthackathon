# =============================================================================
# project.sdc - timing constraints of the Tiny Tapeout top level (src/project.v)
#
# LibreLane's default constraints (clock on CLOCK_PORT, I/O delays, loads, derating)
# plus multicycle exceptions for the frequency counter / lock evaluation:
#
#   - The lock evaluation (lock, good1, ab_band, ab_cnt, rc_cnt, rec_active) samples
#     FCNT and the expected value (from N_INT, FRAC, CTRL, TOL)
#     4 clk cycles after FCNT was updated (upd in project.v). FCNT is held for the whole
#     gate window (>= 1024 cycles), and every I2C write to CTRL / N_INT / FRAC / LOOP /
#     GATE / TOL / CFG2 and every cfg_toggle flip (a pin-mode N_INT / REF_DBL change
#     comes with one) restart the evaluation (ev cleared, window discarded), so these paths
#     have 4 cycles.
#   - GATE and REF_DBL (CTRL[5]) set the gate window and the
#     counter increment. A change restarts and discards the current window, so the
#     counter may settle for a few cycles.
#
# Net names: the register nets keep their RTL names in the flattened netlist (the
# flip-flop instances are renamed); a pattern without a match leaves the path at one
# cycle (pessimistic).
# =============================================================================

source $::env(SCRIPTS_DIR)/base.sdc

# flip-flops driving the given nets (OpenSTA objects)
proc hk_regs {patterns} {
    set cells {}
    foreach p $patterns {
        foreach net [get_nets -quiet $p] {
            foreach pin [get_pins -quiet -of_objects $net -filter "direction == output"] {
                foreach c [get_cells -of_objects $pin] { lappend cells $c }
            }
        }
    }
    return $cells
}

set hk_cfg  [hk_regs {fcnt[*] nint[*] frac[*] ctrl[*] tol[*] gate[*]}]
set hk_eval [hk_regs {lock good1 ab_band[*] ab_cnt[*] rc_cnt rec_active}]
set hk_gate [hk_regs {gate[*] ctrl[*]}]
set hk_cnt  [hk_regs {elo[*] ehi[*] ecy fcnt[*]}]

# (written out, not in a proc: OpenSTA's read_sdc rejects set_multicycle_path inside one)
if {[llength $hk_cfg] && [llength $hk_eval]} {
    set_multicycle_path -setup 4 -from $hk_cfg -to $hk_eval
    set_multicycle_path -hold 3 -from $hk_cfg -to $hk_eval
}
if {[llength $hk_gate] && [llength $hk_cnt]} {
    set_multicycle_path -setup 4 -from $hk_gate -to $hk_cnt
    set_multicycle_path -hold 3 -from $hk_gate -to $hk_cnt
}

puts "\[INFO] project.sdc: [llength $hk_cfg] config/FCNT flops -> [llength $hk_eval] evaluation flops,\
      [llength $hk_gate] GATE/CTRL flops -> [llength $hk_cnt] counter flops (4-cycle multicycle)"
