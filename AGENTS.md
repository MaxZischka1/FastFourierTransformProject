# AGENTS.md

A 16-point streaming FFT spectrum analyzer in SystemVerilog. It reads an MCP3201 ADC over SPI and shows FFT bins 1–8 as bars on an 8x8 LED matrix. The current target is an iCE40UP5K, built with yosys, nextpnr-ice40 and icepack. The same RTL builds at N=1024 for an Arty A7-100T with openXC7. The testbenches are Verilator C++.

Folders that need more care have their own `AGENTS.md`: `rtl/fft/` (the verified FFT core), `sim/` (testbench conventions) and `boards/` (pins and hardware). Interface contracts, latencies and number formats are in `docs/architecture.md`. Known problems and the prioritized backlog are in `docs/review.md`.

## Layout

```
rtl/top.sv            board top: clock, 2FF synchronizers, input conditioning, block wiring
rtl/frontend/         adcSpi.sv (MCP3201 SPI master), fifo.sv (frame buffer, bursts N samples)
rtl/fft/              TopLevel.sv (the FFT), SDFCell*.sv, DelayLine.sv, dataAdder.sv, MUX2.sv, Cell1BFU.sv, twiddle{RE,IM}.hex
rtl/fft/ice40/        SBM16.sv (twiddle multiply on 4 SB_MAC16)
rtl/fft/xilinx/       DSP48Mult.sv (twiddle multiply on 4 DSP48E1)
rtl/display/          magToBin.sv (|X|/16), ledDriver.sv (bars, decay, peak hold, row scan)
sim/                  tb_<module>.cpp per unit, verilatorTB.{h,cpp} harness, vectors/inputs{RE,IM}.hex
formal/               formal_magToBin.sv (BMC and induction proof of the magToBin root, run with yosys-smtbmc)
scripts/              twiddleGen.py, inputsGen.py, magGen.py (golden fftOut*.hex for tb_magToBin)
boards/ice40up5k/     pins.pcf, top.bin (the shipped bitstream)
boards/arty_a7/       arty.xdc, ledTest.sv (LED matrix bring-up), openxc7_blink/ (toolchain smoke test)
docs/                 architecture.md, review.md
build/                everything generated (gitignored). make clean removes it.
```

## Signal chain

```
adcSpi -> fifo (burst of N) -> TopLevel (log2 N SDF stages) -> magToBin -> ledDriver -> colOut/rowOut
```

