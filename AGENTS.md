# AGENTS.md

A 16-point streaming FFT spectrum analyzer in SystemVerilog. It reads an MCP3201 ADC over SPI and shows FFT bins 1–8 as bars on an 8x8 LED matrix. The current target is an iCE40UP5K, built with yosys, nextpnr-ice40 and icepack. The testbenches are Verilator C++.

## Signal chain

```
adcSpi -> fifo (burst of 16) -> TopLevel (4x SDF stages) -> magToBin -> ledDriver -> colOut/rowOut
```

| File | Role |
|---|---|
| `top.sv` | Board top. On iCE40 it makes `clk` with `SB_HFOSC` (48 MHz / 2 = 24 MHz). Under `VERILATOR`, `clk` is a port. It also holds the 2FF synchronizers for `resetN` and `startTrans`. |
| `adcSpi.sv` | MCP3201 SPI master FSM. Each conversion is 16 sclk periods of `internalCount = 187` clocks, which gives 8 kSPS at 24 MHz. |
| `fifo.sv` | Collects 16 samples, then bursts them out with `valid` held high for 16 back-to-back clocks. |
| `TopLevel.sv` | The FFT: `SDFCell` size 16, 8 and 4, then `SDFCell0` size 2. |
| `SDFCell.sv` / `SDFCell0.sv` | Single-path delay-feedback radix-2 stage, built from `MUX2`, `DelayLine` and `dataAdder` (each add/sub does `>>1`). |
| `SBM16.sv` | Complex twiddle multiply using 4 `SB_MAC16` DSPs. Latency is 2 clocks, Q1.15, and twiddles come from `twiddleRE/IM.hex`. |
| `Cell1BFU.sv` | The size-4 stage's multiply by `-j`, with no DSP. |
| `magToBin.sv` | Exact magnitude `sqrt(re² + im²)` (12-bit squares, 2-stage integer square root) in a 5-clock pipeline. Outputs `|X|/16`, saturating to `0xFF` at `|X| >= 2048`. |
| `ledDriver.sv` | Audio bars: sums `magIn²` per column over a frame, then shows `log2(energy)/2 + 1` LEDs (6 dB per LED, max 8). Each column keeps a 5-bit level in 1.5 dB steps (LEDs = `(level+3)>>2`): attack is instant at frame end, then a `decayDiv` timer glides it down to the latest frame's level, and a peak-hold dot (`peakDiv`, `peakHold`) falls one LED per tick. Columns are octave bands for N >= 512 (at N=1024: bins 4-7, 8-15, ..., 128-255, then the top octave split into 256-359 and 360-511, i.e. 31 Hz to 4 kHz), and N/16 linear bins otherwise (one bin each at N=16). Scans the rows (one-hot `rowOut`, `colOut` selects the lit columns) using a `readDivCount` divider and blanks between rows. |
| `pins.pcf` | iCE40 pin map. |
| `*Gen.py` | `twiddleGen.py` writes the twiddle ROM, `inputsGen.py` writes test stimulus, and `magGen.py` writes the golden `fftOut*.hex` file for `tb_magToBin`. |
| `verilatorTB.{h,cpp}` | Shared TB harness (`tick`, `setup`, `check`, `finish`). A TB passes when it prints `PassedTB`. |

## Commands

```sh
make sim_top            # full-chain testbench (tb_top.cpp), the main regression
make sim_<unit>         # SBM16, SDFCell, TopLevel, adcSpi, magToBin, LEDDr
make waves_<unit>       # same, then open gtkwave
make lint_top           # verilator lint of the whole design
make yosys_synthesize   # -> top.json, synth.log
make next_pnrRep        # -> top.asc, timing.json (--freq 24)
make bitstream          # -> top.bin
make program            # iceprog top.bin
make arty_bitstream     # -> topArty.bit (Arty A7-100T, N=1024, openXC7)
make arty_program       # openFPGALoader to SRAM
make led_test           # build + flash ledTest.sv (Arty LED matrix test: walking dot, all on, staircase)
make clean
```

