# sim: Verilator testbenches

One `tb_<module>.cpp` per unit, sharing the harness in `verilatorTB.{h,cpp}`. `make sim_<unit>` builds into `build/obj_dir_<unit>/` and runs from `build/`. Every file a TB or `$readmemh` opens by bare name (`twiddleRE.hex`, `inputsRE.hex`, `fftOutRE.hex`, `twiddleRE1024.hex`) is copied or generated there by the Makefile, from `rtl/fft/`, `sim/vectors/` or `scripts/`.

## Pass and fail

- A TB passes when `finish()` prints `PassedTB` and the process exits 0. Otherwise it prints `Failed with N errors` and exits 1. That includes the case where the DUT never produced output (`tb_called` still false).
- Each TB must define `bool tb_called` and set it when it sees DUT output. Count every check with `error_count++`. A message that says `*ERROR*` but does not increment the counter does not fail the run on its own.
- `make test` treats a sim as passing only if make succeeds, the log contains `PassedTB`, and it does not contain `Failed with`.

## Structure of a TB

Transaction classes (`TxIn`/`TxOut`), a generator that builds the whole stimulus deque up front, a driver, input and output monitors, and a scoreboard that holds a C++ model. `tick()` is one full clock (low, then high), and the VCD is written unless `+notrace` is passed.

## The models mirror the RTL exactly

When you change RTL behaviour, change the matching model in the same commit:

| RTL | Model |
|---|---|
| FFT arithmetic: `>>1` per stage, Q1.15 `[30:15]` slice, `-j` swap in the size-4 stage | `tb_TopLevel.cpp::generateRef`, `tb_top.cpp::ValToOutput`, `scripts/magGen.py::fft` (three copies) |
| `SBM16`/`DSP48Mult` product and twiddle counter | `tb_SBM16.cpp`, `tb_DSP48Mult.cpp` scoreboards |
| `magToBin` `|X|/16` with saturation at 2048 | `tb_magToBin.cpp::model`, `tb_top.cpp::OutputToBin` |
| `ledDriver` banding, `fineLevelOf`, decay and peak | `tb_ledDriver.cpp::LDDynModel`, `tb_top.cpp::frameRows` and `energyToLevel` |
| MCP3201 framing, `internalCount` | `tb_adcSpi.cpp` bit vectors, `tb_top.cpp::buildStim` (`sclkPeriod` is 187 at FFTN=16, else 195) |
| Input conditioning and `boost` in `rtl/top.sv` | `tb_top.cpp::ValToOutput` |

## Constants shared with the Makefile

These must match the `-G` overrides in the Makefile's per-unit blocks:

- `tb_top.cpp`: `readDivCount = 64` (`TOP_SIM_PARAMS`). `decayDiv=2`, `peakDiv=2` and `peakHold=0` make the display settle to exactly each frame.
- `tb_ledDriver.cpp`: `decayDiv = 40`, `peakDiv = 300`, `peakHold = 3`, and `frameCycles = 64`, which assumes `readDivCount=8`.
- `-DFFTN=16` or `-DFFTN=1024` selects the stimulus and the twiddle file in `tb_top` and `tb_TopLevel`.

## Adding a TB

Write `sim/tb_<module>.cpp` following an existing one (`tb_magToBin.cpp` is the smallest complete example). In the Makefile, add the unit to `SIMS` with a `<unit>_SRCS` block (plus `_DATA` for any file it opens), and add `sim_<unit>` to `TESTS`.

## Known gaps

See `docs/review.md` §2. In short: the models copy the RTL, so they cannot catch an arithmetic bug that was copied into them; `tb_TopLevel` checks a single frame; and `tb_top` only ever lights two columns.