| File | Role |
|---|---|
| `rtl/top.sv` | Board top. On iCE40 it makes `clk` with `SB_HFOSC` (48 MHz / 2 = 24 MHz). Under `VERILATOR`, `clk` is a port. It also holds the 2FF synchronizers for `resetN`, `startTrans` and `boost`. |
| `rtl/frontend/adcSpi.sv` | MCP3201 SPI master FSM. Each conversion is 16 sclk periods of `internalCount = 187` clocks, which gives 8 kSPS at 24 MHz. |
| `rtl/frontend/fifo.sv` | Collects N samples, then bursts them out with `valid` held high for N back-to-back clocks. |
| `rtl/fft/TopLevel.sv` | The FFT: `SDFCell` size N, N/2, ... 4, then `SDFCell0` size 2. Output is bit-reversed. |
| `rtl/fft/SDFCell.sv`, `SDFCell0.sv` | Single-path delay-feedback radix-2 stage, built from `MUX2`, `DelayLine` and `dataAdder` (each add/sub does `>>1`). |
| `rtl/fft/ice40/SBM16.sv` | Complex twiddle multiply using 4 `SB_MAC16` DSPs. Latency is 2 clocks, Q1.15, and twiddles come from `twiddleRE/IM.hex`. |
| `rtl/fft/xilinx/DSP48Mult.sv` | The same multiply on 4 `DSP48E1`, selected by `xilinx=1`. It loads `twiddleRE<N>.hex` when N > 16. |
| `rtl/fft/Cell1BFU.sv` | The size-4 stage's multiply by `-j`, with no DSP. |
| `rtl/display/magToBin.sv` | Exact magnitude `sqrt(re² + im²)` (12-bit squares, 2-stage integer square root) in a 5-clock pipeline. Outputs `|X|/16`, saturating to `0xFF` at `|X| >= 2048`. |
| `rtl/display/ledDriver.sv` | Audio bars: sums `magIn²` per column over a frame, then shows `log2(energy)/2 + 1` LEDs (6 dB per LED, max 8). Each column keeps a 5-bit level in 1.5 dB steps (LEDs = `(level+3)>>2`): attack is instant at frame end, then a `decayDiv` timer glides it down to the latest frame's level, and a peak-hold dot (`peakDiv`, `peakHold`) falls one LED per tick. Columns are octave bands for N >= 512 (at N=1024: bins 4-7, 8-15, ..., 128-255, then the top octave split into 256-359 and 360-511, i.e. 31 Hz to 4 kHz), and N/16 linear bins otherwise (one bin each at N=16). Scans the rows (one-hot `rowOut`, `colOut` selects the lit columns) using a `readDivCount` divider and blanks between rows. |
| `scripts/*Gen.py` | `twiddleGen.py` writes the N=1024 twiddle ROM (not the tracked N=16 one, see `rtl/fft/AGENTS.md`), `inputsGen.py` writes test stimulus, and `magGen.py` writes the golden `fftOut*.hex` file for `tb_magToBin`. They write into the current directory. Dependencies are in `scripts/requirements.txt`. |
| `sim/verilatorTB.{h,cpp}` | Shared TB harness (`tick`, `setup`, `finish`). A TB passes when it prints `PassedTB` and exits 0. |

## Commands

Run make from the repo root. `make help` lists every target.

```sh
make test               # the regression: every unit sim, sim_top and lint_top, one PASS/FAIL line each
make test_all           # test plus the N=1024 Arty sims and the magToBin formal proof
make sim_<unit>         # always runs, prints PassedTB or "Failed with N errors"
                        # units: SBM16 DSP48Mult SDFCell TopLevel adcSpi magToBin ledDriver top TopLevelArty topArty
make waves_<unit>       # same, then gtkwave build/waveform_<module>.vcd
make lint_top           # verilator lint of the whole design (lint_<module> for one block)
make formal_magToBin    # BMC and induction proof of the magToBin root
make yosys_synthesize   # -> build/ice40/top.json, synth.log
make next_pnrRep        # -> build/ice40/top.asc, timing.json (--freq 24)
make bitstream          # -> build/ice40/top.bin
make program            # iceprog build/ice40/top.bin
make ship_bitstream     # copy build/ice40/top.bin over the tracked boards/ice40up5k/top.bin
make arty_bitstream     # -> build/arty/top.bit (Arty A7-100T, N=1024, openXC7)
make arty_program       # openFPGALoader to SRAM
make led_test           # build + flash boards/arty_a7/ledTest.sv (walking dot, all on, staircase)
make clean              # rm -rf build
```

Every tool runs with `build/` as its working directory. The Makefile copies or generates the `.hex` files there (twiddle ROMs, test vectors, `fftOut*.hex`, the N=1024 twiddles), because `$readmemh` and the TBs open them by bare file name. Sim binaries are rebuilt when the RTL, the TB, the harness or the Makefile changes.

## Toolchain

| Tool | Minimum | Why |
|---|---|---|
| Verilator | 5.038 | `WARN_FLAGS` uses `-Wno-PROCASSINIT`. Ubuntu 24.04's 5.020 fails every target. `make check_tools` checks this. |
| Yosys | newer than 0.33 (0.71 works) | 0.33 cannot parse `magToBin.sv` (a function returning a packed struct). `yosys-config` must be on PATH: the `SB_MAC16`/`DSP48E1` sim models are extracted from its share directory. |
| nextpnr-ice40, icepack, iceprog | | iCE40 flow |
| yosys-smtbmc, z3 | | `formal_magToBin` only |
| python3 | numpy for `twiddleGen.py`/`inputsGen.py` | `magGen.py` needs only the standard library |
| nextpnr-xilinx, prjxray (`fasm2frames`, `xc7frames2bit`), pypy3, openFPGALoader | | Arty only. Export `NEXTPNR_DIR` and `DB_DIR` (see `boards/arty_a7/openxc7_blink/README.md`). |

