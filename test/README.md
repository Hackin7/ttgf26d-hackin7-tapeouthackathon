# Sample testbench for a Tiny Tapeout project

This is a sample testbench for a Tiny Tapeout project. It uses [cocotb](https://docs.cocotb.org/en/stable/) to drive the DUT and check the outputs.
See below to get started or for more information, check the [website](https://tinytapeout.com/hdl/testing/).

## Setting up

1. Edit [Makefile](Makefile) and modify `PROJECT_SOURCES` to point to your Verilog files.
2. Edit [tb.v](tb.v) and replace `tt_um_example` with your module name.

## How to run

To run the RTL simulation:

```sh
make -B
```

To run gatelevel simulation, first harden your project and copy `../runs/wokwi/results/final/verilog/gl/{your_module_name}.v` to `gate_level_netlist.v`.

Then run:

```sh
make -B GATES=yes
```

If you wish to save the waveform in VCD format instead of FST format, edit tb.v to use `$dumpfile("tb.vcd");` and then run:

```sh
make -B FST=
```

This will generate `tb.vcd` instead of `tb.fst`.

## hackin7_pll_dig unit test

The fast digital hard macro (`src/pll_dig.v`, module `hackin7_pll_dig`) has its own testbench with an ideal
ckv clock (feedback divider, SDM, PFD, force, clock-channel division / PHASE after SYNC / EN static):

```sh
make -f Makefile.pll_dig
python -m cocotb_tools.check_results results_pll_dig.xml
```

The system test (`make`) simulates the TT top together with both hard macros: `src/pll_dig.v` (RTL) and
`pll_analog_model.v` (real-number model of `hackin7_pll_analog`: charge pump, loop filter, VCO, /2).
`make DUMP_ALL=1` also dumps the macro internals.

## How to view the waveform file

Using GTKWave

```sh
gtkwave tb.fst tb.gtkw
```

Using Surfer

```sh
surfer tb.fst
```