Verilator rebuilds are gated by `.stamp.verilate_<unit>` files. If a rebuild seems stale, delete the stamp. `make clean` also deletes `top.bin`, which is tracked.

## Invariants (read before editing)

- **The FFT needs contiguous `valid`.** `DelayLine` shifts on every clock (`en` is tied to 1), its data registers have no reset (so they map to SRLs) and only its valid bits reset, while the SDF counters only advance when `valid` is high. A gap in `valid` silently corrupts the output. Anything that feeds `TopLevel` must burst 16 samples on consecutive clocks. `magToBin` and `ledDriver` can handle gaps.
- **`SBM16` is DSP-only.** It instantiates `SB_MAC16` directly. For simulation, the Makefile awk-extracts yosys's `SB_MAC16` model into `obj_dir_cells/SB_MAC16.v` (`$(SB_MAC16_SIM)`). Any new Verilator target that includes `SBM16.sv` must add `$(SB_MAC16_SIM)` to its sources and its prerequisites. **Never pass it to yosys**, because a user-defined `SB_MAC16` would override the primitive. `tb_SBM16.cpp` is a bit-exact scoreboard against the DSP path.
- **Twiddle ROMs are loaded with `$readmemh` from the working directory.** Run sims and synthesis from the repo root. `*.hex` is gitignored, but `twiddle*.hex` and `inputs*.hex` are force-tracked.
- **Testbenches model the RTL exactly.** `tb_top.cpp` re-implements the gain chain (`OutputToBin`, `energyToLevel`, the band energy in `frameRows`) and the MCP3201 framing. If you change scaling, slicing, banding or SPI timing, change the TB too.
- **ADC framing** (MCP3201 datasheet): after CS falls there is one idle arm period, then 2 sample clocks, a null bit, and B11..B0 MSB-first. Each period lasts 187 clocks. TB streams send 4 zero periods followed by 12 data bits per sample.
- **Input conditioning** is in `top.sv`: `~fifoOut[11]` converts offset binary to two's complement, sign-extended to 16 bits.
- Sim parameter overrides live in the Makefile (`-GreadDivCount=64 -GdecayDiv=2 -GpeakDiv=2 -GpeakHold=0` for top so the display settles to exactly each frame before it is checked; `-GdecayDiv=40 -GpeakDiv=300 -GpeakHold=3` for LEDDr, whose TB models decay and peak). Keep them in sync with the matching TB.

## Code style

- **No comments in new code** (SV, C++, Makefile). Explanations go in the commit message or the PR. Leave existing comments alone.
- Declare variables right before their first use. Don't put a `const` block at the top of a file. Use as few named variables as possible: inline a literal that is used once, and get sizes from containers (`vec.size()`).
- Use camelCase for signals, ports and parameters. Active-low reset is `reset`/`resetN`/`rstN`, written as `if(!reset)`. Use `always_ff` / `always_comb` and `logic`.
- Use explicit width casts (`4'(x)`, `$bits(x)'(...)`). The lint flags are `-Wall` with the exceptions listed in `WARN_FLAGS`, and lint must stay clean.

## Hardware

- Arty A7-100T (`arty.xdc`, built with `-DARTY`): the 100 MHz oscillator is divided by 4 to 25 MHz, `internalCount = 195` gives about 8.01 kSPS. SW0 is `startTrans`, SW1 is `resetN` (down holds reset), SW3 is `boost` (8x gain into the FFT). ADC on Pmod JA: pin 1 `adcCs`, pin 3 `adcData`, pin 4 `adcSclk`. LED `rowOut` is on JB, `colOut` on JC.
- An MCP3201 sits behind an external Sallen-Key anti-alias filter (corner around 3–4 kHz). This is why the sample rate stays at 8 kSPS.
- LED matrix: `colOut` drives 2N3904 low-side column switches. `rowOut` drives the anodes. Scanning is by row so that each column's series resistor feeds one LED. The blanking time between rows lets the transistors fully turn off so the previous row doesn't ghost.
- `resetN` and `startTrans` use the iCE40's internal pull-ups (see `pins.pcf`).
