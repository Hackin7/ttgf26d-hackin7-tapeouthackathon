#!/bin/bash
# Full analog macro flow: place & route, DRC, LVS, parasitic extraction.
set -e
cd "$(dirname "$0")"
python3 pnr.py
python3 drc.py build/hackin7_pll_analog.gds hackin7_pll_analog
python3 lvs.py
mkdir -p build/pex
(cd build/pex && PDK_ROOT=${PDK_ROOT:-/root/pdk} GDS=$PWD/../hackin7_pll_analog_pex.gds TOP=hackin7_pll_analog \
  OUT=$PWD/hackin7_pll_analog_pex.spice PEX=1 magic -dnull -noconsole \
  -rcfile ${PDK_ROOT:-/root/pdk}/gf180mcuD/libs.tech/magic/gf180mcuD.magicrc ../../extract.tcl > magic.log 2>&1)
echo "PEX netlist: build/pex/hackin7_pll_analog_pex.spice"
# views used by the Tiny Tapeout top-level flow (src/config.json MACROS)
OUT=../../macros/hackin7_pll_analog
mkdir -p $OUT
cp build/hackin7_pll_analog.gds build/hackin7_pll_analog.lef $OUT/
echo "copied views to macros/hackin7_pll_analog"