## Invariants (read before editing)

- **The FFT needs contiguous `valid`.** Anything that feeds `TopLevel` must burst N samples on consecutive clocks. `magToBin` and `ledDriver` can handle gaps. Every block finds its place in the frame by counting `valid` since reset, so a single dropped pulse misaligns the display until reset. Details are in `rtl/fft/AGENTS.md`.
- **`SBM16` is DSP-only.** It instantiates `SB_MAC16` directly. For simulation, the Makefile awk-extracts yosys's model into `build/cells/SB_MAC16.v` (`$(SB_MAC16_SIM)`). Any Verilator target that includes `SBM16.sv` must list `$(SB_MAC16_SIM)` in its `_SRCS`. **Never pass it to yosys**, because a user-defined `SB_MAC16` would override the primitive.
- **The iCE40 build only works at N=16.** `SBM16` always loads the 16-point `twiddleRE.hex`, and N=32 would need 12 DSPs out of 8. See `docs/review.md` §1.4.
- **Testbenches model the RTL exactly.** `sim/tb_top.cpp` re-implements the gain chain (`OutputToBin`, `energyToLevel`, the band energy in `frameRows`) and the MCP3201 framing. If you change scaling, slicing, banding or SPI timing, change the TB too. The full list is in `sim/AGENTS.md`.
- **ADC framing** (MCP3201 datasheet): after CS falls there is one idle arm period, then 2 sample clocks, a null bit, and B11..B0 MSB-first. Each period lasts 187 clocks. TB streams send 4 zero periods followed by 12 data bits per sample.
- **Input conditioning** is in `rtl/top.sv`: `~fifoOut[11]` converts offset binary to two's complement, sign-extended to 16 bits (shifted left 3 when `boost` is high).
- **Sim parameter overrides live in the Makefile**, in the per-unit `<unit>_GFLAGS` blocks: `TOP_SIM_PARAMS = -GreadDivCount=64 -GdecayDiv=2 -GpeakDiv=2 -GpeakHold=0` for top, so the display settles to exactly each frame before it is checked, and `-GreadDivCount=8 -GdecayDiv=40 -GpeakDiv=300 -GpeakHold=3` for ledDriver, whose TB models decay and peak. The TBs hard-code the same numbers, so keep them in sync.

## Adding a testbench

Add the unit name to `SIMS` in the Makefile, then a block of `<unit>_SRCS`, and optionally `_TOP` (default: the unit name), `_GFLAGS`, `_WARN`, `_DEFS`, `_DATA` (files it opens from `build/`) and `_RUN`. The TB must be `sim/tb_<top>.cpp`. Add it to `TESTS` so `make test` runs it.

## Code style

- **No comments in new code** (SV, C++, Makefile). Explanations go in the commit message or the PR. Leave existing comments alone.
- Declare variables right before their first use. Don't put a `const` block at the top of a file. Use as few named variables as possible: inline a literal that is used once, and get sizes from containers (`vec.size()`).
- Use camelCase for signals, ports and parameters. Active-low reset is `reset`/`resetN`/`rstN`, written as `if(!reset)`. Use `always_ff` / `always_comb` and `logic`.
- Use explicit width casts (`4'(x)`, `$bits(x)'(...)`). The lint flags are `-Wall` with the exceptions listed in `WARN_FLAGS`, and lint must stay clean.

## Hardware

Pins, wiring and board differences are in `boards/AGENTS.md`. In short: the iCE40UP5K runs at 24 MHz with N=16. The Arty runs at 25 MHz with N=1024, and SW3 is `boost` (8x gain). An external Sallen-Key filter (around 3–4 kHz) in front of the MCP3201 is why the sample rate stays at 8 kSPS.
