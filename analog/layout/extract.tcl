# usage: magic -dnull -noconsole -rcfile $PDK_ROOT/gf180mcuD/libs.tech/magic/gf180mcuD.magicrc extract.tcl
# env: GDS, TOP, OUT (spice).  All subcells are flattened on read (gds flatglob *).
set gds $::env(GDS)
set top $::env(TOP)
set out $::env(OUT)
gds flatglob *
gds read $gds
load $top
select top cell
extract do local
extract no capacitance
extract no resistance
extract all
ext2spice lvs
ext2spice -o $out
quit -noprompt
