# Architecture

Interface contracts for each block: what it expects, what it produces, its latency and its number format. Latencies were measured in simulation. "Clocks" means clock edges from the edge that captures the first input to the edge that raises the first output.

## Clock and reset

| | iCE40UP5K | Arty A7-100T | Verilator |
|---|---|---|---|
| `clk` | `SB_HFOSC` 48 MHz / 2 = 24 MHz | `clk100` / 4 through a fabric divider and `BUFG` = 25 MHz | `clk` port |
| `boost` | tied to 0 | SW3 | port |
| ADC `internalCount` | 187, giving 8021 Hz | 195, giving 8013 Hz | 187, or 195 for the `*Arty` sims |

- There is one clock domain. `resetN`, `startTrans` and `boost` each pass through a 2FF synchronizer in `rtl/top.sv`. `resetSync` powers up as 0, so reset is held for 2 clocks after configuration even when the pin is high.
- Every reset is synchronous and active-low (`if(!reset)`), except `fifo`'s active-high `clr`, which is driven by `!rstN`.
- These data registers have no reset, by design: `DelayLine` stages (so they map to SRLs), the `magToBin` pipeline, and the DSP input pipelines in `SBM16` and `DSP48Mult`. Only `valid` bits reset.

## Data path

```
MCP3201 ──SPI──► adcSpi ──12b, 1 pulse/sample──► fifo ──N contiguous──► conditioning (top.sv)
   ──16b──► TopLevel (FFT, bit-reversed out) ──16b re/im──► magToBin ──8b──► ledDriver ──► rowOut/colOut
```

| Block | Input contract | Output contract | Latency |
|---|---|---|---|
| `adcSpi` (`rtl/frontend/`) | `startTrans` high to free-run. `dataIn` is sampled one clock after each `sclk` rising edge. | `dataOut[11:0]`, offset binary (0x800 = mid-scale), with a one-clock `validO` pulse. A conversion takes 16 sclk periods of `internalCount` clocks. A bad null bit drops the sample with no flag. | 16 × `internalCount` clocks per sample |
| `fifo` (`rtl/frontend/`) | `write` pulses, any spacing. | Once `depth` (=N) samples are stored, `valid` stays high for exactly N consecutive clocks, starting the clock after the N-th write. `dataOut` is a combinational read. | 1 clock after the N-th write |
| conditioning (`rtl/top.sv`) | 12-bit offset binary. | 16-bit two's complement. Normal: `~s[11]` sign-extended, range ±2048. Boost: shifted left 3, range ±16384. | 0 (combinational) |
| `TopLevel` (`rtl/fft/`) | `valid` high for **N consecutive clocks**. A gap corrupts the frame. `dataInIM` is tied to 0. | `validOut` high for N consecutive clocks. Output n carries bin `bitrev(n)`, and equals X[k]/N because every stage shifts right by 1. With real input, bins N/2+1..N-1 mirror bins 1..N/2-1. | 20 clocks at N=16, 1040 at N=1024 |
| `magToBin` (`rtl/display/`) | Any `validI` pattern; gaps are fine. | `MagOut = floor(|X| / 16)`, range 0..127. It saturates to 0xFF when \|X\| >= 2048, or when either component is outside 12-bit signed range. | 5 clocks |
| `ledDriver` (`rtl/display/`) | Groups of N `validI` pulses, counted from reset. Gaps are fine, but the count must never slip. | One-hot `rowOut`, `colOut` = the lit columns in that row. See below. | Frame end, then a decay or peak tick |

## Number formats

| Signal | Format |
|---|---|
| ADC sample | 12-bit offset binary |
| FFT data | 16-bit two's complement, the same at every stage. Every add and subtract in `dataAdder` truncates with `>>1` (floor). |
| Twiddles | Q1.15, `W^k = exp(-2πjk/N)`, N/2 entries. The tracked N=16 tables (`rtl/fft/twiddle{RE,IM}.hex`) are `round(32768·W^k)` clipped to `[−32768, 32767]`, so −1.0 is `0x8000`. `scripts/twiddleGen.py` uses `round(32767·W^k)` clipped to ±32767, and generates the N=1024 tables into `build/`. |
| Twiddle product | `SB_MAC16`/`DSP48E1` full product, then bits `[30:15]` |
| `MagOut` | 8 bits: 0..127 linear, 0xFF = saturated |
| Column energy | Sum of `MagOut²` over the column's bins in one frame, `log2(N)+14` bits |
| Display level | 5 bits in 1.5 dB steps. LEDs = `(level+3) >> 2`, which is 6 dB per LED, maximum 8. |

## Display (`ledDriver`)

- **Bins to columns.** `writeCounter` is bit-reversed back into a bin number.
  - For N < 512, column c shows bins `c·N/16+1 … (c+1)·N/16`. At N=16 that is one bin per column, 501 Hz × (c+1).
  - For N >= 512, columns 0 to 5 are octaves, bins `N/256·2^c … N/128·2^c − 1`. The top octave is split in two: `N/4 … 45N/128 − 1` and `45N/128 … N/2 − 1`. At N=1024 on the Arty that spans 31 Hz to 4 kHz, and the Nyquist bin N/2 is not shown.
  - Bin 0, and any bin outside the columns, is ignored.
- **Level.** At the last sample of a frame, each column's `target` becomes `fineLevelOf(energy)`, about `2·log2(energy) + 1`, capped at 31. `shown` jumps up to the target immediately. Every `decayDiv` clocks it steps down by one toward the target.
- **Peak dot.** When the bar rises above `peak`, `peak` follows it and holds for `peakHold` ticks of `peakDiv` clocks. After that it falls by one LED per tick.
- **Scan.** One row per `readDivCount` clocks. During the first `readDivCount/16 + 1` clocks of each row everything is off (ghosting blank). In row r, column c is lit if `led[c] > r` or `peak[c] == r + 1`.

## Calibration (iCE40, no boost)

The bit-exact model gives these figures, which `docs/review.md` §1.1 discusses:

- A 0 dBFS tone on a bin lights 6 LEDs. LEDs 7 and 8 are reachable only in column 8, the Nyquist bin, which reads 6 dB hot.
- About −36 dBFS lights one LED.
- With no window, a tone between two bins lights 4 to 6 LEDs in every column.

## Resources and timing (Yosys 0.71, nextpnr 0.11.1)

| | iCE40UP5K, N=16 | Arty A7-100T, N=1024 (synthesis only) |
|---|---|---|
| Logic | 3476 / 5280 LC (65%) | 3123 LUT2–LUT6, 319 CARRY4 (abc9 packing depends on source paths, see review P4) |
| Flip-flops | 1218 | 2841 FDRE + 17 FDSE, 866 SRL |
| DSP | 8 / 8 `SB_MAC16` (100%) | 35 `DSP48E1` |
| RAM | 1 / 30 `SB_RAM40_4K` | 64 `RAM64M` (the 1024-sample buffer) |
| Fmax | 28.6 MHz at a 24 MHz target. The critical path is `ledDriver`'s LUT `magIn*magIn` plus the accumulate. | not run (nextpnr-xilinx) |
